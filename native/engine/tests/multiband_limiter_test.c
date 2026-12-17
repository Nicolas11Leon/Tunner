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
    uint32_t u1,
    float f1,
    float f2
) {
    return tunner_engine_enqueue_scalar(engine, type, target, aux, u1, f1, f2);
}

static void render_block(TunnerAudioEngine* engine, float* out, uint32_t frames) {
    rendering = 1;
    tunner_engine_render_block(engine, NULL, out, frames);
    rendering = 0;
}

static int verify_crossover_flatness(uint32_t sample_rate) {
    static const double test_freqs[] = {80.0, 250.0, 1000.0, 2500.0, 8000.0};
    TunnerAudioEngine* engine = tunner_engine_create(sample_rate, 256u);
    if (engine == NULL) return 1;

    if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER, 0u, 0u, 1u, -0.3f, 50.0f) != 0) {
        tunner_engine_destroy(engine);
        return 2;
    }

    float out[512];
    for (size_t f_idx = 0; f_idx < sizeof(test_freqs) / sizeof(test_freqs[0]); f_idx++) {
        float freq = (float)test_freqs[f_idx];
        if (enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, freq, 0.1f) != 0) {
            tunner_engine_destroy(engine);
            return 4;
        }
        if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND, 0u, 0u, 0u, 0.0f, 0.0f) != 0) {
            tunner_engine_destroy(engine);
            return 4;
        }
        for (uint32_t b = 0u; b < 30u; b++) render_block(engine, out, 256u);
        double sum_sq_bb = 0.0;
        uint32_t count = 0u;
        for (uint32_t b = 0u; b < 64u; b++) {
            render_block(engine, out, 256u);
            for (uint32_t i = 0u; i < 256u; i++) {
                sum_sq_bb += (double)out[i * 2u] * (double)out[i * 2u];
                count++;
            }
        }
        double rms_bb = sqrt(sum_sq_bb / (double)count);

        if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND, 0u, 0u, 1u, 0.0f, 0.0f) != 0) {
            tunner_engine_destroy(engine);
            return 4;
        }
        for (uint32_t b = 0u; b < 30u; b++) render_block(engine, out, 256u);
        double sum_sq_mb = 0.0;
        for (uint32_t b = 0u; b < 64u; b++) {
            render_block(engine, out, 256u);
            for (uint32_t i = 0u; i < 256u; i++) {
                sum_sq_mb += (double)out[i * 2u] * (double)out[i * 2u];
            }
        }
        double rms_mb = sqrt(sum_sq_mb / (double)count);
        double err_db = fabs(20.0 * log10(rms_mb / rms_bb));
        if (err_db > 0.03) {
            fprintf(
                stderr,
                "Crossover flatness failed at sr=%u freq=%.1f err_db=%.5f\n",
                sample_rate,
                freq,
                err_db
            );
            tunner_engine_destroy(engine);
            return 5;
        }
    }

    tunner_engine_destroy(engine);
    return 0;
}

static double measure_tone_magnitude(
    TunnerAudioEngine* engine,
    double target_freq,
    double sample_rate,
    uint32_t blocks
) {
    float out[512];
    double re = 0.0;
    double im = 0.0;
    uint32_t total = 0u;
    const double omega = 2.0 * 3.14159265358979323846 * target_freq / sample_rate;
    for (uint32_t b = 0u; b < blocks; b++) {
        render_block(engine, out, 256u);
        for (uint32_t i = 0u; i < 256u; i++) {
            double s = (double)out[i * 2u];
            re += s * cos(omega * (double)total);
            im -= s * sin(omega * (double)total);
            total++;
        }
    }
    return 2.0 * sqrt(re * re + im * im) / (double)total;
}

int main(void) {
    /* 1. Default opt-in disabled and shared 5ms lookahead invariance */
    TunnerAudioEngine* engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) return 10;
    if (tunner_engine_is_limiter_multiband_enabled(engine) != 0u) return 11;
    uint32_t base_la = tunner_engine_get_lookahead_samples(engine);
    if (base_la != 240u) return 12;

    float out[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2];
    if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND, 0u, 0u, 1u, 0.0f, 0.0f) != 0) {
        return 13;
    }
    render_block(engine, out, 256u);
    if (tunner_engine_is_limiter_multiband_enabled(engine) != 1u) return 14;
    if (tunner_engine_get_lookahead_samples(engine) != base_la) return 15;
    tunner_engine_destroy(engine);

    /* 2. Flat crossover across 44.1 / 48 / 96 kHz */
    if (verify_crossover_flatness(44100u) != 0) return 20;
    if (verify_crossover_flatness(48000u) != 0) return 21;
    if (verify_crossover_flatness(96000u) != 0) return 22;

    /* 3. Per-band independence: loud 80 Hz must not pump quiet 6000 Hz in multiband */
    engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) return 30;
    if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER, 0u, 0u, 1u, -3.0f, 50.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, 80.0f, 1.5f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 1u, 0u, 1u, 6000.0f, 0.1f) != 0) {
        return 31;
    }
    for (uint32_t b = 0u; b < 20u; b++) render_block(engine, out, 256u);
    double hf_broadband = measure_tone_magnitude(engine, 6000.0, 48000.0, 16u);

    if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND, 0u, 0u, 1u, 0.0f, 0.0f) != 0) {
        return 32;
    }
    for (uint32_t b = 0u; b < 20u; b++) render_block(engine, out, 256u);
    double hf_multiband = measure_tone_magnitude(engine, 6000.0, 48000.0, 16u);
    if (hf_multiband <= hf_broadband * 1.35 || hf_multiband < 0.060) {
        fprintf(stderr, "Band independence failed: bb=%.4f mb=%.4f\n", hf_broadband, hf_multiband);
        return 33;
    }
    tunner_engine_destroy(engine);

    /* 4. Common sample-peak guard after band recombination + guard counter */
    engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) return 40;
    const float ceiling_db = -6.0f;
    const float ceiling_lin = powf(10.0f, ceiling_db / 20.0f);
    if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER, 0u, 0u, 1u, ceiling_db, 50.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND, 0u, 0u, 1u, 0.0f, 0.0f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, 90.0f, 0.45f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 1u, 0u, 1u, 900.0f, 0.45f) != 0 ||
        enqueue(engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 2u, 0u, 1u, 5500.0f, 0.45f) != 0) {
        return 41;
    }
    float max_out = 0.0f;
    for (uint32_t b = 0u; b < 40u; b++) {
        render_block(engine, out, 256u);
        for (uint32_t i = 0u; i < 512u; i++) {
            float a = fabsf(out[i]);
            if (a > max_out) max_out = a;
        }
    }
    if (max_out > ceiling_lin + 1e-5f) {
        fprintf(stderr, "Ceiling violated: max_out=%.6f ceiling=%.6f\n", max_out, ceiling_lin);
        return 42;
    }
    if (tunner_engine_get_limiter_guard_corrections(engine) == 0u) {
        fprintf(stderr, "Expected common guard corrections > 0\n");
        return 43;
    }

    /* 5. Stereo-link & multi-block-size RT safety */
    static const uint32_t block_sizes[] = {64u, 128u, 256u, 512u, 4096u};
    for (size_t i = 0; i < sizeof(block_sizes) / sizeof(block_sizes[0]); i++) {
        render_block(engine, out, block_sizes[i]);
    }
    if (enqueue(engine, TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND, 0u, 0u, 0u, 0.0f, 0.0f) != 0) {
        return 44;
    }
    render_block(engine, out, 256u);
    if (tunner_engine_is_limiter_multiband_enabled(engine) != 0u) return 45;
    tunner_engine_destroy(engine);

    if (realtime_violation != 0) {
        fprintf(stderr, "RT violation detected in multiband limiter test\n");
        return 50;
    }

    printf("multiband_limiter_test passed (max_out=%.5f <= ceiling=%.5f)\n", max_out, ceiling_lin);
    return 0;
}
