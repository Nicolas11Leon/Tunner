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

static inline double _fx_blackman_harris(double u) {
    if (u <= 0.0 || u >= 1.0) return 0.0;
    return 0.35875 -
           0.48829 * cos(TUNNER_FX_TWO_PI_D * u) +
           0.14128 * cos(2.0 * TUNNER_FX_TWO_PI_D * u) -
           0.01168 * cos(3.0 * TUNNER_FX_TWO_PI_D * u);
}

static inline double _fx_sinc(double x) {
    double ax = fabs(x);
    if (ax < 1e-8) return 1.0;
    double px = TUNNER_FX_PI_D * x;
    return sin(px) / px;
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
    if (!isfinite(rate_ratio) || rate_ratio < 0.25) rate_ratio = 0.25;
    if (rate_ratio > 4.0) rate_ratio = 4.0;

    for (uint32_t i = 0u; i < in_frames; i++) {
        uint32_t w = r->write_idx & TUNNER_FX_SINC_HIST_MASK;
        r->hist_l[w] = (in_l != NULL) ? tunner_fx_sanitize_f(in_l[i]) : 0.0f;
        r->hist_r[w] = (in_r != NULL) ? tunner_fx_sanitize_f(in_r[i]) : r->hist_l[w];
        r->write_idx++;
        r->total_written++;
    }

    double fc = (rate_ratio > 1.0) ? (0.90 / rate_ratio) : 1.0;
    const int half = (int)TUNNER_FX_SINC_HALF_WIDTH;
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

        for (int k = -half + 1; k <= half; k++) {
            int64_t sample_idx = idx0 + k;
            double dt = (double)sample_idx - pos;
            double u = (dt / (double)half + 1.0) * 0.5;
            double w = fc * _fx_sinc(fc * dt) * _fx_blackman_harris(u);
            norm += w;
            if (sample_idx >= earliest_valid && sample_idx < (int64_t)r->total_written) {
                uint32_t ring_i = (uint32_t)((uint64_t)sample_idx & TUNNER_FX_SINC_HIST_MASK);
                sum_l += w * (double)r->hist_l[ring_i];
                sum_r += w * (double)r->hist_r[ring_i];
            }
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

