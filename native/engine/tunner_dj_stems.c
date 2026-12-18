#include "tunner_dj_fx_internal.h"

#include <math.h>
#include <string.h>

static inline void _stems_biquad_step(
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

static inline void _stems_lr4_split(
    TunnerBiquad* lp_a,
    TunnerBiquad* lp_b,
    TunnerBiquad* hp_a,
    TunnerBiquad* hp_b,
    float in_l,
    float in_r,
    float* low_l,
    float* low_r,
    float* high_l,
    float* high_r
) {
    float t_l, t_r;
    _stems_biquad_step(lp_a, in_l, in_r, &t_l, &t_r);
    _stems_biquad_step(lp_b, t_l, t_r, low_l, low_r);
    _stems_biquad_step(hp_a, in_l, in_r, &t_l, &t_r);
    _stems_biquad_step(hp_b, t_l, t_r, high_l, high_r);
}

static void _stems_configure_lr4(
    TunnerBiquad* lp_a,
    TunnerBiquad* lp_b,
    TunnerBiquad* hp_a,
    TunnerBiquad* hp_b,
    float freq_hz,
    uint32_t sample_rate
) {
    tunner_biquad_init(lp_a);
    tunner_biquad_init(lp_b);
    tunner_biquad_init(hp_a);
    tunner_biquad_init(hp_b);
    tunner_biquad_set_params(
        lp_a, TUNNER_BIQUAD_LOWPASS, freq_hz, TUNNER_FX_BUTTERWORTH_Q, 0.0f, sample_rate
    );
    tunner_biquad_set_params(
        lp_b, TUNNER_BIQUAD_LOWPASS, freq_hz, TUNNER_FX_BUTTERWORTH_Q, 0.0f, sample_rate
    );
    tunner_biquad_set_params(
        hp_a, TUNNER_BIQUAD_HIGHPASS, freq_hz, TUNNER_FX_BUTTERWORTH_Q, 0.0f, sample_rate
    );
    tunner_biquad_set_params(
        hp_b, TUNNER_BIQUAD_HIGHPASS, freq_hz, TUNNER_FX_BUTTERWORTH_Q, 0.0f, sample_rate
    );
}

TUNNER_FX_EXPORT void tunner_dj_stems_init(
    TunnerDjStemsIsolator* stems,
    uint32_t sample_rate
) {
    if (stems == NULL) return;
    memset(stems, 0, sizeof(*stems));
    stems->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    stems->bypassed = 0u;
    stems->target_vocals = 1.0f;
    stems->target_drums = 1.0f;
    stems->target_bass = 1.0f;
    stems->target_other = 1.0f;

    tunner_fx_ramp_init(&stems->vocals_ramp, 1.0f);
    tunner_fx_ramp_init(&stems->drums_ramp, 1.0f);
    tunner_fx_ramp_init(&stems->bass_ramp, 1.0f);
    tunner_fx_ramp_init(&stems->other_ramp, 1.0f);
    tunner_fx_ramp_init(&stems->active_ramp, 0.0f);

    _stems_configure_lr4(
        &stems->sub_lp_a, &stems->sub_lp_b,
        &stems->sub_hp_a, &stems->sub_hp_b,
        TUNNER_FX_STEM_SUB_HZ, stems->sample_rate
    );
    _stems_configure_lr4(
        &stems->lowmid_lp_a, &stems->lowmid_lp_b,
        &stems->lowmid_hp_a, &stems->lowmid_hp_b,
        TUNNER_FX_STEM_LOWMID_HZ, stems->sample_rate
    );
    _stems_configure_lr4(
        &stems->high_lp_a, &stems->high_lp_b,
        &stems->high_hp_a, &stems->high_hp_b,
        TUNNER_FX_STEM_HIGH_HZ, stems->sample_rate
    );

    tunner_biquad_init(&stems->ap_sub_to_lowmid);
    tunner_biquad_init(&stems->ap_sub_to_high);
    tunner_biquad_init(&stems->ap_lowmid_to_high);
    tunner_biquad_set_params(
        &stems->ap_sub_to_lowmid, TUNNER_BIQUAD_ALLPASS,
        TUNNER_FX_STEM_LOWMID_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, stems->sample_rate
    );
    tunner_biquad_set_params(
        &stems->ap_sub_to_high, TUNNER_BIQUAD_ALLPASS,
        TUNNER_FX_STEM_HIGH_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, stems->sample_rate
    );
    tunner_biquad_set_params(
        &stems->ap_lowmid_to_high, TUNNER_BIQUAD_ALLPASS,
        TUNNER_FX_STEM_HIGH_HZ, TUNNER_FX_BUTTERWORTH_Q, 0.0f, stems->sample_rate
    );
}

TUNNER_FX_EXPORT void tunner_dj_stems_set_gains(
    TunnerDjStemsIsolator* stems,
    float vocals,
    float drums,
    float bass,
    float other,
    float ramp_ms
) {
    if (stems == NULL) return;
    float gv = tunner_fx_clamp_f(vocals, 0.0f, 1.0f);
    float gd = tunner_fx_clamp_f(drums, 0.0f, 1.0f);
    float gb = tunner_fx_clamp_f(bass, 0.0f, 1.0f);
    float go = tunner_fx_clamp_f(other, 0.0f, 1.0f);

    stems->target_vocals = gv;
    stems->target_drums = gd;
    stems->target_bass = gb;
    stems->target_other = go;

    tunner_fx_ramp_set(&stems->vocals_ramp, gv, ramp_ms, stems->sample_rate);
    tunner_fx_ramp_set(&stems->drums_ramp, gd, ramp_ms, stems->sample_rate);
    tunner_fx_ramp_set(&stems->bass_ramp, gb, ramp_ms, stems->sample_rate);
    tunner_fx_ramp_set(&stems->other_ramp, go, ramp_ms, stems->sample_rate);

    if (!stems->bypassed) {
        int any_active = fabsf(gv - 1.0f) > 0.001f ||
                         fabsf(gd - 1.0f) > 0.001f ||
                         fabsf(gb - 1.0f) > 0.001f ||
                         fabsf(go - 1.0f) > 0.001f;
        tunner_fx_ramp_set(
            &stems->active_ramp,
            any_active ? 1.0f : 0.0f,
            ramp_ms,
            stems->sample_rate
        );
    }
}

TUNNER_FX_EXPORT void tunner_dj_stems_set_bypass(
    TunnerDjStemsIsolator* stems,
    uint32_t bypassed,
    float ramp_ms
) {
    if (stems == NULL) return;
    stems->bypassed = bypassed ? 1u : 0u;
    tunner_fx_ramp_set(
        &stems->active_ramp,
        stems->bypassed ? 0.0f : 1.0f,
        ramp_ms,
        stems->sample_rate
    );
}

TUNNER_FX_EXPORT void tunner_dj_stems_process_stereo(
    TunnerDjStemsIsolator* stems,
    float* left,
    float* right,
    uint32_t frames
) {
    if (stems == NULL || left == NULL || right == NULL || frames == 0u) return;

    float sr = (stems->sample_rate > 0u) ? (float)stems->sample_rate : 48000.0f;
    float dt = 1.0f / sr;
    float a_fast_att = tunner_fx_clamp_f(dt / (0.0010f + dt), 0.0001f, 1.0f);
    float a_fast_rel = tunner_fx_clamp_f(dt / (0.0250f + dt), 0.0001f, 1.0f);
    float a_slow_att = tunner_fx_clamp_f(dt / (0.0150f + dt), 0.0001f, 1.0f);
    float a_slow_rel = tunner_fx_clamp_f(dt / (0.1000f + dt), 0.0001f, 1.0f);
    float a_mask = tunner_fx_clamp_f(dt / (0.0030f + dt), 0.0001f, 1.0f);
    float a_ms = tunner_fx_clamp_f(dt / (0.0150f + dt), 0.0001f, 1.0f);

    for (uint32_t i = 0u; i < frames; i++) {
        float dry_l = tunner_fx_sanitize_f(left[i]);
        float dry_r = tunner_fx_sanitize_f(right[i]);

        /* 4-Band LR4 Crossover (siempre activo para estado de fase continuo) */
        float sub_raw_l, sub_raw_r, above_sub_l, above_sub_r;
        _stems_lr4_split(
            &stems->sub_lp_a, &stems->sub_lp_b,
            &stems->sub_hp_a, &stems->sub_hp_b,
            dry_l, dry_r, &sub_raw_l, &sub_raw_r, &above_sub_l, &above_sub_r
        );

        float b0_l, b0_r;
        _stems_biquad_step(&stems->ap_sub_to_lowmid, sub_raw_l, sub_raw_r, &b0_l, &b0_r);
        _stems_biquad_step(&stems->ap_sub_to_high, b0_l, b0_r, &b0_l, &b0_r);

        float lowmid_raw_l, lowmid_raw_r, above_lowmid_l, above_lowmid_r;
        _stems_lr4_split(
            &stems->lowmid_lp_a, &stems->lowmid_lp_b,
            &stems->lowmid_hp_a, &stems->lowmid_hp_b,
            above_sub_l, above_sub_r, &lowmid_raw_l, &lowmid_raw_r,
            &above_lowmid_l, &above_lowmid_r
        );

        float b1_l, b1_r;
        _stems_biquad_step(&stems->ap_lowmid_to_high, lowmid_raw_l, lowmid_raw_r, &b1_l, &b1_r);

        float b2_l, b2_r, b3_l, b3_r;
        _stems_lr4_split(
            &stems->high_lp_a, &stems->high_lp_b,
            &stems->high_hp_a, &stems->high_hp_b,
            above_lowmid_l, above_lowmid_r, &b2_l, &b2_r, &b3_l, &b3_r
        );

        /* Deteccion de transitorios percusivos */
        float abs_perc = 0.5f * (fabsf(b1_l + b2_l) + fabsf(b1_r + b2_r));
        stems->fast_env += (abs_perc > stems->fast_env ? a_fast_att : a_fast_rel) *
                           (abs_perc - stems->fast_env);
        stems->slow_env += (abs_perc > stems->slow_env ? a_slow_att : a_slow_rel) *
                           (abs_perc - stems->slow_env);
        float raw_trans = 0.0f;
        if (stems->fast_env > 1e-6f) {
            float diff = stems->fast_env - 1.35f * stems->slow_env;
            if (diff < 0.0f) diff = 0.0f;
            raw_trans = tunner_fx_clamp_f((diff / stems->fast_env) * 2.0f, 0.0f, 1.0f);
        }
        stems->transient_mask += a_mask * (raw_trans - stems->transient_mask);

        float abs_sub = 0.5f * (fabsf(b0_l) + fabsf(b0_r));
        stems->fast_sub_env += (abs_sub > stems->fast_sub_env ? a_fast_att : a_fast_rel) *
                               (abs_sub - stems->fast_sub_env);
        stems->slow_sub_env += (abs_sub > stems->slow_sub_env ? a_slow_att : a_slow_rel) *
                               (abs_sub - stems->slow_sub_env);
        float raw_sub_trans = 0.0f;
        if (stems->fast_sub_env > 1e-6f) {
            float diff = stems->fast_sub_env - 1.35f * stems->slow_sub_env;
            if (diff < 0.0f) diff = 0.0f;
            raw_sub_trans = tunner_fx_clamp_f((diff / stems->fast_sub_env) * 2.0f, 0.0f, 1.0f);
        }
        stems->sub_transient_mask += a_mask * (raw_sub_trans - stems->sub_transient_mask);

        float abs_high = 0.5f * (fabsf(b3_l) + fabsf(b3_r));
        stems->fast_high_env += (abs_high > stems->fast_high_env ? a_fast_att : a_fast_rel) *
                                (abs_high - stems->fast_high_env);
        stems->slow_high_env += (abs_high > stems->slow_high_env ? a_slow_att : a_slow_rel) *
                                (abs_high - stems->slow_high_env);
        float raw_high_trans = 0.0f;
        if (stems->fast_high_env > 1e-6f) {
            float diff = stems->fast_high_env - 1.35f * stems->slow_high_env;
            if (diff < 0.0f) diff = 0.0f;
            raw_high_trans = tunner_fx_clamp_f((diff / stems->fast_high_env) * 2.0f, 0.0f, 1.0f);
        }
        stems->high_transient_mask += a_mask * (raw_high_trans - stems->high_transient_mask);

        /* Enfoque Mid-Side en banda vocal sostenida (340 - 4200 Hz) */
        float sus_weight = 1.0f - stems->transient_mask;
        float sus2_l = b2_l * sus_weight;
        float sus2_r = b2_r * sus_weight;
        float mid2 = 0.5f * (sus2_l + sus2_r);
        float side2 = 0.5f * (sus2_l - sus2_r);
        stems->mid_env += a_ms * (fabsf(mid2) - stems->mid_env);
        stems->side_env += a_ms * (fabsf(side2) - stems->side_env);

        float gv = tunner_fx_ramp_next(&stems->vocals_ramp);
        float gd = tunner_fx_ramp_next(&stems->drums_ramp);
        float gb = tunner_fx_ramp_next(&stems->bass_ramp);
        float go = tunner_fx_ramp_next(&stems->other_ramp);
        float mix = tunner_fx_ramp_next(&stems->active_ramp);

        if (mix <= 0.0f && stems->active_ramp.remaining == 0u) {
            left[i] = dry_l;
            right[i] = dry_r;
            continue;
        }

        float center_dom = tunner_fx_clamp_f(
            stems->mid_env / (stems->mid_env + 1.5f * stems->side_env + 1e-6f),
            0.0f,
            1.0f
        );
        float sub_kick_frac = 0.35f * stems->sub_transient_mask;
        float high_drum_frac = tunner_fx_clamp_f(
            0.25f + 0.75f * stems->high_transient_mask, 0.0f, 1.0f
        );
        float high_sus_frac = 1.0f - high_drum_frac;

        float vocal2 = mid2 * center_dom;
        float other2_l = mid2 * (1.0f - center_dom) + side2;
        float other2_r = mid2 * (1.0f - center_dom) - side2;

        float bass_l = b0_l * (1.0f - sub_kick_frac) + (b1_l * sus_weight * 0.20f);
        float bass_r = b0_r * (1.0f - sub_kick_frac) + (b1_r * sus_weight * 0.20f);

        float drums_l = (b0_l * sub_kick_frac) + (b1_l * stems->transient_mask) +
                        (b2_l * stems->transient_mask) + (b3_l * high_drum_frac);
        float drums_r = (b0_r * sub_kick_frac) + (b1_r * stems->transient_mask) +
                        (b2_r * stems->transient_mask) + (b3_r * high_drum_frac);

        float vocals_l = vocal2 + (b3_l * high_sus_frac * 0.20f * center_dom);
        float vocals_r = vocal2 + (b3_r * high_sus_frac * 0.20f * center_dom);

        float other_l = (b1_l * sus_weight * 0.80f) + other2_l +
                        (b3_l * high_sus_frac * (1.0f - 0.20f * center_dom));
        float other_r = (b1_r * sus_weight * 0.80f) + other2_r +
                        (b3_r * high_sus_frac * (1.0f - 0.20f * center_dom));

        float wet_l = (bass_l * gb) + (drums_l * gd) + (vocals_l * gv) + (other_l * go);
        float wet_r = (bass_r * gb) + (drums_r * gd) + (vocals_r * gv) + (other_r * go);

        left[i] = dry_l * (1.0f - mix) + wet_l * mix;
        right[i] = dry_r * (1.0f - mix) + wet_r * mix;
    }
}
