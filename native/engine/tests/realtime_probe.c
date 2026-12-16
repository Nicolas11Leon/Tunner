#include "tunner_audio_engine_internal.h"
#include "tunner_sf2_synth.h"

#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#if !TUNNER_HAS_MINIAUDIO
#error "The real-time probe must compile the production miniaudio callback."
#endif

#ifndef TUNNER_TEST_SF2_PATH
#error "TUNNER_TEST_SF2_PATH must point to the repository SoundFont fixture."
#endif

enum { kProbeFrames = 128 };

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

static void pull_preallocated(void *user_data, float *left, float *right,
                              uint32_t frames, uint32_t sample_rate) {
    (void)sample_rate;
    uint32_t *pulled_frames = (uint32_t *)user_data;
    *pulled_frames += frames;
    for (uint32_t i = 0u; i < frames; i++) {
        left[i] = 0.125f;
        right[i] = -0.125f;
    }
}

int main(void) {
    float capture[kProbeFrames * 2u] = {0};
    float output[kProbeFrames * 2u] = {0};
    float planar_left[kProbeFrames] = {0};
    float planar_right[kProbeFrames] = {0};
    float clip_left[kProbeFrames * 2u];
    float clip_right[kProbeFrames * 2u];
    for (uint32_t i = 0u; i < 2u * kProbeFrames; i++) {
        clip_left[i] = 0.25f;
        clip_right[i] = -0.25f;
    }
    TunnerAudioEngine *engine = tunner_engine_create(48000u, kProbeFrames);
    if (!engine) return EXIT_FAILURE;

    const TunnerEngineMeters *meters = tunner_engine_get_meters_ptr(engine);
    if (!meters || (uintptr_t)meters % _Alignof(TunnerEngineMeters) != 0u) {
        return EXIT_FAILURE;
    }

    ma_device callback_device = {0};
    callback_device.pUserData = engine;
    const TunnerEngineCommand tone = {
        .type = TUNNER_CMD_SET_TRACK_SOURCE_SINE,
        .value_f1 = 440.0f,
        .value_f2 = 0.2f,
        .value_u1 = 1u,
    };
    if (tunner_engine_enqueue_command(engine, &tone) != 0) return EXIT_FAILURE;

    /* Exercise the actual miniaudio callback and both render layouts. */
    measuring = 1;
    _tunner_ma_duplex_callback(&callback_device, output, capture, kProbeFrames);
    int planar_result = tunner_engine_render_block_planar(
        engine, capture, capture + kProbeFrames, planar_left, planar_right,
        kProbeFrames);
    measuring = 0;
    if (planar_result != 0) return EXIT_FAILURE;

    /* Exercise capture-input routing through the same production callback. */
    if (tunner_engine_set_track_source_type(
            engine, 0u, TUNNER_SOURCE_CAPTURE_INPUT) != 0) {
        return EXIT_FAILURE;
    }
    measuring = 1;
    _tunner_ma_duplex_callback(&callback_device, output, capture, kProbeFrames);
    measuring = 0;

    /* Exercise a preallocated native pull source through the callback. */
    uint32_t pulled_frames = 0u;
    if (tunner_engine_set_track_pull_callback(
            engine, 0u, pull_preallocated, &pulled_frames) != 0) {
        return EXIT_FAILURE;
    }
    measuring = 1;
    _tunner_ma_duplex_callback(&callback_device, output, capture, kProbeFrames);
    measuring = 0;
    if (pulled_frames != kProbeFrames) return EXIT_FAILURE;

    /* Preload SF2 voices and queue the note before the measured callback. */
    TunnerSf2Synth *synth = tunner_sf2_create_from_file(
        TUNNER_TEST_SF2_PATH, 48000u, 8);
    if (!synth || tunner_sf2_get_preset_index(synth, 0, 0) < 0 ||
        tunner_sf2_enqueue_note_on(synth, 0, 0, 69, 0.8f) != 0 ||
        tunner_sf2_attach_to_engine_track(synth, engine, 0u) != 0) {
        tunner_sf2_destroy(synth);
        tunner_engine_destroy(engine);
        return EXIT_FAILURE;
    }
    measuring = 1;
    _tunner_ma_duplex_callback(&callback_device, output, capture, kProbeFrames);
    measuring = 0;

    const int32_t active_voices = tunner_sf2_active_voice_count(synth);

    /* Preload a PCM clip outside the callback and measure its render path. */
    (void)tunner_sf2_detach_from_engine_track(engine, 0u);
    tunner_sf2_destroy(synth);
    const int32_t clip_slot = tunner_engine_play_pcm_clip(
        engine, 0u, TUNNER_CLIP_CAT_CHANNEL, clip_left, clip_right,
        2u * kProbeFrames, 48000u, 0u, 1.0f, 1.0f);
    if (clip_slot < 0) {
        tunner_engine_destroy(engine);
        return EXIT_FAILURE;
    }
    measuring = 1;
    _tunner_ma_duplex_callback(&callback_device, output, capture, kProbeFrames);
    measuring = 0;

    const int ok = meters->processed_frames == 6u * kProbeFrames &&
                   active_voices > 0 && forbidden == 0u;
    fprintf(stderr,
            "frames=%llu sf2_active_voices=%d clip_slot=%d forbidden_calls=%u\n",
            (unsigned long long)meters->processed_frames,
            active_voices,
            clip_slot,
            forbidden);

    tunner_engine_destroy(engine);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
