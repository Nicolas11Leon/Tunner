#include "tunner_audio_engine.h"

#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

static volatile int rendering = 0;
static volatile int realtime_violation = 0;

void* __real_malloc(size_t size);
void* __real_calloc(size_t count, size_t size);
void* __real_realloc(void* ptr, size_t size);
void __real_free(void* ptr);
int __real_pthread_mutex_lock(pthread_mutex_t* mutex);

void* __wrap_malloc(size_t size) {
    if (rendering) realtime_violation = 1;
    return __real_malloc(size);
}

void* __wrap_calloc(size_t count, size_t size) {
    if (rendering) realtime_violation = 1;
    return __real_calloc(count, size);
}

void* __wrap_realloc(void* ptr, size_t size) {
    if (rendering) realtime_violation = 1;
    return __real_realloc(ptr, size);
}

void __wrap_free(void* ptr) {
    if (rendering) realtime_violation = 1;
    __real_free(ptr);
}

int __wrap_pthread_mutex_lock(pthread_mutex_t* mutex) {
    if (rendering) realtime_violation = 1;
    return __real_pthread_mutex_lock(mutex);
}

static int enqueue(
    TunnerAudioEngine* engine,
    uint32_t type,
    uint32_t target,
    uint32_t aux,
    uint32_t value_u1,
    float value_f1,
    float value_f2
) {
    return tunner_engine_enqueue_scalar(
        engine, type, target, aux, value_u1, value_f1, value_f2
    );
}

static void render(TunnerAudioEngine* engine, float* out, uint32_t frames) {
    rendering = 1;
    tunner_engine_render_block(engine, NULL, out, frames);
    rendering = 0;
}

static double measure_rms(TunnerAudioEngine* engine, uint32_t blocks) {
    float output[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2];
    double sum_squares = 0.0;
    uint64_t sample_count = 0u;
    for (uint32_t block = 0u; block < blocks; block++) {
        render(engine, output, 256u);
        for (uint32_t frame = 0u; frame < 256u; frame++) {
            sum_squares += (double)output[frame * 2u] * output[frame * 2u];
            sum_squares += (double)output[frame * 2u + 1u] * output[frame * 2u + 1u];
            sample_count += 2u;
        }
    }
    return sqrt(sum_squares / (double)sample_count);
}

int main(void) {
    TunnerAudioEngine* engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) return 1;

    if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER, 0u, 0u, 0u, -0.3f, 50.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, 220.0f, 0.5f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 1u, 0u, 1u, 110.0f, 1.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_ROUTE_BUS, 1u, 1u, 0u, 0.0f, 0.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_BUS_MUTE, 1u, 0u, 1u, 0.0f, 0.0f) != 0) {
        tunner_engine_destroy(engine);
        return 2;
    }

    float output[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2];
    for (uint32_t i = 0u; i < 20u; i++) render(engine, output, 256u);
    const double baseline_rms = measure_rms(engine, 16u);

    if (enqueue(engine, TUNNER_CMD_SET_TRACK_SIDECHAIN_ROUTE, 0u, 1u, 1u, 0.0f, 0.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SIDECHAIN_DYNAMICS, 0u, 0u, 0u, -18.0f, 4.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SIDECHAIN_TIMES, 0u, 0u, 0u, 10.0f, 180.0f) != 0) {
        tunner_engine_destroy(engine);
        return 3;
    }
    for (uint32_t i = 0u; i < 32u; i++) render(engine, output, 256u);
    const double ducked_rms = measure_rms(engine, 16u);
    if (!(ducked_rms < baseline_rms * 0.5)) {
        fprintf(stderr, "sidechain reduction too small: base=%f ducked=%f\n", baseline_rms, ducked_rms);
        tunner_engine_destroy(engine);
        return 4;
    }

    /* Invalid changes and self-key route must preserve the live configuration. */
    if (enqueue(engine, TUNNER_CMD_SET_TRACK_SIDECHAIN_DYNAMICS, 0u, 0u, 0u, 1.0f, 4.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SIDECHAIN_ROUTE, 0u, 0u, 1u, 0.0f, 0.0f) != 0) {
        tunner_engine_destroy(engine);
        return 5;
    }
    const double still_ducked_rms = measure_rms(engine, 16u);
    if (!(still_ducked_rms < baseline_rms * 0.5)) {
        fprintf(stderr, "invalid sidechain command changed configuration: %f\n", still_ducked_rms);
        tunner_engine_destroy(engine);
        return 6;
    }

    /* Disabling releases back to unity without a discontinuous bypass step. */
    if (enqueue(engine, TUNNER_CMD_SET_TRACK_SIDECHAIN_ROUTE, 0u, 1u, 0u, 0.0f, 0.0f) != 0) {
        tunner_engine_destroy(engine);
        return 7;
    }
    for (uint32_t i = 0u; i < 80u; i++) render(engine, output, 256u);
    const double released_rms = measure_rms(engine, 16u);
    if (fabs(released_rms - baseline_rms) > baseline_rms * 0.05) {
        fprintf(stderr, "sidechain release did not restore unity: base=%f released=%f\n", baseline_rms, released_rms);
        tunner_engine_destroy(engine);
        return 8;
    }

    if (realtime_violation) {
        fprintf(stderr, "allocation/free/mutex observed during sidechain render\n");
        tunner_engine_destroy(engine);
        return 9;
    }
    tunner_engine_destroy(engine);
    puts("PASS: sidechain ducking, invalid-command retention, index-independent key and release");
    return 0;
}
