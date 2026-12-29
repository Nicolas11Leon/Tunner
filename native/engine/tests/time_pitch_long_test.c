#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
/* Cancion de cinco minutos en los dos platos: sin huecos ni cortes, cada tramo
 * a su hora y el final a los 300/tempo segundos. Llama a la cadena sin el resto
 * del motor (el camino completo lo cubre time_pitch_test.c) y reparte un hilo
 * por tempo. */
#include "tunner_audio_engine_internal.h"

#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#define SR 48000u
#define BLOCK 1024u
#define SEGMENT_S 10u
#define SEGMENTS 30u
#define PI_D 3.14159265358979323846
#define AMP 0.5

static atomic_int failures;
#define FAIL(...) do { \
    if (atomic_fetch_add(&failures, 1) < 40) { \
        fprintf(stderr, "FAIL time_pitch_long_test:%d: ", __LINE__); \
        fprintf(stderr, __VA_ARGS__); \
        fputc('\n', stderr); \
    } \
} while (0)

static double segment_hz(uint32_t k) { return 220.0 + 30.0 * (double)k; }

static double rms(const float* s, size_t n) {
    double sum = 0.0;
    for (size_t i = 0u; i < n; i++) sum += (double)s[i] * s[i];
    return sqrt(sum / (double)n);
}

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

static void check(const float* out, size_t frames, float tempo, int lock) {
    const double end_s = 300.0 / tempo;
    const double pitch = lock ? 1.0 : tempo;
    const size_t win = SR / 10u, small = SR / 100u;
    const size_t last_full = (size_t)((end_s - 0.05) * SR);
    /* Nivel: ventanas de 100 ms (nivel) y de 10 ms (cortes breves). */
    for (size_t at = 0u; at + win <= last_full; at += win) {
        const double r = rms(out + at, win);
        if (r < 0.9 * AMP / sqrt(2.0) || r > 1.1 * AMP / sqrt(2.0)) {
            FAIL("tempo %.2f bloqueo %d: nivel %.3f a los %.2f s", tempo, lock, r, (double)at / SR);
            break;
        }
    }
    for (size_t at = 0u; at + small <= last_full; at += small) {
        if (rms(out + at, small) < 0.5 * AMP / sqrt(2.0)) {
            FAIL("tempo %.2f bloqueo %d: corte a los %.3f s", tempo, lock, (double)at / SR);
            break;
        }
    }
    /* Cada tramo, justo despues de empezar y justo antes de acabar. */
    for (uint32_t k = 0u; k < SEGMENTS; k++) {
        const double from = (double)(k * SEGMENT_S) / tempo;
        const double to = (double)((k + 1u) * SEGMENT_S) / tempo;
        const double at[2] = {from + 0.05, to - 0.15};
        for (int i = 0; i < 2; i++) {
            const double hz = frequency(out + (size_t)(at[i] * SR), win);
            if (fabs(hz / (segment_hz(k) * pitch) - 1.0) > 0.01) {
                FAIL("tempo %.2f bloqueo %d: a los %.2f s suena %.1f Hz, se esperaban %.1f",
                     tempo, lock, at[i], hz, segment_hz(k) * pitch);
                return;
            }
        }
    }
    size_t end = 0u;
    for (size_t at = 0u; at + small <= frames; at += small) {
        if (rms(out + at, small) > 0.5 * AMP / sqrt(2.0)) end = at + small;
    }
    if (fabs((double)end / SR - end_s) > 0.05) {
        FAIL("tempo %.2f bloqueo %d: termina a los %.3f s, se esperaban %.3f", tempo, lock,
             (double)end / SR, end_s);
    }
}

typedef struct Run {
    TunnerAudioEngine* engine;
    float tempo;
    size_t frames;
    float* out;
    pthread_t thread;
} Run;

/* Los dos platos, el A con bloqueo y el B sin el, uno tras otro. */
static void* run_tempo(void* arg) {
    Run* run = (Run*)arg;
    float right[BLOCK];
    for (int deck = 0; deck < 2; deck++) {
        TunnerTrack* track = &run->engine->tracks[7 + deck];
        /* El primer bloque ya lo saco el motor entero. */
        memcpy(run->out, track->block_left, BLOCK * sizeof(float));
        for (size_t done = BLOCK; done < run->frames; done += BLOCK) {
            _tunner_time_pitch_render(run->engine, track, run->out + done, right, BLOCK);
        }
        check(run->out, run->frames, run->tempo, deck == 0);
    }
    return NULL;
}

static double seconds(clockid_t id) {
    struct timespec t;
    clock_gettime(id, &t);
    return (double)t.tv_sec + (double)t.tv_nsec * 1e-9;
}

int main(void) {
    static const float tempos[4] = {0.5f, 0.93f, 1.05f, 2.0f};
    const uint32_t song_frames = SR * SEGMENT_S * SEGMENTS;
    float* song = (float*)malloc(song_frames * sizeof(float));
    double phase = 0.0;
    for (uint32_t i = 0u; i < song_frames; i++) {
        song[i] = (float)(AMP * sin(phase));
        phase += 2.0 * PI_D * segment_hz(i / (SR * SEGMENT_S)) / SR;
        if (phase >= 2.0 * PI_D) phase -= 2.0 * PI_D;
    }
    const double wall = seconds(CLOCK_MONOTONIC);
    const double cpu = seconds(CLOCK_PROCESS_CPUTIME_ID);
    Run runs[4];
    float stereo[BLOCK * 2u];
    for (int t = 0; t < 4; t++) {
        Run* run = &runs[t];
        run->engine = tunner_engine_create(SR, BLOCK);
        run->tempo = tempos[t];
        run->frames = (size_t)((300.0 / tempos[t] + 1.0) * SR) / BLOCK * BLOCK;
        run->out = (float*)malloc(run->frames * sizeof(float));
        if (run->engine == NULL || run->out == NULL) {
            fprintf(stderr, "FAIL: no se pudo preparar el motor\n");
            return 2;
        }
        /* La cancion se comparte entre platos y motores: una copia por plato
         * serian casi 1 GB. */
        for (int deck = 0; deck < 2; deck++) {
            TunnerTrack* track = &run->engine->tracks[7 + deck];
            track->deck_buf_l = song;
            track->deck_buf_r = song;
            track->deck_buf_frames = song_frames;
            atomic_store(&track->source_type, TUNNER_SOURCE_DECK_BUFFER);
            atomic_store(&track->active, 1u);
            if (tunner_engine_enqueue_scalar(run->engine, TUNNER_CMD_SET_TRACK_TIME_PITCH,
                    7u + (uint32_t)deck, 0u, deck == 0, tempos[t], 0.0f) != 0) {
                FAIL("el plato %d rechaza la orden de tempo", deck);
            }
        }
        tunner_engine_render_block(run->engine, NULL, stereo, BLOCK);
        if (pthread_create(&run->thread, NULL, run_tempo, run) != 0) return 2;
    }
    for (int t = 0; t < 4; t++) {
        Run* run = &runs[t];
        pthread_join(run->thread, NULL);
        for (int deck = 0; deck < 2; deck++) {
            run->engine->tracks[7 + deck].deck_buf_l = NULL;
            run->engine->tracks[7 + deck].deck_buf_r = NULL;
        }
        tunner_engine_destroy(run->engine);
        free(run->out);
    }
    free(song);
    printf("  duracion: %.1f s de reloj, %.1f s de procesador\n",
           seconds(CLOCK_MONOTONIC) - wall, seconds(CLOCK_PROCESS_CPUTIME_ID) - cpu);
    if (atomic_load(&failures) != 0) {
        fprintf(stderr, "time_pitch_long_test: %d fallos\n", atomic_load(&failures));
        return 1;
    }
    puts("PASS: time_pitch_long_test (cinco minutos, tempos 0,5 a 2, con y sin bloqueo)");
    return 0;
}
