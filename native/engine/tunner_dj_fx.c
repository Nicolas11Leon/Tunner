#include "tunner_dj_fx_internal.h"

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

TUNNER_FX_EXPORT void tunner_fx_ramp_init(TunnerFxRamp* r, float value) {
    if (r == NULL) return;
    float clean = tunner_fx_sanitize_f(value);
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
    float cl = tunner_fx_sanitize_f(xl);
    float cr = tunner_fx_sanitize_f(xr);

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
    float g = tunner_fx_clamp_f(gain_linear, 0.0f, 2.0f);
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
        float dry_l = tunner_fx_sanitize_f(left[i]);
        float dry_r = tunner_fx_sanitize_f(right[i]);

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
    float p = tunner_fx_clamp_f(position, -1.0f, 1.0f);
    f->position = p;
    f->bypassed = bypassed ? 1u : 0u;

    if (f->bypassed || fabsf(p) <= 0.001f) {
        tunner_fx_ramp_set(&f->wet_ramp, 0.0f, ramp_ms, f->sample_rate);
        return;
    }

    if (p < 0.0f) {
        float fc = tunner_fx_clamp_f(20000.0f * powf(10.0f, 2.52f * p), 60.0f, 20000.0f);
        tunner_biquad_set_params(&f->biquad, TUNNER_BIQUAD_LOWPASS, fc, 1.0f, 0.0f, f->sample_rate);
    } else {
        float fc = tunner_fx_clamp_f(20.0f * powf(10.0f, 2.78f * p), 20.0f, 12000.0f);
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
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);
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
    d->tap.fade_frames = tunner_fx_delay_fade_frames(sample_rate);
    d->feedback = tunner_fx_clamp_f(feedback, 0.0f, 0.85f);
    float target_wet = d->active ? tunner_fx_clamp_f(dry_wet, 0.0f, 1.0f) : 0.0f;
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
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);
        float del_l;
        float del_r;
        tunner_fx_delay_tap_read(&d->tap, delay, d->wet_ramp.current > 0.0f,
                                 d->buf_l, d->buf_r, d->write_idx,
                                 TUNNER_FX_DELAY_MASK, &del_l, &del_r);
        d->buf_l[d->write_idx] = dl + del_l * fb;
        d->buf_r[d->write_idx] = dr + del_r * fb;
        d->write_idx = (d->write_idx + 1u) & TUNNER_FX_DELAY_MASK;

        float wet = tunner_fx_ramp_next(&d->wet_ramp);
        left[i] = dl * (1.0f - wet) + del_l * wet;
        right[i] = dr * (1.0f - wet) + del_r * wet;
    }
}
