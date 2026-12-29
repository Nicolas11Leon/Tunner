#include "tunner_dj_fx_internal.h"
#include <stdlib.h>
#include <string.h>

/* ============================================================================
 * Remuestreo Windowed-Sinc Bandlimited (Blackman-Harris 32 taps)
 * ========================================================================== */

TUNNER_FX_EXPORT TunnerSincResampler* tunner_sinc_create(void) {
    TunnerSincResampler* r = (TunnerSincResampler*)calloc(1, sizeof(TunnerSincResampler));
    if (r != NULL) {
        tunner_sinc_init(r);
    }
    return r;
}

TUNNER_FX_EXPORT void tunner_sinc_destroy(TunnerSincResampler* r) {
    free(r);
}

TUNNER_FX_EXPORT void tunner_sinc_init(TunnerSincResampler* r) {
    if (r == NULL) return;
    memset(r, 0, sizeof(*r));
}

static inline double _fx_clamp_rate(double rate_ratio) {
    if (!isfinite(rate_ratio) || rate_ratio < 0.25) return 0.25;
    return rate_ratio > 4.0 ? 4.0 : rate_ratio;
}

TUNNER_FX_EXPORT void tunner_sinc_reset(TunnerSincResampler* r) {
    if (r == NULL) return;
    r->write_idx = 0u;
    r->total_written = 0u;
    r->read_pos = 0.0;
}

static void _fx_sinc_push(
    TunnerSincResampler* r,
    const float* in_l,
    const float* in_r,
    uint32_t frames
) {
    for (uint32_t i = 0u; i < frames; i++) {
        uint32_t w = r->write_idx & TUNNER_FX_SINC_HIST_MASK;
        r->hist_l[w] = (in_l != NULL) ? tunner_fx_sanitize_f(in_l[i]) : 0.0f;
        r->hist_r[w] = (in_r != NULL) ? tunner_fx_sanitize_f(in_r[i]) : r->hist_l[w];
        r->write_idx++;
        r->total_written++;
    }
}

TUNNER_FX_EXPORT void tunner_sinc_prime(
    TunnerSincResampler* r,
    const float* history_l,
    const float* history_r,
    uint32_t frames
) {
    if (r == NULL) return;
    tunner_sinc_reset(r);
    if (frames > TUNNER_FX_SINC_HALF_WIDTH) frames = TUNNER_FX_SINC_HALF_WIDTH;
    _fx_sinc_push(r, history_l, history_r, frames);
    r->read_pos = (double)frames;
}

TUNNER_FX_EXPORT uint32_t tunner_sinc_input_needed(
    const TunnerSincResampler* r,
    uint32_t out_frames,
    double rate_ratio
) {
    if (r == NULL || out_frames == 0u) return 0u;
    const double last = r->read_pos +
                        (double)(out_frames - 1u) * _fx_clamp_rate(rate_ratio);
    const int64_t need = (int64_t)floor(last) +
                         (int64_t)TUNNER_FX_SINC_HALF_WIDTH + 1 -
                         (int64_t)r->total_written;
    return need > 0 ? (uint32_t)need : 0u;
}

TUNNER_FX_EXPORT uint32_t tunner_sinc_process_stereo(
    TunnerSincResampler* r,
    const float* in_l,
    const float* in_r,
    uint32_t in_frames,
    float* out_l,
    float* out_r,
    uint32_t max_out_frames,
    double rate_ratio
) {
    if (r == NULL || out_l == NULL || max_out_frames == 0u) return 0u;
    rate_ratio = _fx_clamp_rate(rate_ratio);

    _fx_sinc_push(r, in_l, in_r, in_frames);

    const double fc = (rate_ratio > 1.0) ? (0.90 / rate_ratio) : 1.0;
    const int half = (int)TUNNER_FX_SINC_HALF_WIDTH;
    /* Los argumentos del seno del sinc y del coseno de la ventana avanzan un
     * paso fijo entre coeficientes: se giran en lugar de recalcularlos. */
    const double sinc_step = TUNNER_FX_PI_D * fc;
    const double window_step = TUNNER_FX_PI_D / (double)half;
    const double sinc_step_sin = sin(sinc_step);
    const double sinc_step_cos = cos(sinc_step);
    const double window_step_sin = sin(window_step);
    const double window_step_cos = cos(window_step);
    uint32_t out_count = 0u;

    while (out_count < max_out_frames) {
        double pos = r->read_pos;
        int64_t idx0 = (int64_t)floor(pos);
        if (idx0 + half >= (int64_t)r->total_written) {
            break;
        }

        double sum_l = 0.0;
        double sum_r = 0.0;
        double norm = 0.0;
        int64_t earliest_valid = (r->total_written > (uint64_t)TUNNER_FX_SINC_HIST_LEN)
                                     ? (int64_t)(r->total_written - TUNNER_FX_SINC_HIST_LEN)
                                     : 0;

        const double first_dt = (double)(1 - half) - (pos - (double)idx0);
        double sinc_sin = sin(sinc_step * first_dt);
        double sinc_cos = cos(sinc_step * first_dt);
        double window_sin = sin(window_step * first_dt);
        double window_cos = cos(window_step * first_dt);

        for (int k = -half + 1; k <= half; k++) {
            int64_t sample_idx = idx0 + k;
            double dt = (double)sample_idx - pos;
            /* Blackman-Harris en u = (dt / half + 1) / 2, con c = cos(2 pi u). */
            const double c = -window_cos;
            double w = 0.0;
            if (dt < (double)half) {
                const double window = 0.35875 - 0.48829 * c +
                                      0.14128 * (2.0 * c * c - 1.0) -
                                      0.01168 * (4.0 * c * c * c - 3.0 * c);
                const double sinc = fabs(dt) < 1e-8
                                        ? fc
                                        : sinc_sin / (TUNNER_FX_PI_D * dt);
                w = sinc * window;
            }
            norm += w;
            if (sample_idx >= earliest_valid && sample_idx < (int64_t)r->total_written) {
                uint32_t ring_i = (uint32_t)((uint64_t)sample_idx & TUNNER_FX_SINC_HIST_MASK);
                sum_l += w * (double)r->hist_l[ring_i];
                sum_r += w * (double)r->hist_r[ring_i];
            }
            const double next_sinc_sin = sinc_sin * sinc_step_cos + sinc_cos * sinc_step_sin;
            sinc_cos = sinc_cos * sinc_step_cos - sinc_sin * sinc_step_sin;
            sinc_sin = next_sinc_sin;
            const double next_window_sin =
                window_sin * window_step_cos + window_cos * window_step_sin;
            window_cos = window_cos * window_step_cos - window_sin * window_step_sin;
            window_sin = next_window_sin;
        }

        if (fabs(norm) > 1e-9) {
            sum_l /= norm;
            sum_r /= norm;
        }
        out_l[out_count] = (float)sum_l;
        if (out_r != NULL) {
            out_r[out_count] = (float)sum_r;
        }
        out_count++;
        r->read_pos += rate_ratio;
    }

    return out_count;
}

TUNNER_FX_EXPORT uint32_t tunner_sinc_resample_mono(
    const float* in_samples,
    uint32_t in_frames,
    float* out_samples,
    uint32_t max_out_frames,
    double rate_ratio
) {
    if (in_samples == NULL || out_samples == NULL || in_frames == 0u || max_out_frames == 0u) {
        return 0u;
    }
    TunnerSincResampler* r = tunner_sinc_create();
    if (r == NULL) return 0u;

    uint32_t produced = tunner_sinc_process_stereo(
        r,
        in_samples,
        NULL,
        in_frames,
        out_samples,
        NULL,
        max_out_frames,
        rate_ratio
    );
    if (produced < max_out_frames) {
        float zeros[TUNNER_FX_SINC_HALF_WIDTH];
        memset(zeros, 0, sizeof(zeros));
        produced += tunner_sinc_process_stereo(
            r,
            zeros,
            NULL,
            TUNNER_FX_SINC_HALF_WIDTH,
            out_samples + produced,
            NULL,
            max_out_frames - produced,
            rate_ratio
        );
    }
    tunner_sinc_destroy(r);
    return produced;
}
