#define _POSIX_C_SOURCE 200809L
#include "tunner_audio_engine.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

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
    for (uint32_t i = 0; i < frames; i++) put_u16(file, 8192u);
    int result = fclose(file);
    return result == 0 ? 0 : -1;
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
        tunner_engine_render_block(engine, NULL, output, frames);
        uint32_t state = tunner_engine_get_file_stream_state(engine, 0u);
        if (state == TUNNER_FILE_STREAM_EOF || state == TUNNER_FILE_STREAM_ERROR) {
            return (int)state;
        }
        sleep_one_ms();
    }
    return -1;
}

int main(void) {
    /* A private 0700 directory prevents other users from swapping test files. */
    char temp_dir[] = "/tmp/tunner-file-stream-XXXXXX";
    if (mkdtemp(temp_dir) == NULL) return 1;
    char path[256];
    char large_path[256];
    int path_size = snprintf(path, sizeof(path), "%s/small.wav", temp_dir);
    int large_path_size = snprintf(
        large_path, sizeof(large_path), "%s/large.wav", temp_dir
    );
    if (path_size < 0 || path_size >= (int)sizeof(path) ||
        large_path_size < 0 || large_path_size >= (int)sizeof(large_path)) {
        rmdir(temp_dir);
        return 1;
    }
    if (write_wave(path, 4096u) != 0) return 2;

    /* 50 MiB of mono PCM payload, sparse on disk; producer must stop at ring capacity. */
    if (write_sparse_large_wave(large_path, 26214400u) != 0) return 14;

    TunnerAudioEngine* engine = tunner_engine_create(48000u, 128u);
    if (engine == NULL) return 3;
    float output[256];
    if (tunner_engine_start_file_stream(engine, 0u, path) != 0) return 4;
    if (render_until_terminal(engine, output, 128u) != TUNNER_FILE_STREAM_EOF) return 5;

    int nonzero = 0;
    for (uint32_t block = 0; block < 40u; block++) {
        tunner_engine_render_block(engine, NULL, output, 128u);
        for (uint32_t i = 0; i < 256u; i++) {
            if (fabsf(output[i]) > 0.001f) nonzero = 1;
        }
    }
    if (!nonzero) return 6;
    for (uint32_t i = 0; i < 256u; i++) {
        if (fabsf(output[i]) > 0.0001f) return 12;
    }
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 7;
    tunner_engine_render_block(engine, NULL, output, 128u);
    if (tunner_engine_get_file_stream_state(engine, 0u) != TUNNER_FILE_STREAM_STOPPED) return 8;

    if (tunner_engine_start_file_stream(engine, 0u, path) != 0) return 9;
    if (render_until_terminal(engine, output, 128u) != TUNNER_FILE_STREAM_EOF) return 10;
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 11;
    if (tunner_engine_start_file_stream(engine, 0u, large_path) != 0) return 15;
    tunner_engine_render_block(engine, NULL, output, 128u);
    sleep_one_ms();
    if (tunner_engine_get_file_stream_state(engine, 0u) != TUNNER_FILE_STREAM_RUNNING) return 16;
    uint32_t buffered = tunner_engine_get_file_stream_buffered_frames(engine, 0u);
    if (buffered == 0u || buffered > TUNNER_ENGINE_PCM_RING_FRAMES) return 17;
    if (tunner_engine_stop_file_stream(engine, 0u) != 0) return 18;
    tunner_engine_destroy(engine);
    unlink(path);
    unlink(large_path);
    rmdir(temp_dir);
    puts("file streaming EOF, bounded 50 MiB source, stop and restart passed");
    return 0;
}
