#include "tunner_audio_engine_internal.h"
#include "tunner_sf2_synth.h"

#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if !TUNNER_HAS_MINIAUDIO
#error "sf2_voice_pool_test must compile the production miniaudio callback."
#endif

#ifndef TUNNER_TEST_SF2_PATH
#error "TUNNER_TEST_SF2_PATH must point to the repository SoundFont fixture."
#endif

enum {
    kPoolMaxVoices = 8,
    kBlockFrames = 128
};

static _Thread_local int measuring;
static _Thread_local unsigned forbidden;
void *__real_malloc(size_t);
void *__real_calloc(size_t, size_t);
void *__real_realloc(void *, size_t);
void __real_free(void *);
int __real_pthread_mutex_lock(pthread_mutex_t *);

void *__wrap_malloc(size_t size) {
    forbidden += measuring;
    return __real_malloc(size);
}
void *__wrap_calloc(size_t count, size_t size) {
    forbidden += measuring;
    return __real_calloc(count, size);
}
void *__wrap_realloc(void *ptr, size_t size) {
    forbidden += measuring;
    return __real_realloc(ptr, size);
}
void __wrap_free(void *ptr) {
    forbidden += measuring;
    __real_free(ptr);
}
int __wrap_pthread_mutex_lock(pthread_mutex_t *mutex) {
    forbidden += measuring;
    return __real_pthread_mutex_lock(mutex);
}

static float compute_rms(const float *buf, uint32_t count) {
    double sum = 0.0;
    for (uint32_t i = 0u; i < count; i++) {
        sum += (double)buf[i] * (double)buf[i];
    }
    return (float)sqrt(sum / (double)(count > 0u ? count : 1u));
}

static int assert_finite_buffer(const float *buf, uint32_t count) {
    for (uint32_t i = 0u; i < count; i++) {
        if (!isfinite(buf[i])) {
            return 0;
        }
    }
    return 1;
}

int main(void) {
    TunnerSf2Synth *synth = tunner_sf2_create_from_file(
        TUNNER_TEST_SF2_PATH, 48000u, kPoolMaxVoices);
    if (!synth) {
        fprintf(stderr, "FAIL: could not load SF2 fixture\n");
        return EXIT_FAILURE;
    }

    if (tunner_sf2_get_max_voices(synth) != kPoolMaxVoices) {
        fprintf(stderr, "FAIL: unexpected max_voices\n");
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }

    /* 1. Trigger 6 notes, release 3, then trigger 6 more: released voices must be stolen first. */
    float left[kBlockFrames] = {0};
    float right[kBlockFrames] = {0};
    for (int k = 48; k < 54; k++) {
        if (tunner_sf2_note_on(synth, 0, 0, k, 0.8f) != TUNNER_SF2_OK) {
            fprintf(stderr, "FAIL: initial note_on failed\n");
            tunner_sf2_destroy(synth);
            return EXIT_FAILURE;
        }
    }
    (void)tunner_sf2_render_planar(synth, left, right, kBlockFrames, 0);

    for (int k = 48; k < 51; k++) {
        (void)tunner_sf2_note_off(synth, 0, 0, k);
    }
    (void)tunner_sf2_render_planar(synth, left, right, kBlockFrames, 0);

    measuring = 1;
    for (int k = 60; k < 66; k++) {
        if (tunner_sf2_note_on(synth, 0, 0, k, 0.85f) != TUNNER_SF2_OK) {
            measuring = 0;
            fprintf(stderr, "FAIL: chord saturation note_on failed\n");
            tunner_sf2_destroy(synth);
            return EXIT_FAILURE;
        }
    }
    (void)tunner_sf2_render_planar(synth, left, right, kBlockFrames, 0);
    measuring = 0;

    TunnerSf2VoicePoolStats stats = {0};
    if (tunner_sf2_get_voice_pool_stats(synth, &stats) != TUNNER_SF2_OK) {
        fprintf(stderr, "FAIL: get_voice_pool_stats failed\n");
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }

    if (forbidden != 0u) {
        fprintf(stderr, "FAIL: forbidden RT calls=%u\n", forbidden);
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }
    if (stats.active_voices > kPoolMaxVoices ||
        stats.peak_active_voices > kPoolMaxVoices ||
        stats.stolen_voices == 0u ||
        stats.stolen_released_voices == 0u ||
        stats.total_notes_triggered != 12u) {
        fprintf(stderr,
                "FAIL: stats mismatch active=%d peak=%d stolen=%llu rel=%llu act=%llu trig=%llu\n",
                stats.active_voices, stats.peak_active_voices,
                (unsigned long long)stats.stolen_voices,
                (unsigned long long)stats.stolen_released_voices,
                (unsigned long long)stats.stolen_active_voices,
                (unsigned long long)stats.total_notes_triggered);
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }
    if (!assert_finite_buffer(left, kBlockFrames) ||
        !assert_finite_buffer(right, kBlockFrames) ||
        compute_rms(left, kBlockFrames) <= 1e-6f) {
        fprintf(stderr, "FAIL: rendered audio invalid or silent after voice stealing\n");
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }

    /* 2. Reset stats and test RT attached callback under dense chord pressure. */
    tunner_sf2_reset_voice_pool_stats(synth);
    if (tunner_sf2_get_stolen_voice_count(synth) != 0u) {
        fprintf(stderr, "FAIL: reset_voice_pool_stats did not clear stolen_voices\n");
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }

    TunnerAudioEngine *engine = tunner_engine_create(48000u, kBlockFrames);
    if (!engine) {
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }
    if (tunner_sf2_attach_to_engine_track(synth, engine, 0u) != 0) {
        tunner_engine_destroy(engine);
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }

    ma_device callback_device = {0};
    callback_device.pUserData = engine;
    float capture[kBlockFrames * 2u] = {0};
    float output[kBlockFrames * 2u] = {0};

    for (int k = 48; k < 72; k++) {
        if (tunner_sf2_enqueue_note_on(synth, 0, 0, k, 0.9f) != TUNNER_SF2_OK) {
            fprintf(stderr, "FAIL: enqueue_note_on failed at key=%d\n", k);
            tunner_engine_destroy(engine);
            tunner_sf2_destroy(synth);
            return EXIT_FAILURE;
        }
    }

    measuring = 1;
    _tunner_ma_duplex_callback(&callback_device, output, capture, kBlockFrames);
    measuring = 0;

    (void)tunner_sf2_get_voice_pool_stats(synth, &stats);
    if (forbidden != 0u ||
        stats.stolen_voices == 0u ||
        stats.stolen_active_voices == 0u ||
        stats.dropped_note_events != 0u ||
        !assert_finite_buffer(output, kBlockFrames * 2u)) {
        fprintf(stderr,
                "FAIL: RT callback stealing check failed forbidden=%u stolen=%llu active_stolen=%llu dropped=%llu\n",
                forbidden,
                (unsigned long long)stats.stolen_voices,
                (unsigned long long)stats.stolen_active_voices,
                (unsigned long long)stats.dropped_note_events);
        tunner_engine_destroy(engine);
        tunner_sf2_destroy(synth);
        return EXIT_FAILURE;
    }

    fprintf(stderr,
            "PASS: sf2_voice_pool_test (max=%d peak=%d stolen=%llu rel=%llu act=%llu forbidden=%u)\n",
            stats.max_voices,
            stats.peak_active_voices,
            (unsigned long long)stats.stolen_voices,
            (unsigned long long)stats.stolen_released_voices,
            (unsigned long long)stats.stolen_active_voices,
            forbidden);

    (void)tunner_sf2_detach_from_engine_track(engine, 0u);
    tunner_sf2_destroy(synth);
    tunner_engine_destroy(engine);
    return EXIT_SUCCESS;
}
