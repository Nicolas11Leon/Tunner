#include "tunner_audio_engine_resampler.h"

#include <math.h>
#include <stdlib.h>

#if defined(__SSE2__) && !defined(TUNNER_RESAMPLER_FORCE_SCALAR)
#include <emmintrin.h>
#endif

#if defined(__ARM_NEON) || defined(__ARM_NEON__)
#include <arm_neon.h>
#endif

/* 256 fractional phases bound phase quantization to 1/256 source frame. */
#define TUNNER_RESAMPLER_PHASE_COUNT 256u
/* 28 taps are the smallest tested support that meets the measured stopband. */
#define TUNNER_RESAMPLER_TAP_COUNT 28u
/* 24 logarithmic cutoff bands cover effective source/output and playback steps up to 16. */
#define TUNNER_RESAMPLER_CUTOFF_COUNT 24u
#define TUNNER_RESAMPLER_HALF_WIDTH 14
/* 0.90 leaves a transition band for the finite Blackman-Harris kernel. */
#define TUNNER_RESAMPLER_CUTOFF_MARGIN 0.90
/* log2(16) covers 4:1 source/output conversion combined with 4x playback. */
#define TUNNER_RESAMPLER_MAX_LOG2_STEP 4.0
/* Double precision guard for sinc-at-zero and DC normalization. */
#define TUNNER_RESAMPLER_DOUBLE_EPSILON 1e-12
#define TUNNER_RESAMPLER_COEFFICIENT_COUNT \
    (TUNNER_RESAMPLER_CUTOFF_COUNT * TUNNER_RESAMPLER_PHASE_COUNT * TUNNER_RESAMPLER_TAP_COUNT)
#define TUNNER_PI_D 3.14159265358979323846
#define TUNNER_TWO_PI_D 6.28318530717958647692

struct TunnerClipResampler {
    float* coefficients;
    double step_thresholds[TUNNER_RESAMPLER_CUTOFF_COUNT];
};

static double _sinc(double value) {
    if (fabs(value) < TUNNER_RESAMPLER_DOUBLE_EPSILON) return 1.0;
    const double x = TUNNER_PI_D * value;
    return sin(x) / x;
}

static double _blackman_harris(double coordinate) {
    if (coordinate <= 0.0 || coordinate >= 1.0) return 0.0;
    return 0.35875 -
           0.48829 * cos(TUNNER_TWO_PI_D * coordinate) +
           0.14128 * cos(2.0 * TUNNER_TWO_PI_D * coordinate) -
           0.01168 * cos(3.0 * TUNNER_TWO_PI_D * coordinate);
}

static float* _phase_coefficients(
    TunnerClipResampler* resampler,
    uint32_t cutoff_index,
    uint32_t phase_index
) {
    const size_t phase_offset =
        ((size_t)cutoff_index * TUNNER_RESAMPLER_PHASE_COUNT + phase_index) *
        TUNNER_RESAMPLER_TAP_COUNT;
    return resampler->coefficients + phase_offset;
}

static const float* _phase_coefficients_const(
    const TunnerClipResampler* resampler,
    uint32_t cutoff_index,
    uint32_t phase_index
) {
    const size_t phase_offset =
        ((size_t)cutoff_index * TUNNER_RESAMPLER_PHASE_COUNT + phase_index) *
        TUNNER_RESAMPLER_TAP_COUNT;
    return resampler->coefficients + phase_offset;
}

TunnerClipResampler* tunner_clip_resampler_create(void) {
    TunnerClipResampler* resampler =
        (TunnerClipResampler*)calloc(1u, sizeof(TunnerClipResampler));
    if (resampler == NULL) return NULL;
    resampler->coefficients = (float*)malloc(
        (size_t)TUNNER_RESAMPLER_COEFFICIENT_COUNT * sizeof(float)
    );
    if (resampler->coefficients == NULL) {
        free(resampler);
        return NULL;
    }

    for (uint32_t cutoff_index = 0u; cutoff_index < TUNNER_RESAMPLER_CUTOFF_COUNT; cutoff_index++) {
        const double progress = (double)cutoff_index / (double)(TUNNER_RESAMPLER_CUTOFF_COUNT - 1u);
        const double step_threshold = exp2(progress * TUNNER_RESAMPLER_MAX_LOG2_STEP);
        const double cutoff = TUNNER_RESAMPLER_CUTOFF_MARGIN / step_threshold;
        resampler->step_thresholds[cutoff_index] = step_threshold;

        for (uint32_t phase_index = 0u; phase_index < TUNNER_RESAMPLER_PHASE_COUNT; phase_index++) {
            const double fraction = (double)phase_index / (double)TUNNER_RESAMPLER_PHASE_COUNT;
            float* coefficients = _phase_coefficients(resampler, cutoff_index, phase_index);
            double normalization = 0.0;

            for (uint32_t tap = 0u; tap < TUNNER_RESAMPLER_TAP_COUNT; tap++) {
                const int offset = (int)tap - (TUNNER_RESAMPLER_HALF_WIDTH - 1);
                const double distance = (double)offset - fraction;
                const double window_coordinate =
                    (distance / (double)TUNNER_RESAMPLER_HALF_WIDTH + 1.0) * 0.5;
                const double coefficient =
                    cutoff * _sinc(cutoff * distance) * _blackman_harris(window_coordinate);
                coefficients[tap] = (float)coefficient;
                normalization += coefficient;
            }

            if (fabs(normalization) > TUNNER_RESAMPLER_DOUBLE_EPSILON) {
                const float reciprocal = (float)(1.0 / normalization);
                for (uint32_t tap = 0u; tap < TUNNER_RESAMPLER_TAP_COUNT; tap++) {
                    coefficients[tap] *= reciprocal;
                }
            }
        }
    }
    return resampler;
}

void tunner_clip_resampler_destroy(TunnerClipResampler* resampler) {
    if (resampler == NULL) return;
    free(resampler->coefficients);
    free(resampler);
}

static uint32_t _cutoff_index(const TunnerClipResampler* resampler, double step) {
    if (step <= 1.0) return 0u;
    for (uint32_t index = 0u; index < TUNNER_RESAMPLER_CUTOFF_COUNT; index++) {
        if (step <= resampler->step_thresholds[index]) return index;
    }
    return TUNNER_RESAMPLER_CUTOFF_COUNT - 1u;
}

static float _read_tap(const float* samples, uint32_t frame_count, int64_t index, uint32_t loop) {
    if (loop != 0u) {
        const int64_t length = (int64_t)frame_count;
        int64_t wrapped = index;
        if (wrapped < 0) wrapped += length;
        else if (wrapped >= length) wrapped -= length;
        if (wrapped < 0 || wrapped >= length) {
            wrapped %= length;
            if (wrapped < 0) wrapped += length;
        }
        return samples[(uint32_t)wrapped];
    }
    if (index < 0) return samples[0];
    if ((uint64_t)index >= (uint64_t)frame_count) return samples[frame_count - 1u];
    return samples[(uint32_t)index];
}

static void _dot_product_stereo(
    const float* left,
    const float* right,
    const float* coefficients,
    float* out_left,
    float* out_right,
    uint32_t force_scalar
) {
    if (force_scalar != 0u) {
        float scalar_l = 0.0f;
        float scalar_r = 0.0f;
        for (uint32_t tap = 0u; tap < TUNNER_RESAMPLER_TAP_COUNT; tap++) {
            const float coefficient = coefficients[tap];
            scalar_l += left[tap] * coefficient;
            scalar_r += right[tap] * coefficient;
        }
        *out_left = scalar_l;
        *out_right = scalar_r;
        return;
    }
#if defined(__SSE2__) && !defined(TUNNER_RESAMPLER_FORCE_SCALAR)
    __m128 sum_l = _mm_setzero_ps();
    __m128 sum_r = _mm_setzero_ps();
    for (uint32_t tap = 0u; tap < TUNNER_RESAMPLER_TAP_COUNT; tap += 4u) {
        const __m128 h = _mm_loadu_ps(coefficients + tap);
        sum_l = _mm_add_ps(sum_l, _mm_mul_ps(_mm_loadu_ps(left + tap), h));
        sum_r = _mm_add_ps(sum_r, _mm_mul_ps(_mm_loadu_ps(right + tap), h));
    }
    const __m128 high_l = _mm_movehl_ps(sum_l, sum_l);
    const __m128 pair_l = _mm_add_ps(sum_l, high_l);
    const __m128 high_r = _mm_movehl_ps(sum_r, sum_r);
    const __m128 pair_r = _mm_add_ps(sum_r, high_r);
    const __m128 lane_l = _mm_shuffle_ps(pair_l, pair_l, _MM_SHUFFLE(1, 1, 1, 1));
    const __m128 lane_r = _mm_shuffle_ps(pair_r, pair_r, _MM_SHUFFLE(1, 1, 1, 1));
    *out_left = _mm_cvtss_f32(_mm_add_ss(pair_l, lane_l));
    *out_right = _mm_cvtss_f32(_mm_add_ss(pair_r, lane_r));
#elif (defined(__ARM_NEON) || defined(__ARM_NEON__)) && !defined(TUNNER_RESAMPLER_FORCE_SCALAR)
    float32x4_t sum_l = vdupq_n_f32(0.0f);
    float32x4_t sum_r = vdupq_n_f32(0.0f);
    for (uint32_t tap = 0u; tap < TUNNER_RESAMPLER_TAP_COUNT; tap += 4u) {
        const float32x4_t h = vld1q_f32(coefficients + tap);
        sum_l = vmlaq_f32(sum_l, vld1q_f32(left + tap), h);
        sum_r = vmlaq_f32(sum_r, vld1q_f32(right + tap), h);
    }
    const float32x2_t pair_l = vadd_f32(vget_low_f32(sum_l), vget_high_f32(sum_l));
    const float32x2_t pair_r = vadd_f32(vget_low_f32(sum_r), vget_high_f32(sum_r));
    *out_left = vget_lane_f32(vpadd_f32(pair_l, pair_l), 0);
    *out_right = vget_lane_f32(vpadd_f32(pair_r, pair_r), 0);
#else
    float sum_l = 0.0f;
    float sum_r = 0.0f;
    for (uint32_t tap = 0u; tap < TUNNER_RESAMPLER_TAP_COUNT; tap++) {
        const float coefficient = coefficients[tap];
        sum_l += left[tap] * coefficient;
        sum_r += right[tap] * coefficient;
    }
    *out_left = sum_l;
    *out_right = sum_r;
#endif
}

static void _resample_taps(
    const TunnerClipResampler* resampler,
    const float* left,
    const float* right,
    uint32_t frame_count,
    double position,
    uint32_t loop,
    double step,
    uint32_t force_scalar,
    float* out_left,
    float* out_right
) {
    if (left == NULL || frame_count == 0u || !isfinite(position)) {
        *out_left = 0.0f;
        *out_right = 0.0f;
        return;
    }
    if (loop != 0u) {
        if (position < 0.0 || position >= (double)frame_count) {
            position = fmod(position, (double)frame_count);
            if (position < 0.0) position += (double)frame_count;
        }
    } else if (position < 0.0) {
        position = 0.0;
    } else if (position >= (double)frame_count) {
        position = (double)(frame_count - 1u);
    }
    const float* safe_right = (right != NULL) ? right : left;
    if (resampler == NULL || resampler->coefficients == NULL) {
        const uint32_t index = (uint32_t)position;
        const uint32_t next = (index + 1u < frame_count) ? index + 1u : (loop ? 0u : frame_count - 1u);
        const double fraction = position - (double)index;
        *out_left = (float)((1.0 - fraction) * left[index] + fraction * left[next]);
        *out_right = (float)((1.0 - fraction) * safe_right[index] + fraction * safe_right[next]);
        return;
    }
    if (!isfinite(step) || step < 0.25) step = 0.25;
    if (step > 16.0) step = 16.0;
    const int64_t center = (int64_t)floor(position);
    const double fraction = position - (double)center;
    const uint32_t phase = (uint32_t)(fraction * (double)TUNNER_RESAMPLER_PHASE_COUNT);
    const uint32_t cutoff = _cutoff_index(resampler, step);
    const float* coefficients = _phase_coefficients_const(resampler, cutoff, phase);
    float taps_l[TUNNER_RESAMPLER_TAP_COUNT];
    float taps_r[TUNNER_RESAMPLER_TAP_COUNT];
    for (uint32_t tap = 0u; tap < TUNNER_RESAMPLER_TAP_COUNT; tap++) {
        const int offset = (int)tap - (TUNNER_RESAMPLER_HALF_WIDTH - 1);
        const int64_t sample_index = center + offset;
        taps_l[tap] = _read_tap(left, frame_count, sample_index, loop);
        taps_r[tap] = _read_tap(safe_right, frame_count, sample_index, loop);
    }
    _dot_product_stereo(taps_l, taps_r, coefficients, out_left, out_right, force_scalar);
}

float tunner_clip_resampler_sample(
    const TunnerClipResampler* resampler,
    const float* samples,
    uint32_t frame_count,
    double position,
    uint32_t loop,
    double step
) {
    float out_left = 0.0f;
    float out_right = 0.0f;
    _resample_taps(resampler, samples, NULL, frame_count, position, loop, step, 0u, &out_left, &out_right);
    return out_left;
}

void tunner_clip_resampler_sample_stereo(
    const TunnerClipResampler* resampler,
    const float* left,
    const float* right,
    uint32_t frame_count,
    double position,
    uint32_t loop,
    double step,
    float* out_left,
    float* out_right
) {
    if (out_left == NULL || out_right == NULL) return;
    _resample_taps(resampler, left, right, frame_count, position, loop, step, 0u, out_left, out_right);
}

void tunner_clip_resampler_sample_stereo_scalar(
    const TunnerClipResampler* resampler,
    const float* left,
    const float* right,
    uint32_t frame_count,
    double position,
    uint32_t loop,
    double step,
    float* out_left,
    float* out_right
) {
    if (out_left == NULL || out_right == NULL) return;
    _resample_taps(resampler, left, right, frame_count, position, loop, step, 1u, out_left, out_right);
}
