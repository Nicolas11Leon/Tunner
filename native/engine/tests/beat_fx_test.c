#include "tunner_audio_engine.h"

#include <assert.h>
#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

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

static void render_block(TunnerAudioEngine* engine, float* out, uint32_t frames) {
    rendering = 1;
    tunner_engine_render_block(engine, NULL, out, frames);
    rendering = 0;
}

static void test_echo_bpm_sync(void) {
    TunnerDjBeatFx* fx = tunner_dj_beat_fx_create(48000u);
    assert(fx != NULL);

    /* 120 BPM, 1/2 beat = 0.25s = 12000 muestras */
    tunner_dj_beat_fx_set_timing(fx, 120.0f, 0.5f);
    tunner_dj_beat_fx_set(fx, TUNNER_BEAT_FX_ECHO, 1u, 1.0f, 0.5f, 0.0f);

    const uint32_t total = 16000u;
    float* l = (float*)calloc(total, sizeof(float));
    float* r = (float*)calloc(total, sizeof(float));
    assert(l != NULL && r != NULL);
    l[0] = 1.0f;
    r[0] = 1.0f;

    tunner_dj_beat_fx_process_stereo(fx, l, r, total);
    assert(fabsf(l[12000]) > 0.5f);
    assert(fabsf(r[12000]) > 0.5f);

    free(l);
    free(r);
    tunner_dj_beat_fx_destroy(fx);
}

static void test_flanger_phaser_gater_brake(void) {
    TunnerDjBeatFx* fx = tunner_dj_beat_fx_create(48000u);
    assert(fx != NULL);
    tunner_dj_beat_fx_set_timing(fx, 120.0f, 0.25f);

    const uint32_t frames = 4096u;
    float l[4096];
    float r[4096];

    const uint32_t modes[4] = {
        TUNNER_BEAT_FX_FLANGER,
        TUNNER_BEAT_FX_PHASER,
        TUNNER_BEAT_FX_GATER,
        TUNNER_BEAT_FX_VINYL_BRAKE
    };
    for (uint32_t m = 0u; m < 4u; m++) {
        tunner_dj_beat_fx_set(fx, modes[m], 1u, 0.8f, 0.5f, 2.0f);
        for (uint32_t i = 0u; i < frames; i++) {
            float s = sinf(2.0f * 3.14159265f * 440.0f * (float)i / 48000.0f);
            l[i] = s;
            r[i] = s;
        }
        tunner_dj_beat_fx_process_stereo(fx, l, r, frames);
        float energy = 0.0f;
        for (uint32_t i = 0u; i < frames; i++) {
            assert(isfinite(l[i]) && isfinite(r[i]));
            energy += fabsf(l[i]) + fabsf(r[i]);
        }
        assert(energy > 1.0f);
    }

    /* Verificar que Vinyl Brake desacelera hasta silencio tras completar su duracion */
    tunner_dj_beat_fx_set_timing(fx, 120.0f, 0.125f); /* 62.5 ms = 3000 muestras */
    tunner_dj_beat_fx_set(fx, TUNNER_BEAT_FX_VINYL_BRAKE, 1u, 1.0f, 0.5f, 0.0f);
    for (int blk = 0; blk < 4; blk++) {
        for (uint32_t i = 0u; i < 2048u; i++) {
            float s = sinf(2.0f * 3.14159265f * 440.0f * (float)i / 48000.0f);
            l[i] = s;
            r[i] = s;
        }
        tunner_dj_beat_fx_process_stereo(fx, l, r, 2048u);
    }
    assert(fabsf(l[2047]) < 1e-4f);

    tunner_dj_beat_fx_destroy(fx);
}

static void test_engine_rt_safety(void) {
    TunnerAudioEngine* engine = tunner_engine_create(48000u, 256u);
    assert(engine != NULL);
    assert(tunner_engine_enqueue_scalar(
        engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, 440.0f, 0.25f
    ) == 0);

    float out[512];
    for (uint32_t mode = TUNNER_BEAT_FX_ECHO; mode <= TUNNER_BEAT_FX_VINYL_BRAKE; mode++) {
        assert(tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_TRACK_BEAT_FX_TIMING, 0u, 0u, 0u, 128.0f, 0.5f
        ) == 0);
        assert(tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_TRACK_BEAT_FX, 0u, mode, 1u, 0.6f, 0.5f
        ) == 0);
        render_block(engine, out, 256u);
        assert(realtime_violation == 0);
        for (uint32_t i = 0u; i < 512u; i++) {
            assert(isfinite(out[i]));
        }
    }

    tunner_engine_destroy(engine);
}

int main(void) {
    test_echo_bpm_sync();
    test_flanger_phaser_gater_brake();
    test_engine_rt_safety();
    printf("PASS: beat_fx_test (Echo, Flanger, Phaser, Gater, Vinyl Brake, 0 RT violations)\n");
    return 0;
}
