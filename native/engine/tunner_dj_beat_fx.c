#include "tunner_dj_beat_fx.h"
#include "tunner_dj_fx_internal.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

static float _beat_fx_read_frac(const float* buf, double pos) {
    int64_t idx0 = (int64_t)floor(pos);
    double frac = pos - (double)idx0;
    uint32_t i0 = (uint32_t)idx0 & TUNNER_BEAT_FX_DELAY_MASK;
    uint32_t i1 = (i0 + 1u) & TUNNER_BEAT_FX_DELAY_MASK;
    return buf[i0] + (float)frac * (buf[i1] - buf[i0]);
}

static void _beat_fx_reset_states(TunnerDjBeatFx* fx) {
    fx->echo_lp_l = 0.0f;
    fx->echo_lp_r = 0.0f;
    fx->echo_tap.current = 0u;
    fx->lfo_phase = 0.0;
    fx->phaser_fb_l = 0.0f;
    fx->phaser_fb_r = 0.0f;
    memset(fx->phaser_z_l, 0, sizeof(fx->phaser_z_l));
    memset(fx->phaser_z_r, 0, sizeof(fx->phaser_z_r));
    fx->gate_env = 1.0f;
    fx->brake_engaged = 0u;
    fx->brake_speed = 1.0f;
    fx->brake_read_pos = (double)fx->write_idx;
}

TUNNER_FX_EXPORT TunnerDjBeatFx* tunner_dj_beat_fx_create(uint32_t sample_rate) {
    TunnerDjBeatFx* fx = (TunnerDjBeatFx*)calloc(1, sizeof(TunnerDjBeatFx));
    if (fx != NULL) {
        tunner_dj_beat_fx_init(fx, sample_rate);
    }
    return fx;
}

TUNNER_FX_EXPORT void tunner_dj_beat_fx_destroy(TunnerDjBeatFx* fx) {
    free(fx);
}

TUNNER_FX_EXPORT void tunner_dj_beat_fx_init(
    TunnerDjBeatFx* fx,
    uint32_t sample_rate
) {
    if (fx == NULL) return;
    memset(fx, 0, sizeof(*fx));
    fx->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    fx->active = 0u;
    fx->type = TUNNER_BEAT_FX_ECHO;
    fx->bpm = 120.0f;
    fx->beat_factor = 0.5f;
    fx->dry_wet = 0.5f;
    fx->param = 0.45f;
    fx->gate_env = 1.0f;
    fx->brake_speed = 1.0f;
    fx->echo_tap.fade_frames = tunner_fx_delay_fade_frames(fx->sample_rate);
    tunner_fx_ramp_init(&fx->wet_ramp, 0.0f);
}

TUNNER_FX_EXPORT void tunner_dj_beat_fx_set(
    TunnerDjBeatFx* fx,
    uint32_t type,
    uint32_t active,
    float dry_wet,
    float param,
    float ramp_ms
) {
    if (fx == NULL) return;
    if (type > TUNNER_BEAT_FX_VINYL_BRAKE) {
        type = TUNNER_BEAT_FX_NONE;
    }
    uint32_t prev_type = fx->type;
    uint32_t prev_active = fx->active;

    fx->type = type;
    fx->active = (active && type != TUNNER_BEAT_FX_NONE) ? 1u : 0u;
    fx->dry_wet = tunner_fx_clamp_f(dry_wet, 0.0f, 1.0f);
    fx->param = tunner_fx_clamp_f(param, 0.0f, 1.0f);

    if (prev_type != fx->type) {
        _beat_fx_reset_states(fx);
    }
    if (fx->type == TUNNER_BEAT_FX_VINYL_BRAKE && fx->active &&
        (!prev_active || prev_type != fx->type)) {
        fx->brake_engaged = 1u;
        fx->brake_speed = 1.0f;
        fx->brake_read_pos = (double)fx->write_idx;
    } else if (!fx->active) {
        fx->brake_engaged = 0u;
        fx->brake_speed = 1.0f;
    }

    float target_wet = fx->active ? fx->dry_wet : 0.0f;
    tunner_fx_ramp_set(&fx->wet_ramp, target_wet, ramp_ms, fx->sample_rate);
}

TUNNER_FX_EXPORT void tunner_dj_beat_fx_set_timing(
    TunnerDjBeatFx* fx,
    float bpm,
    float beat_factor
) {
    if (fx == NULL) return;
    fx->bpm = tunner_fx_clamp_f(
        bpm,
        TUNNER_BEAT_FX_MIN_BPM,
        TUNNER_BEAT_FX_MAX_BPM
    );
    fx->beat_factor = tunner_fx_clamp_f(beat_factor, 0.03125f, 8.0f);
}

static void _process_echo(
    TunnerDjBeatFx* fx,
    float* left,
    float* right,
    uint32_t frames,
    uint32_t delay_samples
) {
    float fb = fx->param * 0.85f;
    for (uint32_t i = 0u; i < frames; i++) {
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);
        float del_l;
        float del_r;
        tunner_fx_delay_tap_read(&fx->echo_tap, delay_samples,
                                 fx->wet_ramp.current > 0.0f,
                                 fx->delay_l, fx->delay_r, fx->write_idx,
                                 TUNNER_BEAT_FX_DELAY_MASK, &del_l, &del_r);

        /* Amortiguacion paso-bajo en la realimentacion del eco */
        fx->echo_lp_l += 0.35f * (del_l - fx->echo_lp_l);
        fx->echo_lp_r += 0.35f * (del_r - fx->echo_lp_r);

        fx->delay_l[fx->write_idx] = dl + fx->echo_lp_l * fb;
        fx->delay_r[fx->write_idx] = dr + fx->echo_lp_r * fb;
        fx->write_idx = (fx->write_idx + 1u) & TUNNER_BEAT_FX_DELAY_MASK;

        float wet = tunner_fx_ramp_next(&fx->wet_ramp);
        left[i] = dl * (1.0f - wet) + del_l * wet;
        right[i] = dr * (1.0f - wet) + del_r * wet;
    }
}

static void _process_flanger(
    TunnerDjBeatFx* fx,
    float* left,
    float* right,
    uint32_t frames,
    double lfo_inc
) {
    float sr = (float)fx->sample_rate;
    float min_del = 0.0005f * sr;
    float max_del = 0.0065f * sr;
    float fb = fx->param * 0.78f;

    for (uint32_t i = 0u; i < frames; i++) {
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);

        /* LFO triangular [0, 1] con ligero desplazamiento estereo */
        double p_l = fx->lfo_phase;
        double p_r = p_l + 0.12;
        if (p_r >= 1.0) p_r -= 1.0;

        float tri_l = (p_l < 0.5) ? (float)(p_l * 2.0) : (float)(2.0 - p_l * 2.0);
        float tri_r = (p_r < 0.5) ? (float)(p_r * 2.0) : (float)(2.0 - p_r * 2.0);

        float d_l = min_del + tri_l * (max_del - min_del);
        float d_r = min_del + tri_r * (max_del - min_del);

        double r_pos_l = (double)fx->write_idx - (double)d_l + (double)TUNNER_BEAT_FX_MAX_DELAY_FRAMES;
        double r_pos_r = (double)fx->write_idx - (double)d_r + (double)TUNNER_BEAT_FX_MAX_DELAY_FRAMES;
        float fl_l = _beat_fx_read_frac(fx->delay_l, r_pos_l);
        float fl_r = _beat_fx_read_frac(fx->delay_r, r_pos_r);

        fx->delay_l[fx->write_idx] = dl + fl_l * fb;
        fx->delay_r[fx->write_idx] = dr + fl_r * fb;
        fx->write_idx = (fx->write_idx + 1u) & TUNNER_BEAT_FX_DELAY_MASK;

        fx->lfo_phase += lfo_inc;
        if (fx->lfo_phase >= 1.0) fx->lfo_phase -= floor(fx->lfo_phase);

        float wet = tunner_fx_ramp_next(&fx->wet_ramp);
        left[i] = dl * (1.0f - wet) + 0.5f * (dl + fl_l) * wet;
        right[i] = dr * (1.0f - wet) + 0.5f * (dr + fl_r) * wet;
    }
}

static void _process_phaser(
    TunnerDjBeatFx* fx,
    float* left,
    float* right,
    uint32_t frames,
    double lfo_inc
) {
    float sr = (float)fx->sample_rate;
    float fb = fx->param * 0.75f;

    for (uint32_t i = 0u; i < frames; i++) {
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);

        float lfo = 0.5f * (1.0f - cosf((float)(fx->lfo_phase * TUNNER_FX_TWO_PI_D)));
        float fc = 220.0f * powf(14.5f, lfo); /* 220 Hz a ~3190 Hz */
        float t = tanf(TUNNER_FX_PI_F * fc / sr);
        float a1 = (1.0f - t) / (1.0f + t);

        float xl = dl + fx->phaser_fb_l * fb;
        float xr = dr + fx->phaser_fb_r * fb;

        for (uint32_t s = 0u; s < TUNNER_BEAT_FX_PHASER_STAGES; s++) {
            float yl = a1 * xl + fx->phaser_z_l[s];
            fx->phaser_z_l[s] = xl - a1 * yl;
            xl = yl;

            float yr = a1 * xr + fx->phaser_z_r[s];
            fx->phaser_z_r[s] = xr - a1 * yr;
            xr = yr;
        }
        fx->phaser_fb_l = tunner_fx_clamp_f(xl, -2.0f, 2.0f);
        fx->phaser_fb_r = tunner_fx_clamp_f(xr, -2.0f, 2.0f);

        fx->lfo_phase += lfo_inc;
        if (fx->lfo_phase >= 1.0) fx->lfo_phase -= floor(fx->lfo_phase);

        float wet = tunner_fx_ramp_next(&fx->wet_ramp);
        float ph_l = 0.5f * (dl + xl);
        float ph_r = 0.5f * (dr + xr);
        left[i] = dl * (1.0f - wet) + ph_l * wet;
        right[i] = dr * (1.0f - wet) + ph_r * wet;
    }
}

static void _process_gater(
    TunnerDjBeatFx* fx,
    float* left,
    float* right,
    uint32_t frames,
    double lfo_inc
) {
    float duty = 0.20f + fx->param * 0.65f;
    float smooth = 1.0f - expf(-1.0f / (0.0025f * (float)fx->sample_rate));

    for (uint32_t i = 0u; i < frames; i++) {
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);

        float target = (fx->lfo_phase < (double)duty) ? 1.0f : 0.0f;
        fx->gate_env += smooth * (target - fx->gate_env);

        fx->lfo_phase += lfo_inc;
        if (fx->lfo_phase >= 1.0) fx->lfo_phase -= floor(fx->lfo_phase);

        float wet = tunner_fx_ramp_next(&fx->wet_ramp);
        float gain = (1.0f - wet) + fx->gate_env * wet;
        left[i] = dl * gain;
        right[i] = dr * gain;
    }
}

static void _process_vinyl_brake(
    TunnerDjBeatFx* fx,
    float* left,
    float* right,
    uint32_t frames,
    uint32_t period_samples
) {
    float dur = (float)period_samples;
    if (dur < 0.05f * (float)fx->sample_rate) {
        dur = 0.05f * (float)fx->sample_rate;
    }
    float decel = 1.0f / dur;

    for (uint32_t i = 0u; i < frames; i++) {
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);

        fx->delay_l[fx->write_idx] = dl;
        fx->delay_r[fx->write_idx] = dr;

        float br_l = 0.0f;
        float br_r = 0.0f;
        if (fx->brake_engaged && fx->brake_speed > 0.0f) {
            br_l = _beat_fx_read_frac(fx->delay_l, fx->brake_read_pos);
            br_r = _beat_fx_read_frac(fx->delay_r, fx->brake_read_pos);
            float tail = (fx->brake_speed < 0.05f) ? (fx->brake_speed / 0.05f) : 1.0f;
            br_l *= tail;
            br_r *= tail;
            fx->brake_read_pos += (double)fx->brake_speed;
            if (fx->brake_read_pos >= (double)TUNNER_BEAT_FX_MAX_DELAY_FRAMES) {
                fx->brake_read_pos -= (double)TUNNER_BEAT_FX_MAX_DELAY_FRAMES;
            }
            fx->brake_speed -= decel;
            if (fx->brake_speed < 0.0f) fx->brake_speed = 0.0f;
        } else if (!fx->brake_engaged) {
            br_l = dl;
            br_r = dr;
        }

        fx->write_idx = (fx->write_idx + 1u) & TUNNER_BEAT_FX_DELAY_MASK;

        float wet = tunner_fx_ramp_next(&fx->wet_ramp);
        left[i] = dl * (1.0f - wet) + br_l * wet;
        right[i] = dr * (1.0f - wet) + br_r * wet;
    }
}

TUNNER_FX_EXPORT void tunner_dj_beat_fx_process_stereo(
    TunnerDjBeatFx* fx,
    float* left,
    float* right,
    uint32_t frames
) {
    if (fx == NULL || left == NULL || right == NULL || frames == 0u) return;

    /* Mantener captura limpia cuando el efecto esta inactivo */
    if (fx->wet_ramp.current <= 0.0f && fx->wet_ramp.remaining == 0u && !fx->active) {
        for (uint32_t i = 0u; i < frames; i++) {
            fx->delay_l[fx->write_idx] = tunner_fx_sanitize_f(left[i]);
            fx->delay_r[fx->write_idx] = tunner_fx_sanitize_f(right[i]);
            fx->write_idx = (fx->write_idx + 1u) & TUNNER_BEAT_FX_DELAY_MASK;
        }
        return;
    }

    float sr = (float)fx->sample_rate;
    float period_sec = (60.0f / fx->bpm) * fx->beat_factor;
    uint32_t period_samples = (uint32_t)lroundf(period_sec * sr);
    if (period_samples < 1u) period_samples = 1u;
    if (period_samples >= TUNNER_BEAT_FX_MAX_DELAY_FRAMES) {
        period_samples = TUNNER_BEAT_FX_MAX_DELAY_FRAMES - 1u;
    }
    double lfo_inc = (period_sec > 1e-4f) ? (1.0 / ((double)period_sec * (double)sr)) : 0.0;

    switch (fx->type) {
        case TUNNER_BEAT_FX_ECHO:
            _process_echo(fx, left, right, frames, period_samples);
            break;
        case TUNNER_BEAT_FX_FLANGER:
            _process_flanger(fx, left, right, frames, lfo_inc);
            break;
        case TUNNER_BEAT_FX_PHASER:
            _process_phaser(fx, left, right, frames, lfo_inc);
            break;
        case TUNNER_BEAT_FX_GATER:
            _process_gater(fx, left, right, frames, lfo_inc);
            break;
        case TUNNER_BEAT_FX_VINYL_BRAKE:
            _process_vinyl_brake(fx, left, right, frames, period_samples);
            break;
        case TUNNER_BEAT_FX_NONE:
        default:
            break;
    }
}
