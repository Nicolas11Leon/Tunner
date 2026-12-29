#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
/* Cadena de tempo y tono de las pistas de los platos (ADR 0365). Se enlaza con
 * --wrap para vigilar reservas y cerrojos dentro de la mezcla. El remuestreador
 * y la linea de eco se prueban en time_pitch_dsp_test.c. */
#include "tunner_audio_engine_internal.h"

#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define SR 48000u
#define DECK_A 7u
#define DECK_B 8u
#define PI_D 3.14159265358979323846

static _Thread_local int rendering;
static _Thread_local unsigned forbidden_calls;
void* __real_malloc(size_t);
void* __real_calloc(size_t, size_t);
void* __real_realloc(void*, size_t);
void __real_free(void*);
int __real_pthread_mutex_lock(pthread_mutex_t*);
void* __wrap_malloc(size_t n) { forbidden_calls += rendering; return __real_malloc(n); }
void* __wrap_calloc(size_t c, size_t n) { forbidden_calls += rendering; return __real_calloc(c, n); }
void* __wrap_realloc(void* p, size_t n) { forbidden_calls += rendering; return __real_realloc(p, n); }
void __wrap_free(void* p) { forbidden_calls += rendering; __real_free(p); }
int __wrap_pthread_mutex_lock(pthread_mutex_t* m) { forbidden_calls += rendering; return __real_pthread_mutex_lock(m); }

static int failures;
#define FAIL(...) do { \
    if (++failures <= 60) { \
        fprintf(stderr, "FAIL time_pitch_test:%d: ", __LINE__); \
        fprintf(stderr, __VA_ARGS__); \
        fputc('\n', stderr); \
    } \
} while (0)

static void render(TunnerAudioEngine* e, float* out, uint32_t frames) {
    rendering = 1;
    tunner_engine_render_block(e, NULL, out, frames);
    rendering = 0;
}

static int32_t send(TunnerAudioEngine* e, uint32_t type, uint32_t track,
                    uint32_t u1, float f1, float f2) {
    return tunner_engine_enqueue_scalar(e, type, track, 0u, u1, f1, f2);
}

static void time_pitch(TunnerAudioEngine* e, uint32_t track, int lock,
                       float tempo, float semitones) {
    if (send(e, TUNNER_CMD_SET_TRACK_TIME_PITCH, track, (uint32_t)lock, tempo,
             semitones) != 0) {
        FAIL("la pista %u rechaza la orden de tempo", track);
    }
}

/* Canal izquierdo de la pista, antes de la mezcla y del limitador. */
static void render_track(TunnerAudioEngine* e, uint32_t track, float* dst,
                         size_t total, uint32_t block) {
    float out[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2];
    for (size_t done = 0u; done < total; done += block) {
        uint32_t n = total - done < block ? (uint32_t)(total - done) : block;
        render(e, out, n);
        memcpy(dst + done, e->tracks[track].block_left, n * sizeof(float));
    }
}

static float* tone(size_t frames, double hz, double amp) {
    float* s = (float*)malloc(frames * sizeof(float));
    for (size_t i = 0u; i < frames; i++) {
        s[i] = (float)(amp * sin(2.0 * PI_D * hz * (double)i / SR));
    }
    return s;
}

static float* constant(size_t frames, float value) {
    float* s = (float*)malloc(frames * sizeof(float));
    for (size_t i = 0u; i < frames; i++) s[i] = value;
    return s;
}

static TunnerAudioEngine* engine_with(uint32_t track, const float* pcm, size_t frames) {
    TunnerAudioEngine* e = tunner_engine_create(SR, 256u);
    if (e == NULL || tunner_engine_load_track_buffer(
            e, track, pcm, NULL, (uint32_t)frames, 0u) != 0) {
        fprintf(stderr, "FAIL: no se pudo preparar el motor\n");
        exit(2);
    }
    return e;
}

/* Frecuencia por cruces ascendentes interpolados. */
static double frequency(const float* s, size_t n) {
    double first = -1.0, last = -1.0;
    size_t cycles = 0u;
    for (size_t i = 1u; i < n; i++) {
        if (s[i - 1u] < 0.0f && s[i] >= 0.0f) {
            double at = (double)(i - 1u) + s[i - 1u] / (double)(s[i - 1u] - s[i]);
            if (first < 0.0) first = at; else cycles++;
            last = at;
        }
    }
    return cycles == 0u ? 0.0 : (double)cycles * SR / (last - first);
}

static double rms(const float* s, size_t n) {
    double sum = 0.0;
    for (size_t i = 0u; i < n; i++) sum += (double)s[i] * s[i];
    return sqrt(sum / (double)n);
}

static double max_step(const float* s, size_t from, size_t to) {
    double m = 0.0;
    for (size_t i = from + 1u; i < to; i++) {
        double d = fabs((double)s[i] - s[i - 1u]);
        if (d > m) m = d;
    }
    return m;
}

/* 1. Que pistas aceptan las ordenes de efectos. */
static void test_commands(void) {
    static const uint32_t commands[4] = {
        TUNNER_CMD_SET_TRACK_DELAY, TUNNER_CMD_SET_TRACK_BEAT_FX,
        TUNNER_CMD_SET_TRACK_BEAT_FX_TIMING, TUNNER_CMD_SET_TRACK_TIME_PITCH,
    };
    TunnerAudioEngine* e = tunner_engine_create(SR, 256u);
    float out[512];
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        const int with_fx = t < 4u || t == DECK_A || t == DECK_B;
        const int32_t expected = with_fx ? 0 : TUNNER_ENGINE_ERR_TRACK_WITHOUT_FX;
        for (uint32_t c = 0u; c < 4u; c++) {
            int32_t got = send(e, commands[c], t, 1u, 120.0f, 0.5f);
            if (got != expected) {
                FAIL("pista %u, orden %u: devolvio %d, se esperaba %d",
                     t, commands[c], got, expected);
            }
        }
        const int has = e->tracks[t].delay != NULL && e->tracks[t].beat_fx != NULL &&
                        e->tracks[t].sinc != NULL && e->tracks[t].wsola != NULL;
        if (has != with_fx) FAIL("pista %u: efectos creados=%d, se esperaba %d", t, has, with_fx);
        render(e, out, 256u);
    }
    tunner_engine_destroy(e);
}

/* Adelanto maximo de lectura de la cadena, en muestras de la cancion. El
 * remuestreador guarda 16 muestras por delante, que son 16 * estira de cancion;
 * WSOLA pide una ventana mas su tolerancia (1024 + 256), o el avance de un
 * salto (512 * estira) si es mayor. Mas 2 por los redondeos. */
static double max_lead(double stretch) {
    double need = 512.0 * stretch > 1280.0 ? 512.0 * stretch : 1280.0;
    return 16.0 * stretch + need + 2.0;
}

/* 2. Tono, velocidad y nivel. */
static void test_pitch_and_speed(void) {
    static const float tempos[6] = {0.5f, 0.75f, 0.92f, 1.05f, 1.5f, 2.0f};
    static const float keys[3] = {-6.0f, 0.0f, 6.0f};
    const size_t total = SR * 3u, settle = SR / 5u, win = SR / 10u;
    float* src = tone(SR * 7u, 440.0, 0.5);
    float* out = (float*)malloc(total * sizeof(float));
    double worst_freq = 0.0, worst_level = 0.0;
    for (int t = 0; t < 6; t++) {
        for (int lock = 0; lock < 2; lock++) {
            for (int k = 0; k < 3; k++) {
                const uint32_t deck = (t + k) % 2 ? DECK_B : DECK_A;
                TunnerAudioEngine* e = engine_with(deck, src, SR * 7u);
                time_pitch(e, deck, lock, tempos[t], keys[k]);
                render_track(e, deck, out, total, 256u);
                const double p = pow(2.0, keys[k] / 12.0);
                const double pitch = lock ? p : (double)tempos[t] * p;
                const double f = frequency(out + settle, total - settle);
                const double err = fabs(f / (440.0 * pitch) - 1.0);
                if (err > worst_freq) worst_freq = err;
                if (err > 0.005) {
                    FAIL("tempo %.2f bloqueo %d semitonos %.0f: %.2f Hz, se esperaban %.2f",
                         tempos[t], lock, keys[k], f, 440.0 * pitch);
                }
                const double lead = (double)e->tracks[deck].deck_play_pos -
                                    (double)tempos[t] * (double)total;
                const double bound = max_lead((double)tempos[t] / pitch);
                if (lead < -2.0 || lead > bound) {
                    FAIL("tempo %.2f bloqueo %d semitonos %.0f: leido - tempo*salida = %.1f, limite %.1f",
                         tempos[t], lock, keys[k], lead, bound);
                }
                double lo = 1e9, hi = 0.0;
                for (size_t at = settle; at + win <= total; at += win) {
                    double r = rms(out + at, win);
                    if (r < lo) lo = r;
                    if (r > hi) hi = r;
                }
                if (hi / lo - 1.0 > worst_level) worst_level = hi / lo - 1.0;
                if (!(lo > 0.3) || hi / lo > 1.122) { /* 1 dB */
                    FAIL("tempo %.2f bloqueo %d semitonos %.0f: nivel entre %.3f y %.3f",
                         tempos[t], lock, keys[k], lo, hi);
                }
                tunner_engine_destroy(e);
            }
        }
    }
    printf("  2: peor error de frecuencia %.4f %%, peor variacion de nivel %.3f %%\n",
           worst_freq * 100.0, worst_level * 100.0);
    free(src);
    free(out);
}

/* 3. El resultado no depende del tamano de bloque. */
static void run_schedule(uint32_t block, const float* src, size_t src_frames,
                         float* track_a, float* track_b, float* mix) {
    static const struct { int lock; float tempo, semi; } steps[8] = {
        {1, 1.0f, 0.0f}, {1, 1.05f, 0.0f}, {0, 1.05f, 0.0f}, {0, 0.5f, 3.0f},
        {1, 2.0f, -5.0f}, {1, 1.0f, 0.0f}, {0, 0.93f, 0.0f}, {1, 2.0f, -12.0f},
    };
    const uint32_t stretch = 3u * TUNNER_ENGINE_MAX_BLOCK_FRAMES;
    TunnerAudioEngine* e = engine_with(DECK_A, src, src_frames);
    if (tunner_engine_load_track_buffer(e, DECK_B, src, NULL, (uint32_t)src_frames, 0u) != 0) exit(2);
    float out[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2];
    size_t pos = 0u;
    for (int s = 0; s < 8; s++) {
        time_pitch(e, DECK_A, steps[s].lock, steps[s].tempo, steps[s].semi);
        time_pitch(e, DECK_B, !steps[s].lock, steps[s].tempo, steps[s].semi);
        for (uint32_t done = 0u; done < stretch; done += block) {
            render(e, out, block);
            memcpy(track_a + pos, e->tracks[DECK_A].block_left, block * sizeof(float));
            memcpy(track_b + pos, e->tracks[DECK_B].block_left, block * sizeof(float));
            memcpy(mix + pos * 2u, out, block * 2u * sizeof(float));
            pos += block;
        }
    }
    tunner_engine_destroy(e);
}

static void test_block_independence(void) {
    static const uint32_t blocks[4] = {64u, 256u, 1024u, 4096u};
    const size_t total = 8u * 3u * TUNNER_ENGINE_MAX_BLOCK_FRAMES;
    const size_t src_frames = total * 3u;
    float* src = (float*)malloc(src_frames * sizeof(float));
    uint32_t seed = 1u;
    for (size_t i = 0u; i < src_frames; i++) {
        seed = seed * 1664525u + 1013904223u;
        src[i] = (float)(0.3 * sin(0.0576 * (double)i) +
                         0.1 * ((double)(seed >> 16) / 65536.0 - 0.5) +
                         (i % 9000u < 40u ? 0.4 : 0.0));
    }
    float* a[4]; float* b[4]; float* m[4];
    for (int i = 0; i < 4; i++) {
        a[i] = (float*)malloc(total * sizeof(float));
        b[i] = (float*)malloc(total * sizeof(float));
        m[i] = (float*)malloc(total * 2u * sizeof(float));
        run_schedule(blocks[i], src, src_frames, a[i], b[i], m[i]);
        if (i == 0) continue;
        const float* pairs[3][2] = {{a[0], a[i]}, {b[0], b[i]}, {m[0], m[i]}};
        const size_t lengths[3] = {total, total, total * 2u};
        for (int p = 0; p < 3; p++) {
            for (size_t s = 0u; s < lengths[p]; s++) {
                if (memcmp(&pairs[p][0][s], &pairs[p][1][s], sizeof(float)) != 0) {
                    FAIL("bloque %u frente a 64: senal %d distinta en la muestra %zu (%g y %g)",
                         blocks[i], p, s, pairs[p][0][s], pairs[p][1][s]);
                    break;
                }
            }
        }
    }
    for (int i = 0; i < 4; i++) { free(a[i]); free(b[i]); free(m[i]); }
    free(src);
}

/* 4. Sin cambio de tempo ni de tonalidad la pista es la fuente. */
static void test_untouched(void) {
    const size_t total = SR;
    float* src = (float*)malloc(total * sizeof(float));
    float* out = (float*)malloc(total * sizeof(float));
    for (size_t i = 0u; i < total; i++) src[i] = (float)(0.4 * sin(0.3 * (double)i * (double)i / 997.0));
    static const uint32_t blocks[3] = {7u, 64u, 1024u};
    for (int b = 0; b < 3; b++) {
        TunnerAudioEngine* e = engine_with(DECK_A, src, total);
        time_pitch(e, DECK_A, b % 2, 1.0f, 0.0f);
        render_track(e, DECK_A, out, total, blocks[b]);
        for (size_t i = 0u; i < total; i++) {
            if (out[i] != src[i]) {
                FAIL("bloque %u: la muestra %zu es %g y la fuente %g", blocks[b], i, out[i], src[i]);
                break;
            }
        }
        tunner_engine_destroy(e);
    }
    free(src);
    free(out);
}

/* 5. Activar la cadena, y volver a tempo 1, sin salto. */
static void test_activation(void) {
    static const struct { int lock; float tempo, semi; } cases[5] = {
        {1, 1.05f, 0.0f}, {0, 1.05f, 0.0f}, {1, 1.0f, 6.0f}, {0, 0.75f, 0.0f}, {1, 0.5f, -6.0f},
    };
    static const uint32_t at[4] = {1024u, 1051u, 1078u, 5000u};
    static const uint32_t first_blocks[2] = {1024u, 5u};
    const size_t before = 8192u, total = 32768u;
    float* src = tone(SR * 2u, 440.0, 0.5);
    float* out = (float*)malloc(total * sizeof(float));
    double worst = 0.0;
    for (int c = 0; c < 5; c++) {
        for (int w = 0; w < 4; w++) {
            for (int b = 0; b < 2; b++) {
                TunnerAudioEngine* e = engine_with(DECK_A, src, SR * 2u);
                const uint32_t switch_at = at[w];
                render_track(e, DECK_A, out, switch_at, first_blocks[b]);
                time_pitch(e, DECK_A, cases[c].lock, cases[c].tempo, cases[c].semi);
                render_track(e, DECK_A, out + switch_at, before, 256u);
                const double p = pow(2.0, cases[c].semi / 12.0);
                const double pitch = cases[c].lock ? p : cases[c].tempo * p;
                const double steady = 0.5 * 2.0 * sin(PI_D * 440.0 * (pitch > 1.0 ? pitch : 1.0) / SR);
                const double got = max_step(out, switch_at - 64u, switch_at + before);
                if (got / steady > worst) worst = got / steady;
                if (got > steady * 1.05) {
                    FAIL("al activar (tempo %.2f bloqueo %d semitonos %.0f, muestra %u): escalon %.4f, tono estable %.4f",
                         cases[c].tempo, cases[c].lock, cases[c].semi, switch_at, got, steady);
                }
                if (cases[c].lock && cases[c].semi == 0.0f) {
                    for (uint32_t i = switch_at; i < switch_at + 512u; i++) {
                        if (fabsf(out[i] - src[i]) > 1e-5f) {
                            FAIL("al activar no sale primero lo que entra: muestra %u, %g frente a %g",
                                 i, out[i], src[i]);
                            break;
                        }
                    }
                }
                time_pitch(e, DECK_A, cases[c].lock, 1.0f, 0.0f);
                render_track(e, DECK_A, out + switch_at + before, 8192u, 256u);
                const double back = max_step(out, switch_at + before - 64u, switch_at + before + 8192u);
                if (back > steady * 1.05) {
                    FAIL("al volver a tempo 1 desde %.2f bloqueo %d: escalon %.4f, tono estable %.4f",
                         cases[c].tempo, cases[c].lock, back, steady);
                }
                tunner_engine_destroy(e);
            }
        }
    }
    printf("  5: mayor escalon al activar %.4f veces el del tono estable\n", worst);
    free(src);
    free(out);
}

/* 6. Nada de la posicion anterior. La anterior vale +0,8 y la nueva -0,2. */
static void check_new_only(const float* out, size_t n, const char* what) {
    int negative = 0;
    for (size_t i = 0u; i < n; i++) {
        if (out[i] > 0.05f) {
            FAIL("%s: suena la posicion anterior en la muestra %zu (%g)", what, i, out[i]);
            return;
        }
        if (out[i] < -0.15f) negative = 1;
    }
    if (!negative) FAIL("%s: la posicion nueva no suena", what);
}

static void test_position_change(void) {
    const size_t half = SR;
    float* old_pcm = constant(half * 2u, 0.8f);
    float* new_pcm = constant(half * 2u, -0.2f);
    float* both = constant(half * 2u, 0.8f);
    for (size_t i = half; i < half * 2u; i++) both[i] = -0.2f;
    float out[8192];
    static const float tempos[3] = {1.0f, 0.75f, 1.5f};
    for (int t = 0; t < 3; t++) {
        for (int lock = 0; lock < 2; lock++) {
            TunnerAudioEngine* e = engine_with(DECK_A, old_pcm, half * 2u);
            time_pitch(e, DECK_A, lock, tempos[t], 0.0f);
            render_track(e, DECK_A, out, 4096u, 256u);
            if (tunner_engine_load_track_buffer(e, DECK_A, new_pcm, NULL, (uint32_t)(half * 2u), 0u) != 0) exit(2);
            if (tempos[t] == 1.0f) time_pitch(e, DECK_A, lock, 1.05f, 0.0f);
            render_track(e, DECK_A, out, 8192u, 256u);
            check_new_only(out, 8192u, "tras cargar");
            tunner_engine_destroy(e);

            e = engine_with(DECK_B, both, half * 2u);
            time_pitch(e, DECK_B, lock, tempos[t], 0.0f);
            render_track(e, DECK_B, out, 4096u, 256u);
            if (tunner_engine_seek_track(e, DECK_B, (uint32_t)half) != 0) exit(2);
            if (tempos[t] == 1.0f) time_pitch(e, DECK_B, lock, 0.75f, 0.0f);
            render_track(e, DECK_B, out, 8192u, 256u);
            check_new_only(out, 8192u, "tras saltar en memoria");
            tunner_engine_destroy(e);
        }
    }
    free(old_pcm);
    free(new_pcm);
    free(both);
}

static void put_u16(FILE* f, uint32_t v) {
    fputc((int)(v & 0xffu), f);
    fputc((int)((v >> 8u) & 0xffu), f);
}
static void put_u32(FILE* f, uint32_t v) {
    put_u16(f, v & 0xffffu);
    put_u16(f, v >> 16u);
}

/* WAV mono de 16 bits: un tono si hz > 0; con 0, +0,8 en la primera mitad y
 * -0,2 despues; con hz < 0, -0,2 entero. */
static void write_wav(const char* path, uint32_t rate, uint32_t frames, double hz) {
    FILE* f = fopen(path, "wb");
    if (f == NULL) exit(2);
    fwrite("RIFF", 1, 4, f);
    put_u32(f, 36u + frames * 2u);
    fwrite("WAVEfmt ", 1, 8, f);
    put_u32(f, 16u);
    put_u16(f, 1u);
    put_u16(f, 1u);
    put_u32(f, rate);
    put_u32(f, rate * 2u);
    put_u16(f, 2u);
    put_u16(f, 16u);
    fwrite("data", 1, 4, f);
    put_u32(f, frames * 2u);
    for (uint32_t i = 0u; i < frames; i++) {
        double v = hz > 0.0 ? 0.5 * sin(2.0 * PI_D * hz * (double)i / rate)
                            : (hz == 0.0 && i < frames / 2u ? 0.8 : -0.2);
        put_u16(f, (uint32_t)(uint16_t)(int16_t)lrint(v * 32767.0));
    }
    if (fclose(f) != 0) exit(2);
}

/* El lector va en otro hilo: espera a que el anillo tenga lo que se va a pedir
 * o a que el archivo haya terminado. */
static void wait_buffered(TunnerAudioEngine* e, uint32_t track, uint32_t frames) {
    const struct timespec one_ms = {0, 1000000L};
    for (int i = 0; i < 2000; i++) {
        if (tunner_engine_get_file_stream_state(e, track) == TUNNER_FILE_STREAM_EOF) return;
        if (tunner_engine_get_file_stream_buffered_frames(e, track) >= frames) return;
        (void)nanosleep(&one_ms, NULL);
    }
    FAIL("el lector del archivo no llego a %u muestras", frames);
}

/* Cancion en disco: el primer bloque abre el anillo o descarta el viejo, y los
 * demas esperan al lector. */
static void render_file(TunnerAudioEngine* e, uint32_t track, float* dst, uint32_t total) {
    render_track(e, track, dst, 256u, 256u);
    for (uint32_t done = 256u; done < total; done += 256u) {
        wait_buffered(e, track, 4096u);
        render_track(e, track, dst + done, 256u, 256u);
    }
}

static void test_file_seek(const char* path) {
    const uint32_t frames = SR * 4u;
    write_wav(path, SR, frames, 0.0);
    static const float tempos[3] = {1.0f, 0.75f, 1.5f};
    float out[8192];
    float stereo[512];
    for (int t = 0; t < 3; t++) {
        for (int lock = 0; lock < 2; lock++) {
            TunnerAudioEngine* e = tunner_engine_create(SR, 256u);
            if (tunner_engine_start_file_stream(e, DECK_A, path) != 0) exit(2);
            time_pitch(e, DECK_A, lock, tempos[t], 0.0f);
            render(e, stereo, 256u);
            for (int i = 0; i < 16; i++) {
                wait_buffered(e, DECK_A, 4096u);
                render(e, stereo, 256u);
            }
            if (tunner_engine_seek_file_stream(e, DECK_A, frames / 2u) != 0) exit(2);
            /* Espera a que el lector publique la posicion nueva. */
            const struct timespec one_ms = {0, 1000000L};
            for (int i = 0; i < 2000 && atomic_load(&e->tracks[DECK_A].file_stream_published_generation) !=
                     atomic_load(&e->tracks[DECK_A].file_stream_requested_generation); i++) {
                (void)nanosleep(&one_ms, NULL);
            }
            if (tempos[t] == 1.0f) time_pitch(e, DECK_A, lock, 0.75f, 0.0f);
            render_file(e, DECK_A, out, 8192u);
            check_new_only(out, 8192u, "tras saltar en un archivo");
            tunner_engine_destroy(e);
        }
    }
    unlink(path);
}

/* Cargar una cancion de disco sobre otra, este en memoria o en disco. */
static void test_song_change(const char* path, const char* new_path) {
    write_wav(path, SR, SR * 2u, 0.0);
    write_wav(new_path, SR, SR, -1.0);
    float* old_pcm = constant(SR, 0.8f);
    static const float tempos[3] = {1.0f, 0.75f, 1.5f};
    float out[8192];
    for (int t = 0; t < 3; t++) {
        for (int on_disk = 0; on_disk < 2; on_disk++) {
            TunnerAudioEngine* e = engine_with(DECK_A, old_pcm, SR);
            if (on_disk && tunner_engine_start_file_stream(e, DECK_A, path) != 0) exit(2);
            time_pitch(e, DECK_A, 1, tempos[t], 0.0f);
            if (on_disk) render_file(e, DECK_A, out, 4096u);
            else render_track(e, DECK_A, out, 4096u, 256u);
            if (tunner_engine_stop_file_stream(e, DECK_A) != 0 ||
                tunner_engine_start_file_stream(e, DECK_A, new_path) != 0) exit(2);
            if (tempos[t] == 1.0f) time_pitch(e, DECK_A, 1, 1.05f, 0.0f);
            render_file(e, DECK_A, out, 8192u);
            check_new_only(out, 8192u, on_disk ? "de disco a disco" : "de memoria a disco");
            tunner_engine_destroy(e);
        }
    }
    free(old_pcm);
    unlink(path);
    unlink(new_path);
}

/* 9. Cancion en disco. */
static int stream_gaps(const char* path, int lock, float tempo, uint32_t block,
                       double* out_hz) {
    TunnerAudioEngine* e = tunner_engine_create(SR, block);
    if (tunner_engine_start_file_stream(e, DECK_A, path) != 0) exit(2);
    time_pitch(e, DECK_A, lock, tempo, 0.0f);
    const size_t total = (size_t)(SR * 2u) / block * block;
    float* out = (float*)malloc(total * sizeof(float));
    uint32_t want = (uint32_t)((float)block * tempo) + 2048u;
    if (want > TUNNER_ENGINE_PCM_RING_FRAMES) want = TUNNER_ENGINE_PCM_RING_FRAMES;
    float stereo[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2];
    render(e, stereo, 16u); /* aplica las ordenes y abre el anillo */
    for (size_t done = 0u; done < total; done += block) {
        wait_buffered(e, DECK_A, want);
        render_track(e, DECK_A, out + done, block, block);
    }
    /* Huecos: ventanas de 2 ms sin senal, despues del arranque. */
    int gaps = 0;
    for (size_t at = 4800u; at + 96u <= total; at += 96u) {
        if (rms(out + at, 96u) < 0.1) gaps++;
    }
    *out_hz = frequency(out + 4800u, total - 4800u);
    free(out);
    tunner_engine_destroy(e);
    return gaps;
}

static void test_file_stream(const char* path) {
    static const uint32_t rates[2] = {44100u, 48000u};
    static const float tempos[3] = {0.5f, 1.05f, 2.0f};
    for (int r = 0; r < 2; r++) {
        write_wav(path, rates[r], rates[r] * 6u, 440.0);
        for (int t = 0; t < 3; t++) {
            for (int lock = 0; lock < 2; lock++) {
                double hz = 0.0;
                const int gaps = stream_gaps(path, lock, tempos[t], 1024u, &hz);
                const double want = 440.0 * (lock ? 1.0 : tempos[t]);
                if (gaps != 0 || fabs(hz / want - 1.0) > 0.005) {
                    FAIL("archivo a %u Hz, tempo %.2f bloqueo %d: %d huecos, %.2f Hz (se esperaban %.2f)",
                         rates[r], tempos[t], lock, gaps, hz, want);
                }
            }
        }
        for (int lock = 0; lock < 2; lock++) {
            double hz = 0.0;
            const int gaps = stream_gaps(path, lock, 2.0f, 4096u, &hz);
            printf("  9: bloque 4096, tempo 2, archivo %u Hz, bloqueo %d: %d ventanas de 2 ms sin senal\n",
                   rates[r], lock, gaps);
            if (gaps != 0) FAIL("bloque 4096 a tempo 2: %d huecos", gaps);
        }
        unlink(path);
    }
}

int main(void) {
    char dir[] = "./.tunner-time-pitch-XXXXXX";
    if (mkdtemp(dir) == NULL) return 1;
    char path[128];
    char new_path[128];
    snprintf(path, sizeof(path), "%s/song.wav", dir);
    snprintf(new_path, sizeof(new_path), "%s/new_song.wav", dir);
    test_commands();
    test_pitch_and_speed();
    test_block_independence();
    test_untouched();
    test_activation();
    test_position_change();
    test_file_seek(path);
    test_song_change(path, new_path);
    test_file_stream(path);
    rmdir(dir);
    /* 10. Todas las mezclas anteriores pasaron por render(). */
    if (forbidden_calls != 0u) FAIL("%u reservas o cerrojos durante la mezcla", forbidden_calls);
    if (failures != 0) {
        fprintf(stderr, "time_pitch_test: %d fallos\n", failures);
        return 1;
    }
    puts("PASS: time_pitch_test (platos, tempo, tono, bloques, saltos, archivo)");
    return 0;
}
