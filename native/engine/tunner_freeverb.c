#include "tunner_dj_fx_internal.h"
#include <stdlib.h>
#include <string.h>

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
    rev->room_size = tunner_fx_clamp_f(room_size, 0.0f, 1.0f);
    rev->damping = tunner_fx_clamp_f(damping, 0.0f, 1.0f);
    rev->wet = tunner_fx_clamp_f(wet, 0.0f, 1.0f);
    rev->dry = tunner_fx_clamp_f(dry, 0.0f, 1.0f);
    rev->width = tunner_fx_clamp_f(width, 0.0f, 1.0f);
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
        float dry_l = tunner_fx_sanitize_f(in_l[i]);
        float dry_r = tunner_fx_sanitize_f(in_r[i]);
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

