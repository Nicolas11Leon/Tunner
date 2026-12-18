#include "tunner_audio_engine_aec.h"
#include "tunner_audio_engine_internal.h"
#include <math.h>
#include <string.h>

#define TUNNER_ENG_AEC_MIN_REF_ENERGY (1.0e-6f)
#define TUNNER_ENG_AEC_SILENCE_GATE (1.0e-7f)
#define TUNNER_ENG_AEC_EMA_ALPHA (0.01f)
#define TUNNER_ENG_AEC_LEAKAGE (1.0e-6f)
#define TUNNER_ENG_AEC_WEIGHT_CLAMP (8.0f)

static float _aec_clamp_f32(float v, float lo, float hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static float _aec_sanitize_f32(float v) {
    return isfinite(v) ? v : 0.0f;
}

void _tunner_engine_aec_init(TunnerEngineAecState* aec) {
    if (aec == NULL) return;
    memset(aec, 0, sizeof(*aec));
    aec->state[4] = 0.5f;   /* step_size */
    aec->state[5] = 1.5f;   /* dtd_threshold */
    aec->state[6] = TUNNER_ENG_AEC_LEAKAGE;
}

void _tunner_engine_aec_reset(TunnerEngineAecState* aec) {
    if (aec == NULL) return;
    memset(aec->weights, 0, sizeof(aec->weights));
    memset(aec->ref_history, 0, sizeof(aec->ref_history));
    memset(aec->last_master_mono, 0, sizeof(aec->last_master_mono));
    aec->last_master_frames = 0u;
    aec->state[0] = 0.0f;
    aec->state[1] = 0.0f;
    aec->state[2] = 0.0f;
    aec->state[3] = 0.0f;
    aec->state[7] = 0.0f;
}

void _tunner_engine_aec_set_params(
    TunnerEngineAecState* aec,
    float step_size,
    float dtd_threshold
) {
    if (aec == NULL) return;
    aec->state[4] = _aec_clamp_f32(
        isfinite(step_size) ? step_size : 0.5f,
        0.0f,
        1.95f
    );
    aec->state[5] = _aec_clamp_f32(
        isfinite(dtd_threshold) ? dtd_threshold : 1.5f,
        0.1f,
        16.0f
    );
}

void _tunner_engine_aec_process_mono(
    TunnerEngineAecState* aec,
    const float* mic_mono,
    float* out_mono,
    uint32_t frames
) {
    if (aec == NULL || mic_mono == NULL || out_mono == NULL || frames == 0u) {
        return;
    }

    const uint32_t taps = TUNNER_ENGINE_AEC_TAPS;
    int head = (int)aec->state[0];
    if (head < 0 || head >= (int)taps) head = 0;

    float ref_energy = isfinite(aec->state[1]) && aec->state[1] >= 0.0f ? aec->state[1] : 0.0f;
    float mic_power = isfinite(aec->state[2]) && aec->state[2] >= 0.0f ? aec->state[2] : 0.0f;
    float ref_power = isfinite(aec->state[3]) && aec->state[3] >= 0.0f ? aec->state[3] : 0.0f;
    const float step_size = _aec_clamp_f32(aec->state[4], 0.0f, 1.95f);
    const float dtd_threshold = _aec_clamp_f32(aec->state[5], 0.1f, 16.0f);
    const float leakage = _aec_clamp_f32(aec->state[6], 0.0f, 0.01f);
    const float decay = 1.0f - leakage;
    float err_power = 0.0f;

    for (uint32_t n = 0u; n < frames; n++) {
        const float d = _aec_sanitize_f32(mic_mono[n]);
        const float x = (n < aec->last_master_frames)
                            ? _aec_sanitize_f32(aec->last_master_mono[n])
                            : 0.0f;

        head = (head == 0) ? ((int)taps - 1) : (head - 1);
        const float x_old = aec->ref_history[head];
        aec->ref_history[head] = x;
        aec->ref_history[head + (int)taps] = x;

        ref_energy += (x * x) - (x_old * x_old);
        if (ref_energy < 0.0f || (n & 1023u) == 0u) {
            float e_sum = 0.0f;
            const float* rw = &aec->ref_history[head];
            for (uint32_t k = 0u; k < taps; k++) {
                e_sum += rw[k] * rw[k];
            }
            ref_energy = e_sum;
        }

        const float* ref_win = &aec->ref_history[head];
        float y_hat = 0.0f;
        for (uint32_t k = 0u; k < taps; k++) {
            y_hat += aec->weights[k] * ref_win[k];
        }
        const float e = d - y_hat;

        mic_power = (1.0f - TUNNER_ENG_AEC_EMA_ALPHA) * mic_power +
                    TUNNER_ENG_AEC_EMA_ALPHA * (d * d);
        ref_power = (1.0f - TUNNER_ENG_AEC_EMA_ALPHA) * ref_power +
                    TUNNER_ENG_AEC_EMA_ALPHA * (x * x);
        err_power = (1.0f - TUNNER_ENG_AEC_EMA_ALPHA) * err_power +
                    TUNNER_ENG_AEC_EMA_ALPHA * (e * e);

        const int ref_active = (ref_energy > TUNNER_ENG_AEC_SILENCE_GATE);
        const int double_talk =
            (ref_power > TUNNER_ENG_AEC_SILENCE_GATE) &&
            (mic_power > dtd_threshold * ref_power);

        if (ref_active && !double_talk && step_size > 0.0f) {
            const float grad = (step_size / (ref_energy + TUNNER_ENG_AEC_MIN_REF_ENERGY)) * e;
            for (uint32_t k = 0u; k < taps; k++) {
                aec->weights[k] = _aec_clamp_f32(
                    aec->weights[k] * decay + grad * ref_win[k],
                    -TUNNER_ENG_AEC_WEIGHT_CLAMP,
                    TUNNER_ENG_AEC_WEIGHT_CLAMP
                );
            }
        }

        out_mono[n] = isfinite(e) ? e : 0.0f;
    }

    aec->state[0] = (float)head;
    aec->state[1] = ref_energy;
    aec->state[2] = mic_power;
    aec->state[3] = ref_power;
    if (err_power > 1.0e-12f && mic_power > 1.0e-12f) {
        aec->state[7] = 10.0f * log10f(mic_power / err_power);
    } else {
        aec->state[7] = 0.0f;
    }
}

TUNNER_ENGINE_EXPORT void tunner_engine_set_aec_enabled(
    TunnerAudioEngine* engine,
    int enabled
) {
    if (engine == NULL) return;
    atomic_store_explicit(&engine->aec_enabled, enabled ? 1 : 0, memory_order_release);
}

TUNNER_ENGINE_EXPORT int tunner_engine_get_aec_enabled(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) return 0;
    return atomic_load_explicit(&engine->aec_enabled, memory_order_acquire);
}

TUNNER_ENGINE_EXPORT void tunner_engine_set_aec_params(
    TunnerAudioEngine* engine,
    float step_size,
    float dtd_threshold
) {
    if (engine == NULL) return;
    _tunner_engine_aec_set_params(&engine->aec_state, step_size, dtd_threshold);
}

TUNNER_ENGINE_EXPORT void tunner_engine_reset_aec(TunnerAudioEngine* engine) {
    if (engine == NULL) return;
    atomic_store_explicit(&engine->aec_reset_requested, 1, memory_order_release);
}

TUNNER_ENGINE_EXPORT float tunner_engine_get_aec_erle_db(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) return 0.0f;
    return engine->aec_state.state[7];
}
