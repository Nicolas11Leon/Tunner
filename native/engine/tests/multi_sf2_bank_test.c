#include "tunner_audio_engine_internal.h"
#include "tunner_sf2_bank.h"

#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern void* __real_malloc(size_t size);
extern void* __real_calloc(size_t nmemb, size_t size);
extern void* __real_realloc(void* ptr, size_t size);
extern void __real_free(void* ptr);
extern int __real_pthread_mutex_lock(pthread_mutex_t* mutex);

static volatile int g_measuring = 0;
static volatile unsigned g_forbidden_calls = 0;

void* __wrap_malloc(size_t size) {
    if (g_measuring) g_forbidden_calls++;
    return __real_malloc(size);
}

void* __wrap_calloc(size_t nmemb, size_t size) {
    if (g_measuring) g_forbidden_calls++;
    return __real_calloc(nmemb, size);
}

void* __wrap_realloc(void* ptr, size_t size) {
    if (g_measuring) g_forbidden_calls++;
    return __real_realloc(ptr, size);
}

void __wrap_free(void* ptr) {
    if (g_measuring && ptr != NULL) g_forbidden_calls++;
    __real_free(ptr);
}

int __wrap_pthread_mutex_lock(pthread_mutex_t* mutex) {
    if (g_measuring) g_forbidden_calls++;
    return __real_pthread_mutex_lock(mutex);
}

#ifndef TUNNER_TEST_SF2_PATH
#define TUNNER_TEST_SF2_PATH "assets/soundfonts/TimGM6mb.sf2"
#endif

static int assert_non_silent(const float* left, const float* right, uint32_t frames) {
    float peak = 0.0f;
    for (uint32_t i = 0; i < frames; i++) {
        if (!isfinite(left[i]) || !isfinite(right[i])) {
            return 0;
        }
        const float al = fabsf(left[i]);
        const float ar = fabsf(right[i]);
        if (al > peak) peak = al;
        if (ar > peak) peak = ar;
    }
    return peak > 1e-5f;
}

int main(void) {
    TunnerSf2Bank* bank = tunner_sf2_bank_create(48000u, 16);
    if (bank == NULL) {
        fprintf(stderr, "FAIL: tunner_sf2_bank_create\n");
        return EXIT_FAILURE;
    }

    if (tunner_sf2_bank_load_slot_from_file(bank, 0, TUNNER_TEST_SF2_PATH) != 0 ||
        tunner_sf2_bank_load_slot_from_file(bank, 1, TUNNER_TEST_SF2_PATH) != 0) {
        fprintf(stderr, "FAIL: load_slot_from_file\n");
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }

    if (tunner_sf2_bank_is_slot_loaded(bank, 0) != 1 ||
        tunner_sf2_bank_is_slot_loaded(bank, 1) != 1 ||
        tunner_sf2_bank_is_slot_loaded(bank, 2) != 0) {
        fprintf(stderr, "FAIL: is_slot_loaded mismatch\n");
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }

    /* Unassigned channel 3 must fall back to slot 0. */
    if (tunner_sf2_bank_get_channel_slot(bank, 3) != TUNNER_SF2_BANK_UNASSIGNED_SLOT ||
        tunner_sf2_bank_get_effective_channel_slot(bank, 3) != 0) {
        fprintf(stderr, "FAIL: fallback to slot 0\n");
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }

    /* Assign channel 1 -> slot 1. */
    if (tunner_sf2_bank_set_channel_slot(bank, 1, 1) != 0 ||
        tunner_sf2_bank_get_channel_slot(bank, 1) != 1 ||
        tunner_sf2_bank_get_effective_channel_slot(bank, 1) != 1) {
        fprintf(stderr, "FAIL: set_channel_slot(1, 1)\n");
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }

    /* Trigger notes on channel 3 (fallback slot 0) and channel 1 (slot 1). */
    if (tunner_sf2_bank_note_on(bank, 3, 0, 0, 60, 0.8f) != 0 ||
        tunner_sf2_bank_note_on(bank, 1, 0, 40, 64, 0.8f) != 0) {
        fprintf(stderr, "FAIL: bank_note_on\n");
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }

    if (tunner_sf2_bank_active_voice_count(bank) < 2) {
        fprintf(stderr, "FAIL: expected >= 2 active voices across slots\n");
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }

    float left[256];
    float right[256];
    if (tunner_sf2_bank_render_planar(bank, left, right, 256u, 0) != 0 ||
        !assert_non_silent(left, right, 256u)) {
        fprintf(stderr, "FAIL: render_planar non-silent\n");
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }

    /* Real-time engine callback verification with malloc/free/mutex wrappers. */
    TunnerAudioEngine* engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) {
        tunner_sf2_bank_destroy(bank);
        return EXIT_FAILURE;
    }
    if (tunner_sf2_bank_attach_to_engine_track(bank, engine, 0u) != 0) {
        tunner_sf2_bank_destroy(bank);
        tunner_engine_destroy(engine);
        return EXIT_FAILURE;
    }

    /* Hot-swap slot 1 while attached, then pump audio callback under RT probe. */
    if (tunner_sf2_bank_load_slot_from_file(bank, 1, TUNNER_TEST_SF2_PATH) != 0 ||
        tunner_sf2_bank_note_on(bank, 1, 0, 48, 67, 0.75f) != 0) {
        tunner_sf2_bank_destroy(bank);
        tunner_engine_destroy(engine);
        return EXIT_FAILURE;
    }

    float out_interleaved[512];
    float cap_interleaved[512];
    memset(out_interleaved, 0, sizeof(out_interleaved));
    memset(cap_interleaved, 0, sizeof(cap_interleaved));
    ma_device dummy_device;
    memset(&dummy_device, 0, sizeof(dummy_device));
    dummy_device.pUserData = engine;

    g_forbidden_calls = 0;
    g_measuring = 1;
    _tunner_ma_duplex_callback(&dummy_device, out_interleaved, cap_interleaved, 256u);
    g_measuring = 0;

    if (g_forbidden_calls != 0) {
        fprintf(stderr, "FAIL: forbidden RT calls=%u\n", g_forbidden_calls);
        tunner_sf2_bank_destroy(bank);
        tunner_engine_destroy(engine);
        return EXIT_FAILURE;
    }

    tunner_sf2_bank_reclaim_retired(bank);
    (void)tunner_sf2_bank_detach_from_engine_track(engine, 0u);
    tunner_sf2_bank_destroy(bank);
    tunner_engine_destroy(engine);
    fprintf(stderr, "multi_sf2_bank_test passed (forbidden_calls=0)\n");
    return EXIT_SUCCESS;
}
