#define _POSIX_C_SOURCE 200809L

#include "tunner_audio_engine_internal.h"
#include "tunner_audio_engine_resampler.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#define TEST_PI 3.14159265358979323846
#define TEST_SOURCE_RATE 96000u
#define TEST_OUTPUT_RATE 44100u
#define TEST_INPUT_FRAMES 96000u
#define TEST_OUTPUT_FRAMES 4096u

extern void _tunner_pull_pcm_clips(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    float* out_left,
    float* out_right,
    uint32_t frames
);

static int _assert_true(int condition, const char* message) {
    if (condition) return 1;
    fprintf(stderr, "FAIL: %s\n", message);
    return 0;
}

static double _measure_amplitude(
    const TunnerClipResampler* resampler,
    const float* input,
    double tone_hz,
    double step,
    double output_rate
) {
    double sine_sum = 0.0;
    double cosine_sum = 0.0;
    uint32_t count = 0u;
    for (uint32_t frame = 256u; frame < TEST_OUTPUT_FRAMES; frame++) {
        const float sample = tunner_clip_resampler_sample(
            resampler, input, TEST_INPUT_FRAMES, (double)frame * step, 0u, step
        );
        const double phase = TEST_PI * 2.0 * tone_hz * (double)frame / output_rate;
        sine_sum += (double)sample * sin(phase);
        cosine_sum += (double)sample * cos(phase);
        count++;
    }
    return 2.0 * hypot(sine_sum, cosine_sum) / (double)count;
}

static int _test_bandlimited_conversion(TunnerClipResampler* resampler) {
    float* input = (float*)malloc((size_t)TEST_INPUT_FRAMES * sizeof(float));
    if (input == NULL) return _assert_true(0, "allocate deterministic test signal");
    const double step = (double)TEST_SOURCE_RATE / (double)TEST_OUTPUT_RATE;
    for (uint32_t frame = 0u; frame < TEST_INPUT_FRAMES; frame++) {
        input[frame] = (float)sin(TEST_PI * 2.0 * 10000.0 * (double)frame / (double)TEST_SOURCE_RATE);
    }
    const double passband_db = 20.0 * log10(_measure_amplitude(resampler, input, 10000.0, step, TEST_OUTPUT_RATE));
    int ok = _assert_true(fabs(passband_db) <= 0.2, "10 kHz passband within 0.2 dB at 96->44.1 kHz");

    const double source_rates[] = {44100.0, 48000.0};
    const double output_rates[] = {48000.0, 96000.0};
    for (uint32_t conversion = 0u; conversion < 2u; conversion++) {
        for (uint32_t frame = 0u; frame < TEST_INPUT_FRAMES; frame++) {
            input[frame] = (float)sin(
                TEST_PI * 2.0 * 10000.0 * (double)frame / source_rates[conversion]
            );
        }
        const double upsample_step = source_rates[conversion] / output_rates[conversion];
        const double upsample_db = 20.0 * log10(_measure_amplitude(
            resampler, input, 10000.0, upsample_step, output_rates[conversion]
        ));
        ok &= _assert_true(fabs(upsample_db) <= 0.2, "10 kHz upsample response within 0.2 dB at 44.1/48/96 kHz");
    }

    for (uint32_t frame = 0u; frame < TEST_INPUT_FRAMES; frame++) {
        input[frame] = (float)sin(TEST_PI * 2.0 * 30000.0 * (double)frame / (double)TEST_SOURCE_RATE);
    }
    const double alias_db = 20.0 * log10(_measure_amplitude(resampler, input, 14100.0, step, TEST_OUTPUT_RATE));
    ok &= _assert_true(alias_db <= -60.0, "30 kHz input alias below -60 dB at 96->44.1 kHz");
    const double accelerated_step = step * 4.0;
    const double accelerated_alias_hz = fabs(30000.0 * accelerated_step -
        round(30000.0 * accelerated_step / (double)TEST_OUTPUT_RATE) * (double)TEST_OUTPUT_RATE);
    const double accelerated_alias_db = 20.0 * log10(
        _measure_amplitude(resampler, input, accelerated_alias_hz, accelerated_step, TEST_OUTPUT_RATE)
    );
    ok &= _assert_true(accelerated_alias_db <= -60.0, "30 kHz alias below -60 dB at 96->44.1 kHz and 4x rate");
    printf("resampler passband=%.3f dB alias=%.2f dB accelerated alias=%.2f dB\n",
           passband_db, alias_db, accelerated_alias_db);
    free(input);
    return ok;
}

static int _test_dc_and_edges(TunnerClipResampler* resampler) {
    float dc[257];
    for (uint32_t frame = 0u; frame < 257u; frame++) dc[frame] = 0.375f;
    int ok = 1;
    /* 8.7075 = (96 kHz / 44.1 kHz) * 4x rate; 16 is the configured ratio bound. */
    const double steps[] = {0.25, 0.5, 1.0, 2.0, 4.0, 8.7074829932, 16.0};
    for (uint32_t rate = 0u; rate < 7u; rate++) {
        const float sample = tunner_clip_resampler_sample(resampler, dc, 257u, 64.25, 0u, steps[rate]);
        ok &= _assert_true(fabsf(sample - 0.375f) < 0.0002f, "normalized DC across supported playback steps");
    }
    const float singleton = 0.25f;
    const float loop_value = tunner_clip_resampler_sample(resampler, &singleton, 1u, 0.75, 1u, 4.0);
    const float edge_value = tunner_clip_resampler_sample(resampler, &singleton, 1u, 0.75, 0u, 4.0);
    ok &= _assert_true(isfinite(loop_value) && fabsf(loop_value - singleton) < 0.001f, "single-frame loop remains finite");
    ok &= _assert_true(isfinite(edge_value) && fabsf(edge_value - singleton) < 0.001f, "single-frame edge remains finite");
    const float ramp[] = {0.0f, 1.0f, 2.0f, 3.0f};
    ok &= _assert_true(tunner_clip_resampler_sample(NULL, ramp, 4u, -2.0, 0u, 1.0) == 0.0f,
                       "linear fallback clamps negative edge");
    ok &= _assert_true(tunner_clip_resampler_sample(NULL, ramp, 4u, 12.0, 0u, 1.0) == 3.0f,
                       "linear fallback clamps past-end edge");
    ok &= _assert_true(fabsf(tunner_clip_resampler_sample(NULL, ramp, 4u, 4.25, 1u, 1.0) - 0.25f) < 1e-6f,
                       "linear fallback wraps loop position");
    return ok;
}

static int _test_simd_scalar_parity(TunnerClipResampler* resampler) {
    float left[512];
    float right[512];
    for (uint32_t frame = 0u; frame < 512u; frame++) {
        left[frame] = (float)sin(TEST_PI * 2.0 * 731.0 * (double)frame / 48000.0);
        right[frame] = (float)cos(TEST_PI * 2.0 * 1327.0 * (double)frame / 48000.0);
    }
    const double steps[] = {0.25, 0.5, 1.0, 2.0, 4.0, 8.7074829932, 16.0};
    float max_error = 0.0f;
    for (uint32_t rate = 0u; rate < 7u; rate++) {
        for (uint32_t frame = 0u; frame < 512u; frame += 7u) {
            float vector_l = 0.0f;
            float vector_r = 0.0f;
            float scalar_l = 0.0f;
            float scalar_r = 0.0f;
            const double position = fmod((double)frame * 1.371, 511.0);
            tunner_clip_resampler_sample_stereo(
                resampler, left, right, 512u, position, 1u, steps[rate], &vector_l, &vector_r
            );
            tunner_clip_resampler_sample_stereo_scalar(
                resampler, left, right, 512u, position, 1u, steps[rate], &scalar_l, &scalar_r
            );
            const float error_l = fabsf(vector_l - scalar_l);
            const float error_r = fabsf(vector_r - scalar_r);
            if (error_l > max_error) max_error = error_l;
            if (error_r > max_error) max_error = error_r;
        }
    }
    printf("SIMD/scalar max error=%.8f\n", (double)max_error);
    return _assert_true(max_error <= 0.00002f, "SIMD/scalar parity within 2e-5 peak");
}

static double _benchmark_block(TunnerClipResampler* resampler, uint32_t clip_count) {
    float input[4096];
    for (uint32_t frame = 0u; frame < 4096u; frame++) {
        input[frame] = (float)sin(TEST_PI * 2.0 * 997.0 * (double)frame / (double)TEST_SOURCE_RATE);
    }
    volatile float sink = 0.0f;
    const uint32_t iterations = 250u;
    float out_left = 0.0f;
    float out_right = 0.0f;
    struct timespec start;
    struct timespec end;
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (uint32_t iteration = 0u; iteration < iterations; iteration++) {
        for (uint32_t clip = 0u; clip < clip_count; clip++) {
            for (uint32_t frame = 0u; frame < 128u; frame++) {
                tunner_clip_resampler_sample_stereo(
                    resampler,
                    input,
                    input,
                    4096u,
                    100.25 + (double)frame * 2.1768707483,
                    1u,
                    2.1768707483,
                    &out_left,
                    &out_right
                );
                sink += out_left + out_right;
            }
        }
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    (void)sink;
    const double elapsed_ns =
        (double)(end.tv_sec - start.tv_sec) * 1e9 + (double)(end.tv_nsec - start.tv_nsec);
    return elapsed_ns / (double)iterations;
}

static double _benchmark_linear_block(uint32_t clip_count) {
    float input[4096];
    for (uint32_t frame = 0u; frame < 4096u; frame++) {
        input[frame] = (float)sin(TEST_PI * 2.0 * 997.0 * (double)frame / (double)TEST_SOURCE_RATE);
    }
    volatile float sink = 0.0f;
    const uint32_t iterations = 250u;
    struct timespec start;
    struct timespec end;
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (uint32_t iteration = 0u; iteration < iterations; iteration++) {
        for (uint32_t clip = 0u; clip < clip_count; clip++) {
            for (uint32_t frame = 0u; frame < 128u; frame++) {
                const double position = 100.25 + (double)frame * 2.1768707483;
                const uint32_t index = (uint32_t)position;
                const uint32_t next = (index + 1u < 4096u) ? index + 1u : 0u;
                const double fraction = position - (double)index;
                const float sample = (float)((1.0 - fraction) * input[index] + fraction * input[next]);
                sink += sample * 2.0f;
            }
        }
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    (void)sink;
    const double elapsed_ns =
        (double)(end.tv_sec - start.tv_sec) * 1e9 + (double)(end.tv_nsec - start.tv_nsec);
    return elapsed_ns / (double)iterations;
}

static int _test_engine_integration(void) {
    TunnerAudioEngine* engine = tunner_engine_create(TEST_OUTPUT_RATE, 128u);
    if (!_assert_true(engine != NULL, "create engine with resampler coefficient table")) return 0;
    float input[512];
    float left[128];
    float right[128];
    for (uint32_t frame = 0u; frame < 512u; frame++) {
        input[frame] = (float)sin(TEST_PI * 2.0 * 1000.0 * (double)frame / (double)TEST_SOURCE_RATE);
    }
    const int32_t slot = tunner_engine_play_pcm_clip(
        engine, 0u, TUNNER_CLIP_CAT_TIMELINE, input, NULL, 512u, TEST_SOURCE_RATE, 1u, 0.5f, 1.0f
    );
    int ok = _assert_true(slot >= 0, "queue mono clip for integration");
    _tunner_pull_pcm_clips(engine, 0u, left, right, 128u);
    float peak = 0.0f;
    for (uint32_t frame = 0u; frame < 128u; frame++) {
        if (fabsf(left[frame]) > peak) peak = fabsf(left[frame]);
    }
    ok &= _assert_true(isfinite(peak) && peak > 0.001f, "callback emits finite resampled audio");
    tunner_engine_destroy(engine);
    return ok;
}

int main(void) {
    TunnerClipResampler* resampler = tunner_clip_resampler_create();
    if (!_assert_true(resampler != NULL, "create polyphase coefficient table")) return 1;
    int ok = _test_bandlimited_conversion(resampler);
    ok &= _test_dc_and_edges(resampler);
    ok &= _test_simd_scalar_parity(resampler);
    ok &= _test_engine_integration();
    const double four_clip_ns = _benchmark_block(resampler, 4u);
    const double max_clip_ns = _benchmark_block(resampler, 32u);
    const double linear_four_clip_ns = _benchmark_linear_block(4u);
    const double linear_max_clip_ns = _benchmark_linear_block(32u);
    printf("4 clips/128 frames: sinc %.0f ns, linear %.0f ns; 32 clips: sinc %.0f ns, linear %.0f ns\n",
           four_clip_ns, linear_four_clip_ns, max_clip_ns, linear_max_clip_ns);
    ok &= _assert_true(four_clip_ns < 1.45e6, "four-clip kernel below half of a 44.1 kHz 128-frame callback budget");
    ok &= _assert_true(max_clip_ns < 2.9e6, "32-clip kernel below a 44.1 kHz 128-frame callback budget");
    tunner_clip_resampler_destroy(resampler);
    if (!ok) return 1;
    puts("PASS: polyphase resampler spectral, edge, integration, and budget checks");
    return 0;
}
