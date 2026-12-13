#include "tunner_dj_fx.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

#define TUNNER_FX_PI_F 3.14159265358979323846f
#define TUNNER_FX_TWO_PI_F 6.28318530717958647692f
#define TUNNER_FX_PI_D 3.14159265358979323846
#define TUNNER_FX_TWO_PI_D 6.28318530717958647692
#define TUNNER_FX_MIN_DENOM 1e-12f
#define TUNNER_FX_WSOLA_TRANSIENT_PEAK_TO_RMS 6.0
#define TUNNER_FX_DELAY_MASK (TUNNER_FX_DELAY_MAX_FRAMES - 1u)
#define TUNNER_FX_SINC_HIST_MASK (TUNNER_FX_SINC_HIST_LEN - 1u)

/* ============================================================================
 * Utilidades y Rampas
 * ========================================================================== */

static inline float _fx_clamp_f(float v, float lo, float hi) {
    if (!isfinite(v)) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static inline float _fx_sanitize_f(float v) {
    return isfinite(v) ? v : 0.0f;
}

TUNNER_FX_EXPORT void tunner_fx_ramp_init(TunnerFxRamp* r, float value) {
    if (r == NULL) return;
    float clean = _fx_sanitize_f(value);
    r->current = clean;
    r->target = clean;
    r->step = 0.0f;
    r->remaining = 0u;
}

TUNNER_FX_EXPORT void tunner_fx_ramp_set(
    TunnerFxRamp* r,
    float target,
    float ramp_ms,
    uint32_t sample_rate
) {
    if (r == NULL || !isfinite(target)) return;
    if (!isfinite(ramp_ms) || ramp_ms <= 0.0f || sample_rate == 0u) {
        r->current = target;
        r->target = target;
        r->step = 0.0f;
        r->remaining = 0u;
        return;
    }
    long rounded = lroundf(ramp_ms * 0.001f * (float)sample_rate);
    uint32_t samples = (rounded > 1L) ? (uint32_t)rounded : 1u;
    r->target = target;
    r->step = (target - r->current) / (float)samples;
    r->remaining = samples;
}

TUNNER_FX_EXPORT float tunner_fx_ramp_next(TunnerFxRamp* r) {
    if (r->remaining > 0u) {
        r->current += r->step;
        r->remaining--;
        if (r->remaining == 0u) {
            r->current = r->target;
        }
    }
    return r->current;
}

/* ============================================================================
 * Filtro Biquad Estereo (Direct Form II Transposed) - Estado Persistente
 * ========================================================================== */

TUNNER_FX_EXPORT void tunner_biquad_init(TunnerBiquad* bq) {
    if (bq == NULL) return;
    bq->b0 = 1.0f;
    bq->b1 = 0.0f;
    bq->b2 = 0.0f;
    bq->a1 = 0.0f;
    bq->a2 = 0.0f;
    bq->z1_l = 0.0f;
    bq->z2_l = 0.0f;
    bq->z1_r = 0.0f;
    bq->z2_r = 0.0f;
}

TUNNER_FX_EXPORT void tunner_biquad_set_params(
    TunnerBiquad* bq,
    TunnerBiquadType type,
    float frequency_hz,
    float q,
    float gain_db,
    uint32_t sample_rate
) {
    if (bq == NULL) return;
    double sr = (sample_rate > 0u) ? (double)sample_rate : 48000.0;
    double max_f = sr * 0.495;
    double fc = (double)frequency_hz;
    if (!isfinite(fc)) fc = 1000.0;
    if (fc < 10.0) fc = 10.0;
    if (fc > max_f) fc = max_f;

    double safe_q = (double)q;
    if (!isfinite(safe_q) || safe_q < 0.1) safe_q = 0.1;
    if (safe_q > 20.0) safe_q = 20.0;

    double db = (double)gain_db;
    if (!isfinite(db)) db = 0.0;
    if (db < -60.0) db = -60.0;
    if (db > 24.0) db = 24.0;

    double w0 = TUNNER_FX_TWO_PI_D * fc / sr;
    double cos_w0 = cos(w0);
    double sin_w0 = sin(w0);
    double alpha = sin_w0 / (2.0 * safe_q);
    double a = pow(10.0, db / 40.0);

    double b0 = 1.0, b1 = 0.0, b2 = 0.0;
    double a0 = 1.0, a1 = 0.0, a2 = 0.0;

    switch (type) {
        case TUNNER_BIQUAD_LOWPASS:
            b0 = (1.0 - cos_w0) * 0.5;
            b1 = 1.0 - cos_w0;
            b2 = (1.0 - cos_w0) * 0.5;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cos_w0;
            a2 = 1.0 - alpha;
            break;
        case TUNNER_BIQUAD_HIGHPASS:
            b0 = (1.0 + cos_w0) * 0.5;
            b1 = -(1.0 + cos_w0);
            b2 = (1.0 + cos_w0) * 0.5;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cos_w0;
            a2 = 1.0 - alpha;
            break;
        case TUNNER_BIQUAD_BANDPASS:
            b0 = alpha;
            b1 = 0.0;
            b2 = -alpha;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cos_w0;
            a2 = 1.0 - alpha;
            break;
        case TUNNER_BIQUAD_NOTCH:
            b0 = 1.0;
            b1 = -2.0 * cos_w0;
            b2 = 1.0;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cos_w0;
            a2 = 1.0 - alpha;
            break;
        case TUNNER_BIQUAD_LOWSHELF: {
            double two_sqrt_a_alpha = 2.0 * sqrt(a) * alpha;
            b0 = a * ((a + 1.0) - (a - 1.0) * cos_w0 + two_sqrt_a_alpha);
            b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cos_w0);
            b2 = a * ((a + 1.0) - (a - 1.0) * cos_w0 - two_sqrt_a_alpha);
            a0 = (a + 1.0) + (a - 1.0) * cos_w0 + two_sqrt_a_alpha;
            a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cos_w0);
            a2 = (a + 1.0) + (a - 1.0) * cos_w0 - two_sqrt_a_alpha;
            break;
        }
        case TUNNER_BIQUAD_PEAKING:
            b0 = 1.0 + alpha * a;
            b1 = -2.0 * cos_w0;
            b2 = 1.0 - alpha * a;
            a0 = 1.0 + alpha / a;
            a1 = -2.0 * cos_w0;
            a2 = 1.0 - alpha / a;
            break;
        case TUNNER_BIQUAD_HIGHSHELF: {
            double two_sqrt_a_alpha = 2.0 * sqrt(a) * alpha;
            b0 = a * ((a + 1.0) + (a - 1.0) * cos_w0 + two_sqrt_a_alpha);
            b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cos_w0);
            b2 = a * ((a + 1.0) + (a - 1.0) * cos_w0 - two_sqrt_a_alpha);
            a0 = (a + 1.0) - (a - 1.0) * cos_w0 + two_sqrt_a_alpha;
            a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cos_w0);
            a2 = (a + 1.0) - (a - 1.0) * cos_w0 - two_sqrt_a_alpha;
            break;
        }
        case TUNNER_BIQUAD_ALLPASS:
            b0 = 1.0 - alpha;
            b1 = -2.0 * cos_w0;
            b2 = 1.0 + alpha;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cos_w0;
            a2 = 1.0 - alpha;
            break;
    }

    if (fabs(a0) > 1e-12) {
        double inv_a0 = 1.0 / a0;
        bq->b0 = (float)(b0 * inv_a0);
        bq->b1 = (float)(b1 * inv_a0);
        bq->b2 = (float)(b2 * inv_a0);
        bq->a1 = (float)(a1 * inv_a0);
        bq->a2 = (float)(a2 * inv_a0);
    }
    /* No se reinician z1_l/z2_l/z1_r/z2_r para garantizar continuidad de fase */
}

static inline void _fx_biquad_step_stereo(
    TunnerBiquad* bq,
    float xl,
    float xr,
    float* out_l,
    float* out_r
) {
    float cl = _fx_sanitize_f(xl);
    float cr = _fx_sanitize_f(xr);

    float yl = bq->b0 * cl + bq->z1_l;
    bq->z1_l = bq->b1 * cl - bq->a1 * yl + bq->z2_l;
    bq->z2_l = bq->b2 * cl - bq->a2 * yl;

    float yr = bq->b0 * cr + bq->z1_r;
    bq->z1_r = bq->b1 * cr - bq->a1 * yr + bq->z2_r;
    bq->z2_r = bq->b2 * cr - bq->a2 * yr;

    *out_l = yl;
    *out_r = yr;
}

TUNNER_FX_EXPORT void tunner_biquad_process_stereo(
    TunnerBiquad* bq,
    float* left,
    float* right,
    uint32_t frames
) {
    if (bq == NULL || left == NULL || right == NULL) return;
    for (uint32_t i = 0u; i < frames; i++) {
        _fx_biquad_step_stereo(bq, left[i], right[i], &left[i], &right[i]);
    }
}

/* ============================================================================
 * EQ Isolator de 3 Bandas Linkwitz-Riley 4to Orden (24 dB/oct) por Deck
 * ========================================================================== */

TUNNER_FX_EXPORT void tunner_dj_eq_init(TunnerDjDeckEq* eq, uint32_t sample_rate) {
    if (eq == NULL) return;
    memset(eq, 0, sizeof(*eq));
    eq->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    eq->bypassed = 0u;
    eq->target_low = 1.0f;
    eq->target_mid = 1.0f;
    eq->target_high = 1.0f;
    tunner_fx_ramp_init(&eq->low_ramp, 1.0f);
    tunner_fx_ramp_init(&eq->mid_ramp, 1.0f);
    tunner_fx_ramp_init(&eq->high_ramp, 1.0f);
    tunner_fx_ramp_init(&eq->active_ramp, 0.0f);

    tunner_biquad_init(&eq->lp1_a);
    tunner_biquad_init(&eq->lp1_b);
    tunner_biquad_init(&eq->hp1_a);
    tunner_biquad_init(&eq->hp1_b);
    tunner_biquad_init(&eq->lp2_a);
    tunner_biquad_init(&eq->lp2_b);
    tunner_biquad_init(&eq->hp2_a);
    tunner_biquad_init(&eq->hp2_b);
    tunner_biquad_init(&eq->low_ap2);

    tunner_biquad_set_params(&eq->lp1_a, TUNNER_BIQUAD_LOWPASS, TUNNER_FX_EQ_LOW_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);
    tunner_biquad_set_params(&eq->lp1_b, TUNNER_BIQUAD_LOWPASS, TUNNER_FX_EQ_LOW_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);
    tunner_biquad_set_params(&eq->hp1_a, TUNNER_BIQUAD_HIGHPASS, TUNNER_FX_EQ_LOW_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);
    tunner_biquad_set_params(&eq->hp1_b, TUNNER_BIQUAD_HIGHPASS, TUNNER_FX_EQ_LOW_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);

    tunner_biquad_set_params(&eq->lp2_a, TUNNER_BIQUAD_LOWPASS, TUNNER_FX_EQ_HIGH_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);
    tunner_biquad_set_params(&eq->lp2_b, TUNNER_BIQUAD_LOWPASS, TUNNER_FX_EQ_HIGH_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);
    tunner_biquad_set_params(&eq->hp2_a, TUNNER_BIQUAD_HIGHPASS, TUNNER_FX_EQ_HIGH_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);
    tunner_biquad_set_params(&eq->hp2_b, TUNNER_BIQUAD_HIGHPASS, TUNNER_FX_EQ_HIGH_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);

    tunner_biquad_set_params(&eq->low_ap2, TUNNER_BIQUAD_ALLPASS, TUNNER_FX_EQ_HIGH_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, eq->sample_rate);
}

TUNNER_FX_EXPORT void tunner_dj_eq_set_band(
    TunnerDjDeckEq* eq,
    uint32_t band,
    float gain_linear,
    uint32_t kill,
    float ramp_ms
) {
    if (eq == NULL) return;
    float g = _fx_clamp_f(gain_linear, 0.0f, 2.0f);
    float eff = kill ? 0.0f : g;
    switch (band) {
        case 0u:
            eq->kill_low = kill ? 1u : 0u;
            eq->target_low = g;
            tunner_fx_ramp_set(&eq->low_ramp, eff, ramp_ms, eq->sample_rate);
            break;
        case 1u:
            eq->kill_mid = kill ? 1u : 0u;
            eq->target_mid = g;
            tunner_fx_ramp_set(&eq->mid_ramp, eff, ramp_ms, eq->sample_rate);
            break;
        case 2u:
            eq->kill_high = kill ? 1u : 0u;
            eq->target_high = g;
            tunner_fx_ramp_set(&eq->high_ramp, eff, ramp_ms, eq->sample_rate);
            break;
        default:
            break;
    }
    if (!eq->bypassed) {
        int any_active = eq->kill_low || eq->kill_mid || eq->kill_high ||
                         fabsf(eq->target_low - 1.0f) > 0.001f ||
                         fabsf(eq->target_mid - 1.0f) > 0.001f ||
                         fabsf(eq->target_high - 1.0f) > 0.001f;
        tunner_fx_ramp_set(
            &eq->active_ramp,
            any_active ? 1.0f : 0.0f,
            ramp_ms,
            eq->sample_rate
        );
    }
}

TUNNER_FX_EXPORT void tunner_dj_eq_set_bypass(
    TunnerDjDeckEq* eq,
    uint32_t bypassed,
    float ramp_ms
) {
    if (eq == NULL) return;
    eq->bypassed = bypassed ? 1u : 0u;
    tunner_fx_ramp_set(
        &eq->active_ramp,
        eq->bypassed ? 0.0f : 1.0f,
        ramp_ms,
        eq->sample_rate
    );
}

TUNNER_FX_EXPORT void tunner_dj_eq_process_stereo(
    TunnerDjDeckEq* eq,
    float* left,
    float* right,
    uint32_t frames
) {
    if (eq == NULL || left == NULL || right == NULL) return;
    for (uint32_t i = 0u; i < frames; i++) {
        float dry_l = _fx_sanitize_f(left[i]);
        float dry_r = _fx_sanitize_f(right[i]);

        /* Cruce LR4 inferior (250 Hz) - siempre activo para mantener estado caliente */
        float lp1_l, lp1_r, low_l, low_r;
        _fx_biquad_step_stereo(&eq->lp1_a, dry_l, dry_r, &lp1_l, &lp1_r);
        _fx_biquad_step_stereo(&eq->lp1_b, lp1_l, lp1_r, &low_l, &low_r);

        float hp1_l, hp1_r, mh_l, mh_r;
        _fx_biquad_step_stereo(&eq->hp1_a, dry_l, dry_r, &hp1_l, &hp1_r);
        _fx_biquad_step_stereo(&eq->hp1_b, hp1_l, hp1_r, &mh_l, &mh_r);

        /* Compensacion all-pass en banda grave para coherencia de fase a 2500 Hz */
        _fx_biquad_step_stereo(&eq->low_ap2, low_l, low_r, &low_l, &low_r);

        /* Cruce LR4 superior (2500 Hz) */
        float lp2_l, lp2_r, mid_l, mid_r;
        _fx_biquad_step_stereo(&eq->lp2_a, mh_l, mh_r, &lp2_l, &lp2_r);
        _fx_biquad_step_stereo(&eq->lp2_b, lp2_l, lp2_r, &mid_l, &mid_r);

        float hp2_l, hp2_r, high_l, high_r;
        _fx_biquad_step_stereo(&eq->hp2_a, mh_l, mh_r, &hp2_l, &hp2_r);
        _fx_biquad_step_stereo(&eq->hp2_b, hp2_l, hp2_r, &high_l, &high_r);

        float gl = tunner_fx_ramp_next(&eq->low_ramp);
        float gm = tunner_fx_ramp_next(&eq->mid_ramp);
        float gh = tunner_fx_ramp_next(&eq->high_ramp);
        float mix = tunner_fx_ramp_next(&eq->active_ramp);

        if (mix <= 0.0f && eq->active_ramp.remaining == 0u) {
            left[i] = dry_l;
            right[i] = dry_r;
            continue;
        }

        float wet_l = (low_l * gl) + (mid_l * gm) + (high_l * gh);
        float wet_r = (low_r * gl) + (mid_r * gm) + (high_r * gh);

        left[i] = dry_l * (1.0f - mix) + wet_l * mix;
        right[i] = dry_r * (1.0f - mix) + wet_r * mix;
    }
}

/* ============================================================================
 * Filtro Bipolar Resonante (LPF / HPF) con Bypass Suave
 * ========================================================================== */

TUNNER_FX_EXPORT void tunner_bipolar_filter_init(
    TunnerBipolarFilter* f,
    uint32_t sample_rate
) {
    if (f == NULL) return;
    memset(f, 0, sizeof(*f));
    f->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    f->bypassed = 1u;
    f->position = 0.0f;
    tunner_fx_ramp_init(&f->wet_ramp, 0.0f);
    tunner_biquad_init(&f->biquad);
}

TUNNER_FX_EXPORT void tunner_bipolar_filter_set(
    TunnerBipolarFilter* f,
    float position,
    uint32_t bypassed,
    float ramp_ms
) {
    if (f == NULL) return;
    float p = _fx_clamp_f(position, -1.0f, 1.0f);
    f->position = p;
    f->bypassed = bypassed ? 1u : 0u;

    if (f->bypassed || fabsf(p) <= 0.001f) {
        tunner_fx_ramp_set(&f->wet_ramp, 0.0f, ramp_ms, f->sample_rate);
        return;
    }

    if (p < 0.0f) {
        float fc = _fx_clamp_f(20000.0f * powf(10.0f, 2.52f * p), 60.0f, 20000.0f);
        tunner_biquad_set_params(&f->biquad, TUNNER_BIQUAD_LOWPASS, fc, 1.0f, 0.0f, f->sample_rate);
    } else {
        float fc = _fx_clamp_f(20.0f * powf(10.0f, 2.78f * p), 20.0f, 12000.0f);
        tunner_biquad_set_params(&f->biquad, TUNNER_BIQUAD_HIGHPASS, fc, 1.0f, 0.0f, f->sample_rate);
    }
    tunner_fx_ramp_set(&f->wet_ramp, 1.0f, ramp_ms, f->sample_rate);
}

TUNNER_FX_EXPORT void tunner_bipolar_filter_process_stereo(
    TunnerBipolarFilter* f,
    float* left,
    float* right,
    uint32_t frames
) {
    if (f == NULL || left == NULL || right == NULL) return;
    if (f->wet_ramp.current <= 0.0f && f->wet_ramp.remaining == 0u) {
        return;
    }
    for (uint32_t i = 0u; i < frames; i++) {
        float dl = _fx_sanitize_f(left[i]);
        float dr = _fx_sanitize_f(right[i]);
        float wl, wr;
        _fx_biquad_step_stereo(&f->biquad, dl, dr, &wl, &wr);
        float w = tunner_fx_ramp_next(&f->wet_ramp);
        left[i] = dl * (1.0f - w) + wl * w;
        right[i] = dr * (1.0f - w) + wr * w;
    }
}

/* ============================================================================
 * Linea de Retardo Estereo Sincronizable
 * ========================================================================== */

TUNNER_FX_EXPORT void tunner_stereo_delay_init(TunnerStereoDelay* d) {
    if (d == NULL) return;
    memset(d, 0, sizeof(*d));
    d->delay_samples = 1u;
    tunner_fx_ramp_init(&d->wet_ramp, 0.0f);
}

TUNNER_FX_EXPORT void tunner_stereo_delay_set(
    TunnerStereoDelay* d,
    uint32_t active,
    uint32_t delay_samples,
    float feedback,
    float dry_wet,
    float ramp_ms,
    uint32_t sample_rate
) {
    if (d == NULL) return;
    d->active = active ? 1u : 0u;
    if (delay_samples < 1u) delay_samples = 1u;
    if (delay_samples >= TUNNER_FX_DELAY_MAX_FRAMES) {
        delay_samples = TUNNER_FX_DELAY_MAX_FRAMES - 1u;
    }
    d->delay_samples = delay_samples;
    d->feedback = _fx_clamp_f(feedback, 0.0f, 0.85f);
    float target_wet = d->active ? _fx_clamp_f(dry_wet, 0.0f, 1.0f) : 0.0f;
    tunner_fx_ramp_set(&d->wet_ramp, target_wet, ramp_ms, sample_rate);
}

TUNNER_FX_EXPORT void tunner_stereo_delay_process_stereo(
    TunnerStereoDelay* d,
    float* left,
    float* right,
    uint32_t frames
) {
    if (d == NULL || left == NULL || right == NULL) return;
    if (d->wet_ramp.current <= 0.0f && d->wet_ramp.remaining == 0u && !d->active) {
        return;
    }
    uint32_t delay = d->delay_samples;
    float fb = d->feedback;
    for (uint32_t i = 0u; i < frames; i++) {
        float dl = _fx_sanitize_f(left[i]);
        float dr = _fx_sanitize_f(right[i]);
        uint32_t r_idx = (d->write_idx - delay) & TUNNER_FX_DELAY_MASK;
        float del_l = d->buf_l[r_idx];
        float del_r = d->buf_r[r_idx];
        d->buf_l[d->write_idx] = dl + del_l * fb;
        d->buf_r[d->write_idx] = dr + del_r * fb;
        d->write_idx = (d->write_idx + 1u) & TUNNER_FX_DELAY_MASK;

        float wet = tunner_fx_ramp_next(&d->wet_ramp);
        left[i] = dl * (1.0f - wet) + del_l * wet;
        right[i] = dr * (1.0f - wet) + del_r * wet;
    }
}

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
        r->hist_l[w] = (in_l != NULL) ? _fx_sanitize_f(in_l[i]) : 0.0f;
        r->hist_r[w] = (in_r != NULL) ? _fx_sanitize_f(in_r[i]) : r->hist_l[w];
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

/* ============================================================================
 * Time-Stretch WSOLA (Waveform Similarity Overlap-Add)
 * ========================================================================== */

TUNNER_FX_EXPORT TunnerWsolaStretcher* tunner_wsola_create(uint32_t sample_rate) {
    TunnerWsolaStretcher* w = (TunnerWsolaStretcher*)calloc(1, sizeof(TunnerWsolaStretcher));
    if (w != NULL) {
        tunner_wsola_init(w, sample_rate);
    }
    return w;
}

TUNNER_FX_EXPORT void tunner_wsola_destroy(TunnerWsolaStretcher* w) {
    free(w);
}

TUNNER_FX_EXPORT void tunner_wsola_init(
    TunnerWsolaStretcher* w,
    uint32_t sample_rate
) {
    if (w == NULL) return;
    memset(w, 0, sizeof(*w));
    w->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    for (uint32_t i = 0u; i < TUNNER_FX_WSOLA_WIN_SIZE; i++) {
        w->hann[i] = 0.5f * (1.0f - cosf(TUNNER_FX_TWO_PI_F * (float)i / (float)TUNNER_FX_WSOLA_WIN_SIZE));
    }
}

static int32_t _fx_wsola_find_best_delta(
    const float* in_l,
    const float* in_r,
    uint32_t in_count,
    const float* ref_l,
    const float* ref_r,
    int32_t nom_pos
) {
    const int32_t hop = (int32_t)TUNNER_FX_WSOLA_HOP_SYNTH;
    const int32_t win = (int32_t)TUNNER_FX_WSOLA_WIN_SIZE;
    const int32_t tol = (int32_t)TUNNER_FX_WSOLA_TOLERANCE;

    int32_t d_min = -tol;
    int32_t d_max = tol;
    if (nom_pos + d_min < 0) d_min = -nom_pos;
    if (nom_pos + d_max + win > (int32_t)in_count) {
        d_max = (int32_t)in_count - win - nom_pos;
    }
    if (d_min > d_max) return 0;

    double ref_energy = 0.0;
    for (int32_t k = 0; k < hop; k += 4) {
        double ref_left = (double)ref_l[k];
        double ref_right = (double)ref_r[k];
        ref_energy += ref_left * ref_left + ref_right * ref_right;
    }
    if (ref_energy < 1e-12) return 0;

    /* Busqueda gruesa paso 4 */
    int32_t best_d = 0;
    double best_score = -1e30;
    for (int32_t d = d_min; d <= d_max; d += 4) {
        const float* cand = in_l + nom_pos + d;
        const float* cand_r = in_r + nom_pos + d;
        double dot = 0.0;
        double ce = 0.0;
        for (int32_t k = 0; k < hop; k += 4) {
            double left = (double)cand[k];
            double right = (double)cand_r[k];
            dot += left * (double)ref_l[k] + right * (double)ref_r[k];
            ce += left * left + right * right;
        }
        double score = dot / (sqrt(ce * ref_energy) + 1e-12);
        if (score > best_score) {
            best_score = score;
            best_d = d;
        }
    }

    /* Busqueda fina alrededor del mejor candidato */
    int32_t f_min = best_d - 4;
    int32_t f_max = best_d + 4;
    if (f_min < d_min) f_min = d_min;
    if (f_max > d_max) f_max = d_max;

    ref_energy = 0.0;
    for (int32_t k = 0; k < hop; k++) {
        double ref_left = (double)ref_l[k];
        double ref_right = (double)ref_r[k];
        ref_energy += ref_left * ref_left + ref_right * ref_right;
    }

    best_score = -1e30;
    for (int32_t d = f_min; d <= f_max; d++) {
        const float* cand = in_l + nom_pos + d;
        const float* cand_r = in_r + nom_pos + d;
        double dot = 0.0;
        double ce = 0.0;
        for (int32_t k = 0; k < hop; k++) {
            double left = (double)cand[k];
            double right = (double)cand_r[k];
            dot += left * (double)ref_l[k] + right * (double)ref_r[k];
            ce += left * left + right * right;
        }
        double score = dot / (sqrt(ce * ref_energy) + 1e-12);
        if (score > best_score) {
            best_score = score;
            best_d = d;
        }
    }
    return best_d;
}

static int _fx_wsola_find_transient(
    const float* in_l,
    const float* in_r,
    uint32_t in_count,
    uint32_t start,
    uint32_t end,
    uint32_t* transient_pos
) {
    if (in_l == NULL || in_r == NULL || transient_pos == NULL ||
        start >= end || end > in_count || start >= in_count) {
        return 0;
    }

    double derivative_energy = 0.0;
    double peak_derivative_energy = 0.0;
    uint32_t peak_pos = start;
    uint32_t derivative_count = 0u;
    uint32_t first = (start > 0u) ? start : 1u;
    for (uint32_t i = first; i < end; ++i) {
        double dl = (double)in_l[i] - (double)in_l[i - 1u];
        double dr = (double)in_r[i] - (double)in_r[i - 1u];
        double derivative_squared = dl * dl + dr * dr;
        derivative_energy += derivative_squared;
        derivative_count++;
        if (derivative_squared > peak_derivative_energy) {
            peak_derivative_energy = derivative_squared;
            peak_pos = i;
        }
    }
    if (derivative_count == 0u) return 0;

    double rms_derivative_energy = derivative_energy / (double)derivative_count;
    /* For a steady sinusoid, the stereo derivative-vector peak/RMS ratio is
     * about sqrt(2). A ratio of 6 (15.6 dB) rejects periodic content while
     * retaining abrupt musical attacks in either channel. */
    if (rms_derivative_energy <= 1e-24 ||
        peak_derivative_energy <=
            TUNNER_FX_WSOLA_TRANSIENT_PEAK_TO_RMS *
                TUNNER_FX_WSOLA_TRANSIENT_PEAK_TO_RMS * rms_derivative_energy) {
        return 0;
    }
    *transient_pos = peak_pos;
    return 1;
}

static void _fx_wsola_compact_input(TunnerWsolaStretcher* w) {
    uint32_t keep_from = (w->next_analysis_pos > (double)TUNNER_FX_WSOLA_TOLERANCE)
                             ? (uint32_t)floor(w->next_analysis_pos - (double)TUNNER_FX_WSOLA_TOLERANCE)
                             : 0u;
    if (keep_from > 0u && keep_from < w->in_count) {
        uint32_t rem = w->in_count - keep_from;
        memmove(w->in_l, w->in_l + keep_from, rem * sizeof(float));
        memmove(w->in_r, w->in_r + keep_from, rem * sizeof(float));
        w->in_count = rem;
        w->next_analysis_pos -= (double)keep_from;
    } else if (keep_from >= w->in_count) {
        w->next_analysis_pos -= (double)w->in_count;
        w->in_count = 0u;
    }
}

TUNNER_FX_EXPORT uint32_t tunner_wsola_process_stereo(
    TunnerWsolaStretcher* w,
    const float* in_l,
    const float* in_r,
    uint32_t in_frames,
    float* out_l,
    float* out_r,
    uint32_t max_out_frames,
    double tempo_ratio
) {
    if (w == NULL || out_l == NULL || max_out_frames == 0u) return 0u;
    if (!isfinite(tempo_ratio) || tempo_ratio < 0.5) tempo_ratio = 0.5;
    if (tempo_ratio > 2.0) tempo_ratio = 2.0;

    const uint32_t win = TUNNER_FX_WSOLA_WIN_SIZE;
    const uint32_t hop = TUNNER_FX_WSOLA_HOP_SYNTH;
    const uint32_t tol = TUNNER_FX_WSOLA_TOLERANCE;

    uint32_t in_offset = 0u;
    uint32_t total_out = 0u;

    while (total_out < max_out_frames) {
        /* 1. Rellenar buffer de entrada disponible */
        while (in_offset < in_frames && w->in_count < TUNNER_FX_WSOLA_BUF_LEN) {
            w->in_l[w->in_count] = (in_l != NULL) ? _fx_sanitize_f(in_l[in_offset]) : 0.0f;
            w->in_r[w->in_count] = (in_r != NULL) ? _fx_sanitize_f(in_r[in_offset]) : w->in_l[w->in_count];
            w->in_count++;
            in_offset++;
        }

        /* 2. Sintetizar tramas WSOLA mientras haya suficientes muestras de entrada */
        while (w->out_avail + hop <= TUNNER_FX_WSOLA_BUF_LEN) {
            int32_t nom = (int32_t)llround(w->next_analysis_pos);
            if (nom < 0) nom = 0;
            uint32_t needed = (uint32_t)nom + win + (w->initialized ? tol : 0u);
            if (needed > w->in_count) {
                break;
            }

            int32_t opt = nom;
            int is_first_frame = 0;
            if (!w->initialized) {
                w->initialized = 1;
                is_first_frame = 1;
                opt = 0;
            } else {
                uint32_t analysis_advance = (uint32_t)llround((double)hop * tempo_ratio);
                if (analysis_advance == 0u) analysis_advance = 1u;
                uint32_t transient_pos = 0u;
                uint32_t transient_end = (uint32_t)nom + analysis_advance;
                if (transient_end > w->in_count) transient_end = w->in_count;

                int32_t delta;
                if (_fx_wsola_find_transient(
                        w->in_l,
                        w->in_r,
                        w->in_count,
                        (uint32_t)nom,
                        transient_end,
                        &transient_pos
                    )) {
                    /* Map the attack into the output hop's nominal time. Clamp
                     * to the existing WSOLA search tolerance to preserve the
                     * processor's bounded lookahead and callback work. */
                    double output_offset =
                        ((double)transient_pos - (double)nom) / tempo_ratio;
                    int32_t anchored_pos = (int32_t)llround((double)transient_pos - output_offset);
                    delta = anchored_pos - nom;
                    if (delta < -(int32_t)tol) delta = -(int32_t)tol;
                    if (delta > (int32_t)tol) delta = (int32_t)tol;
                } else {
                    delta = _fx_wsola_find_best_delta(
                        w->in_l,
                        w->in_r,
                        w->in_count,
                        w->ref_l,
                        w->ref_r,
                        nom
                    );
                }
                opt = nom + delta;
                if (opt < 0) opt = 0;
                if ((uint32_t)opt + win > w->in_count) {
                    opt = (int32_t)(w->in_count - win);
                }
            }

            /* Emision de hop muestras OLA hacia FIFO de salida */
            if (w->out_read_idx > 0u && w->out_avail > 0u) {
                memmove(w->out_l, w->out_l + w->out_read_idx, w->out_avail * sizeof(float));
                memmove(w->out_r, w->out_r + w->out_read_idx, w->out_avail * sizeof(float));
                w->out_read_idx = 0u;
            } else if (w->out_avail == 0u) {
                w->out_read_idx = 0u;
            }

            for (uint32_t i = 0u; i < hop; i++) {
                float sl = is_first_frame
                               ? w->in_l[i]
                               : (w->ola_l[i] + w->in_l[opt + (int32_t)i] * w->hann[i]);
                float sr = is_first_frame
                               ? w->in_r[i]
                               : (w->ola_r[i] + w->in_r[opt + (int32_t)i] * w->hann[i]);
                w->out_l[w->out_avail + i] = sl;
                w->out_r[w->out_avail + i] = sr;

                /* Guardar cola de solapamiento y referencia de continuacion natural */
                uint32_t tail_idx = (uint32_t)opt + hop + i;
                w->ola_l[i] = w->in_l[tail_idx] * w->hann[hop + i];
                w->ola_r[i] = w->in_r[tail_idx] * w->hann[hop + i];
                w->ref_l[i] = w->in_l[tail_idx];
                w->ref_r[i] = w->in_r[tail_idx];
            }
            w->out_avail += hop;
            w->next_analysis_pos += (double)hop * tempo_ratio;
            _fx_wsola_compact_input(w);
        }

        /* 3. Copiar muestras listas hacia los buffers de salida del invocador */
        uint32_t to_copy = max_out_frames - total_out;
        if (to_copy > w->out_avail) to_copy = w->out_avail;
        if (to_copy > 0u) {
            memcpy(out_l + total_out, w->out_l + w->out_read_idx, to_copy * sizeof(float));
            if (out_r != NULL) {
                memcpy(out_r + total_out, w->out_r + w->out_read_idx, to_copy * sizeof(float));
            }
            w->out_read_idx += to_copy;
            w->out_avail -= to_copy;
            total_out += to_copy;
        } else if (in_offset >= in_frames) {
            break;
        }
    }

    return total_out;
}

TUNNER_FX_EXPORT uint32_t tunner_wsola_stretch_mono(
    const float* in_samples,
    uint32_t in_frames,
    float* out_samples,
    uint32_t max_out_frames,
    double tempo_ratio,
    uint32_t sample_rate
) {
    if (in_samples == NULL || out_samples == NULL || in_frames == 0u || max_out_frames == 0u) {
        return 0u;
    }
    TunnerWsolaStretcher* w = tunner_wsola_create(sample_rate);
    if (w == NULL) return 0u;

    uint32_t written = tunner_wsola_process_stereo(
        w,
        in_samples,
        NULL,
        in_frames,
        out_samples,
        NULL,
        max_out_frames,
        tempo_ratio
    );

    /* Vaciar cola final agregando silencio de ventana */
    if (written < max_out_frames) {
        float tail_zeros[TUNNER_FX_WSOLA_WIN_SIZE + TUNNER_FX_WSOLA_TOLERANCE];
        memset(tail_zeros, 0, sizeof(tail_zeros));
        written += tunner_wsola_process_stereo(
            w,
            tail_zeros,
            NULL,
            TUNNER_FX_WSOLA_WIN_SIZE + TUNNER_FX_WSOLA_TOLERANCE,
            out_samples + written,
            NULL,
            max_out_frames - written,
            tempo_ratio
        );
    }

    tunner_wsola_destroy(w);
    return written;
}

/* ============================================================================
 * Freeverb / Schroeder Stereo Reverb (8 Combs Paralelos + 4 All-Pass en Serie)
 * ========================================================================== */

static const uint32_t kFreeverbCombTunings[TUNNER_FX_FREEVERB_NUM_COMBS] = {
    1116u, 1188u, 1277u, 1356u, 1422u, 1491u, 1557u, 1617u
};
static const uint32_t kFreeverbAllpassTunings[TUNNER_FX_FREEVERB_NUM_ALLPASS] = {
    556u, 441u, 341u, 225u
};
static const uint32_t kFreeverbStereoSpread = 23u;

TUNNER_FX_EXPORT uint32_t tunner_freeverb_get_comb_count(void) {
    return TUNNER_FX_FREEVERB_NUM_COMBS;
}

TUNNER_FX_EXPORT uint32_t tunner_freeverb_get_allpass_count(void) {
    return TUNNER_FX_FREEVERB_NUM_ALLPASS;
}

TUNNER_FX_EXPORT TunnerFreeverb* tunner_freeverb_create(uint32_t sample_rate) {
    TunnerFreeverb* rev = (TunnerFreeverb*)calloc(1, sizeof(TunnerFreeverb));
    if (rev != NULL) {
        tunner_freeverb_init(rev, sample_rate);
    }
    return rev;
}

TUNNER_FX_EXPORT void tunner_freeverb_destroy(TunnerFreeverb* rev) {
    free(rev);
}

TUNNER_FX_EXPORT void tunner_freeverb_init(
    TunnerFreeverb* rev,
    uint32_t sample_rate
) {
    if (rev == NULL) return;
    memset(rev, 0, sizeof(*rev));
    rev->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    rev->bypassed = 1u;
    rev->room_size = 0.5f;
    rev->damping = 0.5f;
    rev->wet = 0.33f;
    rev->dry = 0.8f;
    rev->width = 1.0f;
    tunner_fx_ramp_init(&rev->active_ramp, 0.0f);

    double scale = (double)rev->sample_rate / 44100.0;
    uint32_t spread = (uint32_t)llround((double)kFreeverbStereoSpread * scale);

    for (uint32_t c = 0u; c < TUNNER_FX_FREEVERB_NUM_COMBS; c++) {
        uint32_t len_l = (uint32_t)llround((double)kFreeverbCombTunings[c] * scale);
        uint32_t len_r = len_l + spread;
        if (len_l < 1u) len_l = 1u;
        if (len_r < 1u) len_r = 1u;
        if (len_l >= TUNNER_FX_FREEVERB_MAX_COMB_LEN) len_l = TUNNER_FX_FREEVERB_MAX_COMB_LEN - 1u;
        if (len_r >= TUNNER_FX_FREEVERB_MAX_COMB_LEN) len_r = TUNNER_FX_FREEVERB_MAX_COMB_LEN - 1u;
        rev->comb_len_l[c] = len_l;
        rev->comb_len_r[c] = len_r;
    }

    for (uint32_t a = 0u; a < TUNNER_FX_FREEVERB_NUM_ALLPASS; a++) {
        uint32_t len_l = (uint32_t)llround((double)kFreeverbAllpassTunings[a] * scale);
        uint32_t len_r = len_l + spread;
        if (len_l < 1u) len_l = 1u;
        if (len_r < 1u) len_r = 1u;
        if (len_l >= TUNNER_FX_FREEVERB_MAX_ALLPASS_LEN) len_l = TUNNER_FX_FREEVERB_MAX_ALLPASS_LEN - 1u;
        if (len_r >= TUNNER_FX_FREEVERB_MAX_ALLPASS_LEN) len_r = TUNNER_FX_FREEVERB_MAX_ALLPASS_LEN - 1u;
        rev->ap_len_l[a] = len_l;
        rev->ap_len_r[a] = len_r;
    }
}

TUNNER_FX_EXPORT void tunner_freeverb_set_params(
    TunnerFreeverb* rev,
    float room_size,
    float damping,
    float wet,
    float dry,
    float width,
    uint32_t bypassed,
    float ramp_ms
) {
    if (rev == NULL) return;
    rev->room_size = _fx_clamp_f(room_size, 0.0f, 1.0f);
    rev->damping = _fx_clamp_f(damping, 0.0f, 1.0f);
    rev->wet = _fx_clamp_f(wet, 0.0f, 1.0f);
    rev->dry = _fx_clamp_f(dry, 0.0f, 1.0f);
    rev->width = _fx_clamp_f(width, 0.0f, 1.0f);
    rev->bypassed = bypassed ? 1u : 0u;
    tunner_fx_ramp_set(
        &rev->active_ramp,
        rev->bypassed ? 0.0f : 1.0f,
        ramp_ms,
        rev->sample_rate
    );
}

TUNNER_FX_EXPORT void tunner_freeverb_process_stereo(
    TunnerFreeverb* rev,
    const float* in_l,
    const float* in_r,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    if (rev == NULL || in_l == NULL || in_r == NULL || out_l == NULL || out_r == NULL) {
        return;
    }
    if (rev->active_ramp.current <= 0.0f && rev->active_ramp.remaining == 0u && rev->bypassed) {
        if (out_l != in_l) memcpy(out_l, in_l, frames * sizeof(float));
        if (out_r != in_r) memcpy(out_r, in_r, frames * sizeof(float));
        return;
    }

    float fb = rev->room_size * 0.28f + 0.70f;
    float damp = rev->damping * 0.40f;
    float damp1 = 1.0f - damp;
    float wet1 = rev->wet * ((rev->width * 0.5f) + 0.5f);
    float wet2 = rev->wet * ((1.0f - rev->width) * 0.5f);
    float dry = rev->dry;
    const float ap_fb = 0.5f;

    for (uint32_t i = 0u; i < frames; i++) {
        float dry_l = _fx_sanitize_f(in_l[i]);
        float dry_r = _fx_sanitize_f(in_r[i]);
        float mono_in = (dry_l + dry_r) * 0.5f;

        float acc_l = 0.0f;
        float acc_r = 0.0f;

        for (uint32_t c = 0u; c < TUNNER_FX_FREEVERB_NUM_COMBS; c++) {
            uint32_t idx_l = rev->comb_idx_l[c];
            float y_l = rev->comb_buf_l[c][idx_l];
            rev->comb_store_l[c] = (y_l * damp1) + (rev->comb_store_l[c] * damp);
            rev->comb_buf_l[c][idx_l] = mono_in + (rev->comb_store_l[c] * fb);
            idx_l++;
            if (idx_l >= rev->comb_len_l[c]) idx_l = 0u;
            rev->comb_idx_l[c] = idx_l;
            acc_l += y_l;

            uint32_t idx_r = rev->comb_idx_r[c];
            float y_r = rev->comb_buf_r[c][idx_r];
            rev->comb_store_r[c] = (y_r * damp1) + (rev->comb_store_r[c] * damp);
            rev->comb_buf_r[c][idx_r] = mono_in + (rev->comb_store_r[c] * fb);
            idx_r++;
            if (idx_r >= rev->comb_len_r[c]) idx_r = 0u;
            rev->comb_idx_r[c] = idx_r;
            acc_r += y_r;
        }

        /* Normalizacion 1/8 para 8 filtros peine paralelos */
        acc_l *= 0.125f;
        acc_r *= 0.125f;

        for (uint32_t a = 0u; a < TUNNER_FX_FREEVERB_NUM_ALLPASS; a++) {
            uint32_t idx_l = rev->ap_idx_l[a];
            float buf_out_l = rev->ap_buf_l[a][idx_l];
            float v_l = acc_l + (buf_out_l * ap_fb);
            acc_l = -ap_fb * v_l + buf_out_l;
            rev->ap_buf_l[a][idx_l] = v_l;
            idx_l++;
            if (idx_l >= rev->ap_len_l[a]) idx_l = 0u;
            rev->ap_idx_l[a] = idx_l;

            uint32_t idx_r = rev->ap_idx_r[a];
            float buf_out_r = rev->ap_buf_r[a][idx_r];
            float v_r = acc_r + (buf_out_r * ap_fb);
            acc_r = -ap_fb * v_r + buf_out_r;
            rev->ap_buf_r[a][idx_r] = v_r;
            idx_r++;
            if (idx_r >= rev->ap_len_r[a]) idx_r = 0u;
            rev->ap_idx_r[a] = idx_r;
        }

        float proc_l = (dry_l * dry) + (acc_l * wet1) + (acc_r * wet2);
        float proc_r = (dry_r * dry) + (acc_r * wet1) + (acc_l * wet2);
        float mix = tunner_fx_ramp_next(&rev->active_ramp);

        out_l[i] = dry_l * (1.0f - mix) + proc_l * mix;
        out_r[i] = dry_r * (1.0f - mix) + proc_r * mix;
    }
}

/* ============================================================================
 * FFT Cooley-Tukey Radix-2 y Convolucion Particionada O(N log M)
 * ========================================================================== */

TUNNER_FX_EXPORT void tunner_fft_radix2(
    float* re,
    float* im,
    uint32_t n,
    int32_t inverse
) {
    if (re == NULL || im == NULL || n < 2u || (n & (n - 1u)) != 0u) return;

    /* Permutacion bit-reversal */
    uint32_t j = 0u;
    for (uint32_t i = 1u; i < n; i++) {
        uint32_t bit = n >> 1;
        while (j & bit) {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if (i < j) {
            float tr = re[i];
            float ti = im[i];
            re[i] = re[j];
            im[i] = im[j];
            re[j] = tr;
            im[j] = ti;
        }
    }

    double sign = inverse ? 1.0 : -1.0;
    for (uint32_t len = 2u; len <= n; len <<= 1) {
        uint32_t half = len >> 1;
        double ang = sign * TUNNER_FX_TWO_PI_D / (double)len;
        double wlen_re = cos(ang);
        double wlen_im = sin(ang);
        for (uint32_t i = 0u; i < n; i += len) {
            double w_re = 1.0;
            double w_im = 0.0;
            for (uint32_t k = 0u; k < half; k++) {
                uint32_t u = i + k;
                uint32_t v = u + half;
                double rv = (double)re[v];
                double iv = (double)im[v];
                double t_re = rv * w_re - iv * w_im;
                double t_im = rv * w_im + iv * w_re;
                re[v] = (float)((double)re[u] - t_re);
                im[v] = (float)((double)im[u] - t_im);
                re[u] = (float)((double)re[u] + t_re);
                im[u] = (float)((double)im[u] + t_im);

                double next_w_re = w_re * wlen_re - w_im * wlen_im;
                w_im = w_re * wlen_im + w_im * wlen_re;
                w_re = next_w_re;
            }
        }
    }

    if (inverse) {
        float inv_n = 1.0f / (float)n;
        for (uint32_t i = 0u; i < n; i++) {
            re[i] *= inv_n;
            im[i] *= inv_n;
        }
    }
}

struct TunnerFftConvolver {
    uint32_t partition_size;
    uint32_t fft_size;
    uint32_t num_partitions;
    uint32_t fdl_pos;
    uint32_t accum_pos;
    uint32_t bypassed;
    TunnerFxRamp active_ramp;
    float* ir_re;
    float* ir_im;
    float* fdl_re;
    float* fdl_im;
    float* in_accum;
    float* ola_buf;
    float* out_fifo;
    float* work_re;
    float* work_im;
    float* acc_re;
    float* acc_im;
};

static uint32_t _fx_next_pow2(uint32_t v, uint32_t min_pow2) {
    uint32_t p = min_pow2;
    while (p < v) {
        p <<= 1;
    }
    return p;
}

TUNNER_FX_EXPORT TunnerFftConvolver* tunner_fft_convolver_create(
    const float* ir,
    uint32_t ir_len,
    uint32_t partition_size
) {
    if (ir == NULL || ir_len == 0u) return NULL;
    uint32_t b = (partition_size == 0u) ? 256u : _fx_next_pow2(partition_size, 32u);
    uint32_t fft_n = b * 2u;
    uint32_t num_p = (ir_len + b - 1u) / b;

    TunnerFftConvolver* c = (TunnerFftConvolver*)calloc(1, sizeof(TunnerFftConvolver));
    if (c == NULL) return NULL;

    c->partition_size = b;
    c->fft_size = fft_n;
    c->num_partitions = num_p;
    c->bypassed = 0u;
    tunner_fx_ramp_init(&c->active_ramp, 1.0f);

    size_t spec_count = (size_t)num_p * (size_t)fft_n;
    c->ir_re = (float*)calloc(spec_count, sizeof(float));
    c->ir_im = (float*)calloc(spec_count, sizeof(float));
    c->fdl_re = (float*)calloc(spec_count, sizeof(float));
    c->fdl_im = (float*)calloc(spec_count, sizeof(float));
    c->in_accum = (float*)calloc(b, sizeof(float));
    c->ola_buf = (float*)calloc(b, sizeof(float));
    c->out_fifo = (float*)calloc(b, sizeof(float));
    c->work_re = (float*)calloc(fft_n, sizeof(float));
    c->work_im = (float*)calloc(fft_n, sizeof(float));
    c->acc_re = (float*)calloc(fft_n, sizeof(float));
    c->acc_im = (float*)calloc(fft_n, sizeof(float));

    if (!c->ir_re || !c->ir_im || !c->fdl_re || !c->fdl_im ||
        !c->in_accum || !c->ola_buf || !c->out_fifo ||
        !c->work_re || !c->work_im || !c->acc_re || !c->acc_im) {
        tunner_fft_convolver_destroy(c);
        return NULL;
    }

    for (uint32_t p = 0u; p < num_p; p++) {
        float* h_re = c->ir_re + (size_t)p * fft_n;
        float* h_im = c->ir_im + (size_t)p * fft_n;
        uint32_t offset = p * b;
        uint32_t copy_len = ir_len - offset;
        if (copy_len > b) copy_len = b;
        for (uint32_t k = 0u; k < copy_len; k++) {
            h_re[k] = _fx_sanitize_f(ir[offset + k]);
        }
        tunner_fft_radix2(h_re, h_im, fft_n, 0);
    }

    return c;
}

TUNNER_FX_EXPORT void tunner_fft_convolver_destroy(TunnerFftConvolver* conv) {
    if (conv == NULL) return;
    free(conv->ir_re);
    free(conv->ir_im);
    free(conv->fdl_re);
    free(conv->fdl_im);
    free(conv->in_accum);
    free(conv->ola_buf);
    free(conv->out_fifo);
    free(conv->work_re);
    free(conv->work_im);
    free(conv->acc_re);
    free(conv->acc_im);
    free(conv);
}

TUNNER_FX_EXPORT void tunner_fft_convolver_set_bypass(
    TunnerFftConvolver* conv,
    uint32_t bypassed,
    float ramp_ms,
    uint32_t sample_rate
) {
    if (conv == NULL) return;
    conv->bypassed = bypassed ? 1u : 0u;
    tunner_fx_ramp_set(
        &conv->active_ramp,
        conv->bypassed ? 0.0f : 1.0f,
        ramp_ms,
        sample_rate
    );
}

static void _fx_convolver_step_block(TunnerFftConvolver* c) {
    if (c == NULL) return;
    uint32_t b = c->partition_size;
    uint32_t fft_n = c->fft_size;
    uint32_t num_p = c->num_partitions;
    if (b == 0u || fft_n == 0u || num_p == 0u) return;

    memset(c->work_re, 0, fft_n * sizeof(float));
    memset(c->work_im, 0, fft_n * sizeof(float));
    memcpy(c->work_re, c->in_accum, b * sizeof(float));
    tunner_fft_radix2(c->work_re, c->work_im, fft_n, 0);

    float* slot_re = c->fdl_re + (size_t)c->fdl_pos * fft_n;
    float* slot_im = c->fdl_im + (size_t)c->fdl_pos * fft_n;
    memcpy(slot_re, c->work_re, fft_n * sizeof(float));
    memcpy(slot_im, c->work_im, fft_n * sizeof(float));

    memset(c->acc_re, 0, fft_n * sizeof(float));
    memset(c->acc_im, 0, fft_n * sizeof(float));

    for (uint32_t p = 0u; p < num_p; p++) {
        uint32_t fdl_idx = (c->fdl_pos + num_p - p) % num_p;
        const float* x_re = c->fdl_re + (size_t)fdl_idx * fft_n;
        const float* x_im = c->fdl_im + (size_t)fdl_idx * fft_n;
        const float* h_re = c->ir_re + (size_t)p * fft_n;
        const float* h_im = c->ir_im + (size_t)p * fft_n;

        for (uint32_t k = 0u; k < fft_n; k++) {
            float xr = x_re[k];
            float xi = x_im[k];
            float hr = h_re[k];
            float hi = h_im[k];
            c->acc_re[k] += (xr * hr) - (xi * hi);
            c->acc_im[k] += (xr * hi) + (xi * hr);
        }
    }

    tunner_fft_radix2(c->acc_re, c->acc_im, fft_n, 1);

    for (uint32_t k = 0u; k < b; k++) {
        c->out_fifo[k] = c->acc_re[k] + c->ola_buf[k];
        c->ola_buf[k] = c->acc_re[b + k];
    }

    c->fdl_pos = (c->fdl_pos + 1u) % num_p;
}

TUNNER_FX_EXPORT void tunner_fft_convolver_process(
    TunnerFftConvolver* conv,
    const float* in_samples,
    float* out_samples,
    uint32_t frames
) {
    if (conv == NULL || in_samples == NULL || out_samples == NULL) return;
    uint32_t b = conv->partition_size;

    for (uint32_t i = 0u; i < frames; i++) {
        float dry = _fx_sanitize_f(in_samples[i]);
        conv->in_accum[conv->accum_pos] = dry;
        float wet = conv->out_fifo[conv->accum_pos];
        conv->accum_pos++;

        if (conv->accum_pos >= b) {
            _fx_convolver_step_block(conv);
            conv->accum_pos = 0u;
        }

        float mix = tunner_fx_ramp_next(&conv->active_ramp);
        out_samples[i] = dry * (1.0f - mix) + wet * mix;
    }
}

TUNNER_FX_EXPORT uint32_t tunner_fft_convolve_mono(
    const float* signal,
    uint32_t signal_len,
    const float* ir,
    uint32_t ir_len,
    float* out_samples,
    uint32_t max_out_len
) {
    if (signal == NULL || ir == NULL || out_samples == NULL ||
        signal_len == 0u || ir_len == 0u || max_out_len == 0u) {
        return 0u;
    }

    uint32_t total_out = signal_len + ir_len - 1u;
    uint32_t out_limit = (max_out_len < total_out) ? max_out_len : total_out;
    memset(out_samples, 0, out_limit * sizeof(float));

    uint32_t b = (ir_len < 1024u) ? _fx_next_pow2(ir_len, 64u) : 1024u;
    if (signal_len < b && ir_len < b) {
        b = _fx_next_pow2((signal_len > ir_len) ? signal_len : ir_len, 32u);
    }
    uint32_t fft_n = b * 2u;
    uint32_t num_p = (ir_len + b - 1u) / b;
    uint32_t num_x = (signal_len + b - 1u) / b;

    float* h_re = (float*)calloc((size_t)num_p * fft_n, sizeof(float));
    float* h_im = (float*)calloc((size_t)num_p * fft_n, sizeof(float));
    float* x_re = (float*)calloc(fft_n, sizeof(float));
    float* x_im = (float*)calloc(fft_n, sizeof(float));
    float* y_re = (float*)calloc(fft_n, sizeof(float));
    float* y_im = (float*)calloc(fft_n, sizeof(float));

    if (!h_re || !h_im || !x_re || !x_im || !y_re || !y_im) {
        free(h_re);
        free(h_im);
        free(x_re);
        free(x_im);
        free(y_re);
        free(y_im);
        return 0u;
    }

    for (uint32_t p = 0u; p < num_p; p++) {
        float* hr = h_re + (size_t)p * fft_n;
        float* hi = h_im + (size_t)p * fft_n;
        uint32_t off = p * b;
        uint32_t len = ir_len - off;
        if (len > b) len = b;
        for (uint32_t k = 0u; k < len; k++) {
            hr[k] = _fx_sanitize_f(ir[off + k]);
        }
        tunner_fft_radix2(hr, hi, fft_n, 0);
    }

    for (uint32_t bx = 0u; bx < num_x; bx++) {
        memset(x_re, 0, fft_n * sizeof(float));
        memset(x_im, 0, fft_n * sizeof(float));
        uint32_t x_off = bx * b;
        uint32_t x_len = signal_len - x_off;
        if (x_len > b) x_len = b;
        for (uint32_t k = 0u; k < x_len; k++) {
            x_re[k] = _fx_sanitize_f(signal[x_off + k]);
        }
        tunner_fft_radix2(x_re, x_im, fft_n, 0);

        for (uint32_t p = 0u; p < num_p; p++) {
            const float* hr = h_re + (size_t)p * fft_n;
            const float* hi = h_im + (size_t)p * fft_n;
            for (uint32_t k = 0u; k < fft_n; k++) {
                float xr = x_re[k];
                float xi = x_im[k];
                y_re[k] = (xr * hr[k]) - (xi * hi[k]);
                y_im[k] = (xr * hi[k]) + (xi * hr[k]);
            }
            tunner_fft_radix2(y_re, y_im, fft_n, 1);

            uint32_t dest_base = (bx + p) * b;
            for (uint32_t k = 0u; k < fft_n; k++) {
                uint32_t dest_i = dest_base + k;
                if (dest_i >= out_limit) break;
                out_samples[dest_i] += y_re[k];
            }
        }
    }

    free(h_re);
    free(h_im);
    free(x_re);
    free(x_im);
    free(y_re);
    free(y_im);
    return out_limit;
}
