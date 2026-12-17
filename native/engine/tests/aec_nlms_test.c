#include "tunner_audio_engine.h"
#include "tunner_dsp.h"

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

static int test_dsp_aec_convergence(void) {
    const int taps = 256;
    const int block_len = 256;
    const int total_blocks = 30;
    TunnerAecFilter* aec = tunner_aec_create(taps, 0.5f, 1.5f);
    if (aec == NULL) return 1;

    float ref[256];
    float mic[256];
    float out[256];
    float delay_line[64];
    memset(delay_line, 0, sizeof(delay_line));
    int delay_idx = 0;

    double initial_err_energy = 0.0;
    double final_err_energy = 0.0;
    double ref_energy = 0.0;

    uint32_t rng = 0x12345678u;
    for (int b = 0; b < total_blocks; b++) {
        for (int i = 0; i < block_len; i++) {
            rng = rng * 1664525u + 1013904223u;
            float white = ((float)((rng >> 8) & 0xFFFFu) / 32768.0f) - 1.0f;
            float x = 0.4f * white;
            ref[i] = x;

            delay_line[delay_idx] = x;
            float d10 = delay_line[(delay_idx + 64 - 10) & 63];
            float d25 = delay_line[(delay_idx + 64 - 25) & 63];
            delay_idx = (delay_idx + 1) & 63;

            mic[i] = 0.55f * d10 - 0.25f * d25;
        }

        rendering = 1;
        int ok = tunner_aec_process_f32(aec, mic, ref, out, block_len);
        rendering = 0;
        if (!ok || realtime_violation) {
            tunner_aec_destroy(aec);
            return 2;
        }

        for (int i = 0; i < block_len; i++) {
            if (b == 0) {
                initial_err_energy += (double)out[i] * (double)out[i];
            }
            if (b >= total_blocks - 4) {
                final_err_energy += (double)out[i] * (double)out[i];
                ref_energy += (double)mic[i] * (double)mic[i];
            }
        }
    }

    tunner_aec_destroy(aec);

    if (final_err_energy <= 0.0 || ref_energy <= 0.0) return 3;
    double erle_db = 10.0 * log10(ref_energy / final_err_energy);
    printf("tunner_aec_process_f32 ERLE = %.2f dB (init=%.4f, final=%.6f)\n",
           erle_db, initial_err_energy, final_err_energy);
    if (erle_db < 20.0) return 4;
    return 0;
}

static int test_engine_aec_rt_safe_and_convergence(void) {
    TunnerAudioEngine* engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) return 10;

    tunner_engine_set_aec_enabled(engine, 1);
    if (tunner_engine_get_aec_enabled(engine) != 1) {
        tunner_engine_destroy(engine);
        return 11;
    }

    tunner_engine_enqueue_scalar(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, 1000.0f, 0.4f);
    tunner_engine_enqueue_scalar(engine, TUNNER_CMD_SET_TRACK_GAIN_DB, 0u, 0u, 0u, 0.0f, 0.0f);
    tunner_engine_enqueue_scalar(engine, TUNNER_CMD_SET_MASTER_GAIN_DB, 0u, 0u, 0u, 0.0f, 0.0f);

    float cap_in[512];
    float out_stereo[512];
    float cap_l[256];
    float cap_r[256];
    float prev_master_mono[256];
    memset(prev_master_mono, 0, sizeof(prev_master_mono));
    memset(cap_in, 0, sizeof(cap_in));

    double initial_cap_energy = 0.0;
    double final_cap_energy = 0.0;
    double raw_echo_energy = 0.0;

    for (int b = 0; b < 32; b++) {
        for (uint32_t i = 0u; i < 256u; i++) {
            float echo = (i >= 8u) ? (0.45f * prev_master_mono[i - 8u]) : 0.0f;
            cap_in[i * 2u] = echo;
            cap_in[i * 2u + 1u] = echo;
            if (b >= 28) {
                raw_echo_energy += (double)echo * (double)echo;
            }
        }

        rendering = 1;
        tunner_engine_render_block(engine, cap_in, out_stereo, 256u);
        rendering = 0;

        if (realtime_violation) {
            tunner_engine_destroy(engine);
            return 12;
        }

        for (uint32_t i = 0u; i < 256u; i++) {
            prev_master_mono[i] = 0.5f * (out_stereo[i * 2u] + out_stereo[i * 2u + 1u]);
        }

        int32_t got = tunner_engine_read_capture_pcm(engine, cap_l, cap_r, 256u);
        if (got != 256) {
            tunner_engine_destroy(engine);
            return 13;
        }

        for (uint32_t i = 0u; i < 256u; i++) {
            if (b == 2) {
                initial_cap_energy += (double)cap_l[i] * (double)cap_l[i];
            }
            if (b >= 28) {
                final_cap_energy += (double)cap_l[i] * (double)cap_l[i];
            }
        }
    }

    float erle = tunner_engine_get_aec_erle_db(engine);
    tunner_engine_destroy(engine);

    if (raw_echo_energy <= 0.0 || final_cap_energy <= 0.0) return 14;
    double measured_erle = 10.0 * log10(raw_echo_energy / final_cap_energy);
    printf("tunner_engine AEC ERLE = %.2f dB (reported=%.2f dB, init=%.4f, final=%.6f)\n",
           measured_erle, erle, initial_cap_energy, final_cap_energy);
    if (measured_erle < 12.0) return 15;
    return 0;
}

int main(void) {
    int rc = test_dsp_aec_convergence();
    if (rc != 0) {
        fprintf(stderr, "test_dsp_aec_convergence failed: %d\n", rc);
        return rc;
    }
    rc = test_engine_aec_rt_safe_and_convergence();
    if (rc != 0) {
        fprintf(stderr, "test_engine_aec_rt_safe_and_convergence failed: %d\n", rc);
        return rc;
    }
    printf("aec_nlms_test: PASS (0 RT allocations, 0 locks)\n");
    return 0;
}
