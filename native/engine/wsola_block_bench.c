/*
 * Linux microbenchmark for the full C11 audio render graph with persistent
 * WSOLA active on 1/4/8 tracks. Build tunner_audio_engine in Release mode:
 *
 * cc -O3 -std=c11 -I native/engine native/engine/wsola_block_bench.c \
 *   -L build/native-engine -Wl,-rpath,$PWD/build/native-engine \
 *   -ltunner_audio_engine -lm -o /tmp/wsola_block_bench
 * /tmp/wsola_block_bench
 *
 * Reports render_block_planar time per block, including source pull, all active
 * track DSP, bus/master processing and the limiter. It excludes OS/device I/O.
 */
#define _POSIX_C_SOURCE 200809L
#include "tunner_audio_engine.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

enum {
    MAX_INPUT_FRAMES = 1200,
    MAX_OUTPUT_FRAMES = 512,
    ITERATIONS = 2200,
    WARMUP_ITERATIONS = 200,
};

static uint64_t monotonic_ns(void) {
    struct timespec time;
    (void)clock_gettime(CLOCK_MONOTONIC, &time);
    return (uint64_t)time.tv_sec * 1000000000ull + (uint64_t)time.tv_nsec;
}

static int compare_u64(const void* left, const void* right) {
    uint64_t a = *(const uint64_t*)left;
    uint64_t b = *(const uint64_t*)right;
    return (a > b) - (a < b);
}

int main(void) {
    const uint32_t block_sizes[] = {128u, 256u, 512u};
    const double ratios[] = {0.5, 0.85, 1.15, 2.0};
    const int track_counts[] = {1, 4, 8};
    float input_left[MAX_INPUT_FRAMES];
    float input_right[MAX_INPUT_FRAMES];
    float output_left[MAX_OUTPUT_FRAMES];
    float output_right[MAX_OUTPUT_FRAMES];
    uint32_t random_state = 12345u;
    volatile float checksum = 0.0f;

    for (int i = 0; i < MAX_INPUT_FRAMES; ++i) {
        random_state = 1664525u * random_state + 1013904223u;
        input_left[i] = ((random_state >> 8) / (float)0xFFFFFF) * 2.0f - 1.0f;
        random_state = 1664525u * random_state + 1013904223u;
        input_right[i] = ((random_state >> 8) / (float)0xFFFFFF) * 2.0f - 1.0f;
    }

    for (size_t ratio_index = 0; ratio_index < sizeof(ratios) / sizeof(ratios[0]); ++ratio_index) {
        for (size_t block_index = 0; block_index < sizeof(block_sizes) / sizeof(block_sizes[0]); ++block_index) {
            for (size_t track_index = 0; track_index < sizeof(track_counts) / sizeof(track_counts[0]); ++track_index) {
                const double ratio = ratios[ratio_index];
                const uint32_t frames = block_sizes[block_index];
                const int tracks = track_counts[track_index];
                TunnerAudioEngine* engine = tunner_engine_create(48000u, frames);
                uint64_t elapsed_ns[ITERATIONS];
                if (engine == NULL) return 1;

                for (int track = 0; track < tracks; ++track) {
                    if (tunner_engine_load_track_buffer(
                            engine, (uint32_t)track, input_left, input_right,
                            MAX_INPUT_FRAMES, 1u) != 0 ||
                        tunner_engine_enqueue_scalar(
                            engine, TUNNER_CMD_SET_TRACK_TIME_PITCH,
                            (uint32_t)track, 0u, 1u, (float)ratio, 0.0f
                        ) != 0) {
                        tunner_engine_destroy(engine);
                        return 1;
                    }
                }

                for (int iteration = 0; iteration < ITERATIONS + WARMUP_ITERATIONS; ++iteration) {
                    const uint64_t begin = monotonic_ns();
                    int32_t status = tunner_engine_render_block_planar(
                        engine, NULL, NULL, output_left, output_right, frames
                    );
                    const uint64_t elapsed = monotonic_ns() - begin;
                    if (status != 0) {
                        tunner_engine_destroy(engine);
                        return 1;
                    }
                    checksum += output_left[frames - 1u] + output_right[frames - 1u];
                    if (iteration >= WARMUP_ITERATIONS) {
                        elapsed_ns[iteration - WARMUP_ITERATIONS] = elapsed;
                    }
                }

                qsort(elapsed_ns, ITERATIONS, sizeof(elapsed_ns[0]), compare_u64);
                printf("ratio=%.2f block=%u tracks=%d p50=%.3fms p95=%.3fms "
                       "p99=%.3fms max=%.3fms budget=%.3fms\n",
                       ratio, frames, tracks,
                       elapsed_ns[ITERATIONS / 2] / 1e6,
                       elapsed_ns[ITERATIONS * 95 / 100] / 1e6,
                       elapsed_ns[ITERATIONS * 99 / 100] / 1e6,
                       elapsed_ns[ITERATIONS - 1] / 1e6,
                       frames / 48.0);
                tunner_engine_destroy(engine);
            }
        }
    }

    fprintf(stderr, "checksum=%g\n", (double)checksum);
    return 0;
}
