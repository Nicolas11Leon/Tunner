#define _POSIX_C_SOURCE 200809L
#include "tunner_audio_engine.h"

#include <math.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/types.h>
#include <unistd.h>

static _Thread_local int measuring_render;
static _Thread_local unsigned forbidden_render_calls;
void *__real_malloc(size_t);
void *__real_calloc(size_t, size_t);
void *__real_realloc(void *, size_t);
void __real_free(void *);
int __real_pthread_mutex_lock(pthread_mutex_t *);
FILE *__real_fopen(const char *, const char *);
size_t __real_fread(void *, size_t, size_t, FILE *);
int __real_fseek(FILE *, long, int);
int __real_fclose(FILE *);
int __real_open(const char *, int, ...);
ssize_t __real_read(int, void *, size_t);
int __real_nanosleep(const struct timespec *, struct timespec *);

void *__wrap_malloc(size_t size) { forbidden_render_calls += measuring_render; return __real_malloc(size); }
void *__wrap_calloc(size_t n, size_t size) { forbidden_render_calls += measuring_render; return __real_calloc(n, size); }
void *__wrap_realloc(void *p, size_t size) { forbidden_render_calls += measuring_render; return __real_realloc(p, size); }
void __wrap_free(void *p) { forbidden_render_calls += measuring_render; __real_free(p); }
int __wrap_pthread_mutex_lock(pthread_mutex_t *p) { forbidden_render_calls += measuring_render; return __real_pthread_mutex_lock(p); }
FILE *__wrap_fopen(const char *p, const char *m) { forbidden_render_calls += measuring_render; return __real_fopen(p, m); }
size_t __wrap_fread(void *p, size_t s, size_t n, FILE *f) { forbidden_render_calls += measuring_render; return __real_fread(p, s, n, f); }
int __wrap_fseek(FILE *f, long o, int w) { forbidden_render_calls += measuring_render; return __real_fseek(f, o, w); }
int __wrap_fclose(FILE *f) { forbidden_render_calls += measuring_render; return __real_fclose(f); }
int __wrap_open(const char *p, int flags, ...) {
    forbidden_render_calls += measuring_render;
    if ((flags & O_CREAT) != 0) {
        va_list args;
        va_start(args, flags);
        int mode = va_arg(args, int);
        va_end(args);
        return __real_open(p, flags, mode);
    }
    return __real_open(p, flags);
}
ssize_t __wrap_read(int fd, void *p, size_t n) { forbidden_render_calls += measuring_render; return __real_read(fd, p, n); }
int __wrap_nanosleep(const struct timespec *r, struct timespec *m) { forbidden_render_calls += measuring_render; return __real_nanosleep(r, m); }

static void render_block_measured(TunnerAudioEngine *engine, float *output) {
    measuring_render = 1;
    tunner_engine_render_block(engine, NULL, output, 128u);
    measuring_render = 0;
}

static void put_u16(FILE* file, uint16_t value);
static void put_u32(FILE* file, uint32_t value);

static void write_wave_header(FILE* file, uint32_t frames) {
    const uint32_t data_bytes = frames * 2u;
    fwrite("RIFF", 1, 4, file);
    put_u32(file, 36u + data_bytes);
    fwrite("WAVEfmt ", 1, 8, file);
    put_u32(file, 16u);
    put_u16(file, 1u);
    put_u16(file, 1u);
    put_u32(file, 48000u);
    put_u32(file, 96000u);
    put_u16(file, 2u);
    put_u16(file, 16u);
    fwrite("data", 1, 4, file);
    put_u32(file, data_bytes);
}

static void put_u16(FILE* file, uint16_t value) {
    fputc((int)(value & 0xffu), file);
    fputc((int)((value >> 8u) & 0xffu), file);
}

static void put_u32(FILE* file, uint32_t value) {
    put_u16(file, (uint16_t)(value & 0xffffu));
    put_u16(file, (uint16_t)(value >> 16u));
}

static int write_wave(const char* path, uint32_t frames) {
    FILE* file = fopen(path, "wb");
    if (file == NULL) return -1;
    write_wave_header(file, frames);
    for (uint32_t i = 0; i < frames; i++) {
        put_u16(file, i < frames / 2u ? 16384u : 4096u);
    }
    int result = fclose(file);
    return result == 0 ? 0 : -1;
}

static int write_tempo_wave(const char* path, uint32_t frames, double bpm) {
    FILE* file = fopen(path, "wb");
    if (file == NULL) return -1;
    write_wave_header(file, frames);
    const uint32_t interval = (uint32_t)llround(48000.0 * 60.0 / bpm);
    for (uint32_t i = 0u; i < frames; i++) {
        uint16_t sample = 0u;
        const uint32_t phase = i % interval;
        if (phase < 120u) {
            const double value = 0.75 * (1.0 - (double)phase / 120.0);
            sample = (uint16_t)(int16_t)lrint(value * 32767.0);
        }
        put_u16(file, sample);
    }
    return fclose(file) == 0 ? 0 : -1;
}

static int write_sparse_large_wave(const char* path, uint32_t frames) {
    FILE* file = fopen(path, "wb");
    if (file == NULL) return -1;
    const uint32_t data_bytes = frames * 2u;
    write_wave_header(file, frames);
    int result = ftruncate(fileno(file), (off_t)44u + data_bytes);
    int close_result = fclose(file);
    return result == 0 && close_result == 0 ? 0 : -1;
}

static void sleep_one_ms(void) {
    struct timespec delay = {0, 1000000L};
    (void)nanosleep(&delay, NULL);
}

static int render_until_terminal(TunnerAudioEngine* engine, float* output, uint32_t frames) {
    for (uint32_t attempt = 0; attempt < 1000u; attempt++) {
        render_block_measured(engine, output);
        uint32_t state = tunner_engine_get_file_stream_state(engine, 0u);
        if (state == TUNNER_FILE_STREAM_EOF || state == TUNNER_FILE_STREAM_ERROR) {
            return (int)state;
        }
        sleep_one_ms();
    }
    return -1;
}

int main(int argc, char** argv) {
    if (argc != 2) return 20;
    /* A private 0700 directory in the checkout avoids shared-temp races. */
    char temp_dir[] = "./.tunner-file-stream-XXXXXX";
    if (mkdtemp(temp_dir) == NULL) return 1;
    char path[256];
    char large_path[256];
    char corrupt_path[256];
    char tempo_path[256];
    int path_size = snprintf(path, sizeof(path), "%s/small.wav", temp_dir);
    int large_path_size = snprintf(
        large_path, sizeof(large_path), "%s/large.wav", temp_dir
    );
    int corrupt_path_size = snprintf(
        corrupt_path, sizeof(corrupt_path), "%s/corrupt.flac", temp_dir
    );
    int tempo_path_size = snprintf(
        tempo_path, sizeof(tempo_path), "%s/tempo.wav", temp_dir
    );
    if (path_size < 0 || path_size >= (int)sizeof(path) ||
        large_path_size < 0 || large_path_size >= (int)sizeof(large_path) ||
        corrupt_path_size < 0 || corrupt_path_size >= (int)sizeof(corrupt_path) ||
        tempo_path_size < 0 || tempo_path_size >= (int)sizeof(tempo_path)) {
        rmdir(temp_dir);
        return 1;
    }
    if (write_wave(path, 4096u) != 0) return 2;
    FILE* corrupt = fopen(corrupt_path, "wb");
    if (corrupt == NULL) return 30;
    int corrupt_write_result = fputs("not an audio file", corrupt);
    int corrupt_close_result = fclose(corrupt);
    if (corrupt_write_result < 0 || corrupt_close_result != 0) return 30;

    /* 50 MiB of mono PCM payload, sparse on disk; producer must stop at ring capacity. */
    if (write_sparse_large_wave(large_path, 26214400u) != 0) return 14;
    if (write_tempo_wave(tempo_path, 48000u * 12u, 128.0) != 0) return 35;
    double tempo_bpm = 0.0;
    uint64_t tempo_frames = 0u;
    uint32_t tempo_sample_rate = 0u;
    float waveform_summary[96u * 3u];
    int tempo_result = tunner_engine_analyze_file_tempo(
        tempo_path, &tempo_bpm, &tempo_frames, &tempo_sample_rate,
        waveform_summary, 96u * 3u
    );
    if (tempo_result != 1 || fabs(tempo_bpm - 128.0) > 1.0 ||
        tempo_sample_rate != 44100u ||
        tempo_frames < (uint64_t)tempo_sample_rate * 11u ||
        tempo_frames > (uint64_t)tempo_sample_rate * 13u) {
        fprintf(stderr, "incremental BPM mismatch result=%d bpm=%.3f rate=%u frames=%llu\n",
                tempo_result, tempo_bpm, tempo_sample_rate,
                (unsigned long long)tempo_frames);
        return 36;
    }
    float key_samples[66150u];
    if (tunner_engine_read_file_key_samples(tempo_path, key_samples, 66149u) != -1 ||
        tunner_engine_read_file_key_samples(corrupt_path, key_samples, 66150u) >= 0) return 38;
    int key_count = tunner_engine_read_file_key_samples(tempo_path, key_samples, 66150u);
    if (key_count != 66150) return 39;

    int waveform_nonzero = 0;
    for (uint32_t i = 0u; i < 96u * 3u; i++) {
        if (waveform_summary[i] > 0.0f) waveform_nonzero = 1;
    }
    if (!waveform_nonzero) return 37;
    float detailed_waveform[1536u * 3u] = {0.0f};
    tempo_result = tunner_engine_analyze_file_tempo(
        tempo_path, &tempo_bpm, &tempo_frames, &tempo_sample_rate,
        detailed_waveform, 1536u * 3u
    );
    if (tempo_result != 1 || fabs(tempo_bpm - 128.0) > 1.0) return 40;
    int detailed_nonzero = 0;
    for (uint32_t i = 96u * 3u; i < 1536u * 3u; i++) {
        if (detailed_waveform[i] > 0.0f) detailed_nonzero = 1;
    }
    if (!detailed_nonzero) return 41;


    /* A buffered_engine deck must wrap within the selected half-open region. */
    TunnerAudioEngine* buffered_engine = tunner_engine_create(48000u, 128u);
    if (buffered_engine == NULL) return 45;
    float deck_pcm[1024u];
    float deck_output[256u];
    for (uint32_t i = 0u; i < 1024u; i++) deck_pcm[i] = i < 256u ? 0.1f : 0.8f;
    if (tunner_engine_load_track_buffer(buffered_engine, 0u, deck_pcm, NULL, 1024u, 0u) != 0 ||
        tunner_engine_set_track_loop_region(buffered_engine, 0u, 128u, 256u, 1u) != 0 ||
        tunner_engine_seek_track(buffered_engine, 0u, 128u) != 0) return 46;
    int buffered_engine_audible = 0;
    for (uint32_t block = 0u; block < 12u; block++) {
        render_block_measured(buffered_engine, deck_output);
        if (block >= 4u) {
            for (uint32_t i = 0u; i < 256u; i++) {
                if (fabsf(deck_output[i]) > 0.3f) return 47;
                if (fabsf(deck_output[i]) > 0.02f) buffered_engine_audible = 1;
            }
        }
    }
    tunner_engine_destroy(buffered_engine);
    if (!buffered_engine_audible) return 48;

    TunnerAudioEngine* engine = tunner_engine_create(48000u, 128u);
    if (engine == NULL) return 3;
    float output[256];
    if (tunner_engine_start_file_stream(engine, 0u, path) != 0) return 4;
    if (render_until_terminal(engine, output, 128u) != TUNNER_FILE_STREAM_EOF) return 5;

    /* Seek while the SPSC contains old-generation frames; callback must flush them. */
    if (tunner_engine_seek_file_stream(engine, 0u, 3072u) != 0) return 21;
    /* The master limiter has a 5 ms look-ahead buffer; let its pre-seek tail drain. */
    for (uint32_t block = 0; block < 4u; block++) {
        render_block_measured(engine, output);
        sleep_one_ms();
    }
    int saw_new_generation = 0;
    for (uint32_t attempt = 0; attempt < 100u; attempt++) {
        render_block_measured(engine, output);
        for (uint32_t i = 0; i < 256u; i++) {
            if (fabsf(output[i]) > 0.3f) {
                fprintf(stderr, "seek generation leaked sample %.6f at attempt %u\n",
                        output[i], attempt);
                return 22;
            }
            if (fabsf(output[i]) > 0.02f) saw_new_generation = 1;
        }
        if (saw_new_generation) break;
        sleep_one_ms();
    }
    if (!saw_new_generation) return 23;

    if (tunner_engine_set_track_loop_region(engine, 0u, 10u, 10u, 1u) != -1 ||
        tunner_engine_set_track_loop_region(engine, 0u, 3072u, 3584u, 1u) != 0 ||
        tunner_engine_seek_file_stream(engine, 0u, 3072u) != 0) return 42;
    int region_audible = 0;
    for (uint32_t block = 0u; block < 80u; block++) {
        render_block_measured(engine, output);
        if (block >= 8u) {
            for (uint32_t i = 0u; i < 256u; i++) {
                if (fabsf(output[i]) > 0.3f) return 43;
                if (fabsf(output[i]) > 0.02f) region_audible = 1;
            }
        }
        sleep_one_ms();
    }
    if (!region_audible || tunner_engine_get_file_stream_state(engine, 0u) != TUNNER_FILE_STREAM_RUNNING ||
        tunner_engine_set_track_loop_region(engine, 0u, 0u, 0u, 0u) != 0 ||
        tunner_engine_seek_file_stream(engine, 0u, 3072u) != 0) return 44;

    if (tunner_engine_set_file_stream_loop(engine, 0u, 1u) != 0) return 24;
    int loop_audible = 0;
    for (uint32_t block = 0; block < 40u; block++) {
        render_block_measured(engine, output);
        for (uint32_t i = 0; i < 256u; i++) {
            if (fabsf(output[i]) > 0.02f) loop_audible = 1;
        }
        sleep_one_ms();
    }
    if (!loop_audible) return 25;
    if (tunner_engine_set_file_stream_loop(engine, 0u, 0u) != 0) return 26;

    int nonzero = 0;
    for (uint32_t block = 0; block < 40u; block++) {
        render_block_measured(engine, output);
        for (uint32_t i = 0; i < 256u; i++) {
            if (fabsf(output[i]) > 0.001f) nonzero = 1;
        }
    }
    if (!nonzero) return 6;
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 7;
    render_block_measured(engine, output);
    if (tunner_engine_get_file_stream_state(engine, 0u) != TUNNER_FILE_STREAM_STOPPED) return 8;

    if (tunner_engine_start_file_stream(engine, 0u, path) != 0) return 9;
    if (render_until_terminal(engine, output, 128u) != TUNNER_FILE_STREAM_EOF) return 10;
    for (uint32_t block = 0; block < 40u; block++) {
        render_block_measured(engine, output);
    }
    for (uint32_t i = 0; i < 256u; i++) {
        if (fabsf(output[i]) > 0.0001f) return 12;
    }
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 11;
    if (tunner_engine_start_file_stream(engine, 0u, large_path) != 0) return 15;
    render_block_measured(engine, output);
    /* El lector se ejecuta en otro hilo; esperar su primera escritura con límite. */
    uint32_t buffered = 0u;
    for (uint32_t attempt = 0u; attempt < 1000u; attempt++) {
        buffered = tunner_engine_get_file_stream_buffered_frames(engine, 0u);
        if (buffered != 0u) break;
        sleep_one_ms();
    }
    if (tunner_engine_get_file_stream_state(engine, 0u) != TUNNER_FILE_STREAM_RUNNING) return 16;
    if (buffered == 0u || buffered > TUNNER_ENGINE_PCM_RING_FRAMES) return 17;
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 18;
    if (tunner_engine_start_file_stream(engine, 0u, argv[1]) != 0) return 27;
    if (render_until_terminal(engine, output, 128u) != TUNNER_FILE_STREAM_EOF) return 28;
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 29;
    if (tunner_engine_start_file_stream(engine, 0u, corrupt_path) != 0) return 31;
    if (render_until_terminal(engine, output, 128u) != TUNNER_FILE_STREAM_ERROR) return 32;
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 33;
    if (forbidden_render_calls != 0u) {
        fprintf(stderr, "file-backed render made %u forbidden calls\n",
                forbidden_render_calls);
        return 34;
    }
    tunner_engine_destroy(engine);
    unlink(path);
    unlink(large_path);
    unlink(corrupt_path);
    unlink(tempo_path);
    rmdir(temp_dir);
    puts("file streaming WAV/FLAC, seek generations, loop, EOF, bounded source and stop passed");
    return 0;
}
