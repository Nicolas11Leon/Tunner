#ifndef TUNNER_DJ_FX_INTERNAL_H
#define TUNNER_DJ_FX_INTERNAL_H
#include "tunner_dj_fx.h"
#include <math.h>
#define TUNNER_FX_PI_F 3.14159265358979323846f
#define TUNNER_FX_TWO_PI_F 6.28318530717958647692f
#define TUNNER_FX_PI_D 3.14159265358979323846
#define TUNNER_FX_TWO_PI_D 6.28318530717958647692
#define TUNNER_FX_MIN_DENOM 1e-12f
#define TUNNER_FX_WSOLA_TRANSIENT_PEAK_TO_RMS 6.0
#define TUNNER_FX_DELAY_MASK (TUNNER_FX_DELAY_MAX_FRAMES - 1u)
#define TUNNER_FX_SINC_HIST_MASK (TUNNER_FX_SINC_HIST_LEN - 1u)
static inline float tunner_fx_clamp_f(float v,float lo,float hi){if(!isfinite(v))return lo;if(v<lo)return lo;if(v>hi)return hi;return v;}
static inline float tunner_fx_sanitize_f(float v){return isfinite(v)?v:0.0f;}

/* Lee el eco a `samples` muestras. Si el efecto suena y la distancia cambia,
 * cruza la lectura vieja con la nueva; un cambio que llega durante el cruce
 * espera a que acabe. */
static inline void tunner_fx_delay_tap_read(
    TunnerFxDelayTap* tap,
    uint32_t samples,
    int sounding,
    const float* buf_l,
    const float* buf_r,
    uint32_t write_idx,
    uint32_t mask,
    float* out_l,
    float* out_r
) {
    if (!sounding || tap->current == 0u) {
        tap->current = samples;
        tap->fade_left = 0u;
    } else if (tap->fade_left == 0u && tap->current != samples) {
        tap->previous = tap->current;
        tap->current = samples;
        tap->fade_left = tap->fade_frames;
    }
    uint32_t idx = (write_idx - tap->current) & mask;
    float l = buf_l[idx];
    float r = buf_r[idx];
    if (tap->fade_left > 0u) {
        const float old_weight = (float)tap->fade_left / (float)tap->fade_frames;
        idx = (write_idx - tap->previous) & mask;
        l += (buf_l[idx] - l) * old_weight;
        r += (buf_r[idx] - r) * old_weight;
        tap->fade_left--;
    }
    *out_l = l;
    *out_r = r;
}

static inline uint32_t tunner_fx_delay_fade_frames(uint32_t sample_rate) {
    return (uint32_t)((float)sample_rate * TUNNER_FX_DEFAULT_BYPASS_RAMP_MS * 0.001f);
}
#endif
