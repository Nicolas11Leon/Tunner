#include "tunner_binaural_panner.h"

#include <math.h>
#include <string.h>

#define TUNNER_BINAURAL_PI_F 3.14159265358979323846f
#define TUNNER_BINAURAL_MIN_CUTOFF_HZ 1500.0f
#define TUNNER_BINAURAL_MAX_CUTOFF_HZ 18000.0f
#define TUNNER_BINAURAL_HEAD_RADIUS_M 0.0875f
#define TUNNER_BINAURAL_SPEED_OF_SOUND_MPS 343.0f
#define TUNNER_BINAURAL_MAX_SHADOW_ATTENUATION 0.4f
#define TUNNER_BINAURAL_DEFAULT_RAMP_MS 5.0f
#define TUNNER_BINAURAL_MAX_RAMP_MS 1000.0f

static void tunner_binaural_ramp_init(TunnerBinauralRamp* ramp, float value) {
    ramp->current = value;
    ramp->target = value;
    ramp->step = 0.0f;
    ramp->remaining = 0u;
}

static void tunner_binaural_ramp_set(
    TunnerBinauralRamp* ramp,
    float target,
    float ramp_ms,
    uint32_t sample_rate
) {
    if (!isfinite(target)) return;
    if (!isfinite(ramp_ms) || ramp_ms <= 0.0f || sample_rate == 0u) {
        tunner_binaural_ramp_init(ramp, target);
        return;
    }
    float sample_count_f = ramp_ms * 0.001f * (float)sample_rate;
    uint32_t sample_count = sample_count_f > 1.0f
        ? (uint32_t)lroundf(sample_count_f) : 1u;
    ramp->target = target;
    ramp->step = (target - ramp->current) / (float)sample_count;
    ramp->remaining = sample_count;
}

static float tunner_binaural_ramp_next(TunnerBinauralRamp* ramp) {
    if (ramp->remaining > 0u) {
        ramp->current += ramp->step;
        ramp->remaining--;
        if (ramp->remaining == 0u) ramp->current = ramp->target;
    }
    return ramp->current;
}

static float tunner_binaural_read_delay(const float* buffer, uint32_t write_index, float delay) {
    if (delay < 0.0f) delay = 0.0f;
    if (delay > (float)(TUNNER_BINAURAL_DELAY_SAMPLES - 2u)) {
        delay = (float)(TUNNER_BINAURAL_DELAY_SAMPLES - 2u);
    }
    uint32_t whole = (uint32_t)floorf(delay);
    float fraction = delay - (float)whole;
    uint32_t index_a = (write_index - 1u - whole) & (TUNNER_BINAURAL_DELAY_SAMPLES - 1u);
    uint32_t index_b = (index_a - 1u) & (TUNNER_BINAURAL_DELAY_SAMPLES - 1u);
    return buffer[index_a] + fraction * (buffer[index_b] - buffer[index_a]);
}

void tunner_binaural_panner_init(TunnerBinauralPanner* panner) {
    if (panner == NULL) return;
    memset(panner, 0, sizeof(*panner));
    tunner_binaural_ramp_init(&panner->mix, 0.0f);
    tunner_binaural_ramp_init(&panner->left_gain, 1.0f);
    tunner_binaural_ramp_init(&panner->right_gain, 1.0f);
}

void tunner_binaural_panner_set(
    TunnerBinauralPanner* panner,
    uint32_t enabled,
    float azimuth_degrees,
    float ramp_ms,
    uint32_t sample_rate
) {
    if (panner == NULL || !isfinite(azimuth_degrees)) return;
    if (!isfinite(ramp_ms) || ramp_ms < 0.0f) ramp_ms = TUNNER_BINAURAL_DEFAULT_RAMP_MS;
    if (ramp_ms > TUNNER_BINAURAL_MAX_RAMP_MS) ramp_ms = TUNNER_BINAURAL_MAX_RAMP_MS;
    if (azimuth_degrees < -180.0f) azimuth_degrees = -180.0f;
    if (azimuth_degrees > 180.0f) azimuth_degrees = 180.0f;
    if (sample_rate == 0u) sample_rate = 48000u;

    if (enabled != 0u && panner->mix.current <= 0.0f && panner->mix.remaining == 0u) {
        memset(panner->left_delay_buffer, 0, sizeof(panner->left_delay_buffer));
        memset(panner->right_delay_buffer, 0, sizeof(panner->right_delay_buffer));
        panner->write_index = 0u;
        panner->left_filter_state = 0.0f;
        panner->right_filter_state = 0.0f;
    }

    float theta = azimuth_degrees * (TUNNER_BINAURAL_PI_F / 180.0f);
    float absolute_theta = fabsf(theta);
    float effective_angle = absolute_theta <= (TUNNER_BINAURAL_PI_F * 0.5f)
        ? absolute_theta : TUNNER_BINAURAL_PI_F - absolute_theta;
    float delay_seconds = (TUNNER_BINAURAL_HEAD_RADIUS_M / TUNNER_BINAURAL_SPEED_OF_SOUND_MPS) *
        (effective_angle + sinf(effective_angle));
    float contralateral_delay = delay_seconds * (float)sample_rate;
    float left_delay = 0.0f;
    float right_delay = 0.0f;
    if (absolute_theta < (TUNNER_BINAURAL_PI_F - 0.001f)) {
        if (theta > 0.0f) left_delay = contralateral_delay;
        else if (theta < 0.0f) right_delay = contralateral_delay;
    }

    float lateral_fraction = effective_angle / (TUNNER_BINAURAL_PI_F * 0.5f);
    float cutoff = TUNNER_BINAURAL_MAX_CUTOFF_HZ -
        (TUNNER_BINAURAL_MAX_CUTOFF_HZ - TUNNER_BINAURAL_MIN_CUTOFF_HZ) *
        lateral_fraction;
    float shadow_alpha = expf(
        -2.0f * TUNNER_BINAURAL_PI_F * cutoff / (float)sample_rate
    );
    float left_alpha = 0.0f;
    float right_alpha = 0.0f;
    float left_gain = 1.0f;
    float right_gain = 1.0f;
    if (absolute_theta >= (TUNNER_BINAURAL_PI_F - 0.001f)) {
        left_alpha = shadow_alpha;
        right_alpha = shadow_alpha;
    } else if (theta > 0.0f) {
        left_alpha = shadow_alpha;
        left_gain = 1.0f - TUNNER_BINAURAL_MAX_SHADOW_ATTENUATION * sinf(absolute_theta);
    } else if (theta < 0.0f) {
        right_alpha = shadow_alpha;
        right_gain = 1.0f - TUNNER_BINAURAL_MAX_SHADOW_ATTENUATION * sinf(absolute_theta);
    }

    tunner_binaural_ramp_set(&panner->left_delay, left_delay, ramp_ms, sample_rate);
    tunner_binaural_ramp_set(&panner->right_delay, right_delay, ramp_ms, sample_rate);
    tunner_binaural_ramp_set(&panner->left_alpha, left_alpha, ramp_ms, sample_rate);
    tunner_binaural_ramp_set(&panner->right_alpha, right_alpha, ramp_ms, sample_rate);
    tunner_binaural_ramp_set(&panner->left_gain, left_gain, ramp_ms, sample_rate);
    tunner_binaural_ramp_set(&panner->right_gain, right_gain, ramp_ms, sample_rate);
    tunner_binaural_ramp_set(&panner->mix, enabled != 0u ? 1.0f : 0.0f, ramp_ms, sample_rate);
}

void tunner_binaural_panner_process_stereo(
    TunnerBinauralPanner* panner,
    float* left,
    float* right,
    uint32_t frame_count
) {
    if (panner == NULL || left == NULL || right == NULL || frame_count == 0u) return;
    if (panner->mix.current == 0.0f && panner->mix.remaining == 0u) return;

    for (uint32_t i = 0u; i < frame_count; i++) {
        float original_left = left[i];
        float original_right = right[i];
        if (!isfinite(original_left)) original_left = 0.0f;
        if (!isfinite(original_right)) original_right = 0.0f;
        float mono = 0.5f * (original_left + original_right);
        uint32_t write_index = panner->write_index;
        panner->left_delay_buffer[write_index] = mono;
        panner->right_delay_buffer[write_index] = mono;
        panner->write_index = (write_index + 1u) & (TUNNER_BINAURAL_DELAY_SAMPLES - 1u);

        float left_delayed = tunner_binaural_read_delay(
            panner->left_delay_buffer,
            panner->write_index,
            tunner_binaural_ramp_next(&panner->left_delay)
        );
        float right_delayed = tunner_binaural_read_delay(
            panner->right_delay_buffer,
            panner->write_index,
            tunner_binaural_ramp_next(&panner->right_delay)
        );
        float left_alpha = tunner_binaural_ramp_next(&panner->left_alpha);
        float right_alpha = tunner_binaural_ramp_next(&panner->right_alpha);
        panner->left_filter_state = (1.0f - left_alpha) * left_delayed +
            left_alpha * panner->left_filter_state;
        panner->right_filter_state = (1.0f - right_alpha) * right_delayed +
            right_alpha * panner->right_filter_state;
        float spatial_left = panner->left_filter_state *
            tunner_binaural_ramp_next(&panner->left_gain);
        float spatial_right = panner->right_filter_state *
            tunner_binaural_ramp_next(&panner->right_gain);
        float mix = tunner_binaural_ramp_next(&panner->mix);
        left[i] = original_left + (spatial_left - original_left) * mix;
        right[i] = original_right + (spatial_right - original_right) * mix;
    }
}
