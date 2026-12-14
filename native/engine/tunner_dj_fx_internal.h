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
#endif
