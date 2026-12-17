#include "tunner_dsp.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

/**
 * Constantes DSP documentadas (AGENTS.md 5.3):
 * - TUNNER_AEC_MIN_REF_ENERGY: piso numerico (1e-6) para regularizacion NLMS
 *   y deteccion de silencio en la senal de referencia (~ -60 dBFS de energia).
 * - TUNNER_AEC_POWER_EMA_ALPHA: coeficiente de suavizado exponencial (0.01) para
 *   estimacion de potencia de corto plazo en el detector de doble habla (DTD).
 * - TUNNER_AEC_DEFAULT_LEAKAGE: factor de fuga (1e-6) para prevenir deriva
 *   acumulada de coeficientes FIR en punto flotante de 32 bits.
 * - TUNNER_AEC_WEIGHT_CLAMP: cota simetrica de estabilidad (+/- 8.0) sobre los
 *   pesos del filtro adaptativo.
 */
#define TUNNER_AEC_MIN_REF_ENERGY (1.0e-6f)
#define TUNNER_AEC_SILENCE_GATE_ENERGY (1.0e-7f)
#define TUNNER_AEC_POWER_EMA_ALPHA (0.01f)
#define TUNNER_AEC_DEFAULT_LEAKAGE (1.0e-6f)
#define TUNNER_AEC_WEIGHT_CLAMP (8.0f)
#define TUNNER_AEC_ENERGY_REFRESH_INTERVAL 1024

struct TunnerAecFilter {
    int tap_count;
    float* weights;
    float* ref_history;
    float state[TUNNER_AEC_STATE_LEN];
};

static float tunner_aec_sanitize_f32(float v) {
    return isfinite(v) ? v : 0.0f;
}

static float tunner_aec_clamp_f32(float v, float lo, float hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static float tunner_aec_dot_product(
    const float* weights,
    const float* ref_window,
    int tap_count
) {
    float acc0 = 0.0f;
    float acc1 = 0.0f;
    float acc2 = 0.0f;
    float acc3 = 0.0f;
    int k = 0;

    for (; k + 3 < tap_count; k += 4) {
        acc0 += weights[k]     * ref_window[k];
        acc1 += weights[k + 1] * ref_window[k + 1];
        acc2 += weights[k + 2] * ref_window[k + 2];
        acc3 += weights[k + 3] * ref_window[k + 3];
    }

    float sum = (acc0 + acc1) + (acc2 + acc3);
    for (; k < tap_count; k++) {
        sum += weights[k] * ref_window[k];
    }
    return sum;
}

static float tunner_aec_compute_energy(const float* ref_window, int tap_count) {
    float sum = 0.0f;
    int k = 0;
    for (; k + 3 < tap_count; k += 4) {
        float x0 = ref_window[k];
        float x1 = ref_window[k + 1];
        float x2 = ref_window[k + 2];
        float x3 = ref_window[k + 3];
        sum += (x0 * x0 + x1 * x1) + (x2 * x2 + x3 * x3);
    }
    for (; k < tap_count; k++) {
        float x = ref_window[k];
        sum += x * x;
    }
    return sum;
}

static void tunner_aec_update_weights(
    float* weights,
    const float* ref_window,
    int tap_count,
    float grad,
    float leakage
) {
    const float decay = 1.0f - leakage;
    int k = 0;
    for (; k + 3 < tap_count; k += 4) {
        weights[k]     = tunner_aec_clamp_f32(weights[k]     * decay + grad * ref_window[k],     -TUNNER_AEC_WEIGHT_CLAMP, TUNNER_AEC_WEIGHT_CLAMP);
        weights[k + 1] = tunner_aec_clamp_f32(weights[k + 1] * decay + grad * ref_window[k + 1], -TUNNER_AEC_WEIGHT_CLAMP, TUNNER_AEC_WEIGHT_CLAMP);
        weights[k + 2] = tunner_aec_clamp_f32(weights[k + 2] * decay + grad * ref_window[k + 2], -TUNNER_AEC_WEIGHT_CLAMP, TUNNER_AEC_WEIGHT_CLAMP);
        weights[k + 3] = tunner_aec_clamp_f32(weights[k + 3] * decay + grad * ref_window[k + 3], -TUNNER_AEC_WEIGHT_CLAMP, TUNNER_AEC_WEIGHT_CLAMP);
    }
    for (; k < tap_count; k++) {
        weights[k] = tunner_aec_clamp_f32(
            weights[k] * decay + grad * ref_window[k],
            -TUNNER_AEC_WEIGHT_CLAMP,
            TUNNER_AEC_WEIGHT_CLAMP
        );
    }
}

int tunner_aec_nlms_process_block(
    const float* mic_in,
    const float* ref_in,
    float* out,
    int length,
    float* weights,
    float* ref_history,
    int tap_count,
    float* state
) {
    if (mic_in == NULL || ref_in == NULL || out == NULL ||
        weights == NULL || ref_history == NULL || state == NULL ||
        length <= 0 || tap_count < 16 || tap_count > TUNNER_AEC_MAX_TAPS) {
        return 0;
    }

    int head = (int)state[0];
    if (head < 0 || head >= tap_count) {
        head = 0;
    }
    float ref_energy = isfinite(state[1]) && state[1] >= 0.0f ? state[1] : 0.0f;
    float mic_power = isfinite(state[2]) && state[2] >= 0.0f ? state[2] : 0.0f;
    float ref_power = isfinite(state[3]) && state[3] >= 0.0f ? state[3] : 0.0f;
    const float step_size = tunner_aec_clamp_f32(
        isfinite(state[4]) ? state[4] : 0.5f,
        0.0f,
        1.95f
    );
    const float dtd_threshold = tunner_aec_clamp_f32(
        isfinite(state[5]) ? state[5] : 1.5f,
        0.1f,
        16.0f
    );
    const float leakage = tunner_aec_clamp_f32(
        isfinite(state[6]) ? state[6] : TUNNER_AEC_DEFAULT_LEAKAGE,
        0.0f,
        0.01f
    );

    float err_power = 0.0f;
    for (int n = 0; n < length; n++) {
        const float d = tunner_aec_sanitize_f32(mic_in[n]);
        const float x = tunner_aec_sanitize_f32(ref_in[n]);

        head = (head == 0) ? (tap_count - 1) : (head - 1);
        const float x_old = ref_history[head];
        ref_history[head] = x;
        ref_history[head + tap_count] = x;

        ref_energy += (x * x) - (x_old * x_old);
        if (ref_energy < 0.0f || (n % TUNNER_AEC_ENERGY_REFRESH_INTERVAL) == 0) {
            ref_energy = tunner_aec_compute_energy(&ref_history[head], tap_count);
        }

        const float* ref_window = &ref_history[head];
        const float y_hat = tunner_aec_dot_product(weights, ref_window, tap_count);
        const float e = d - y_hat;

        mic_power = (1.0f - TUNNER_AEC_POWER_EMA_ALPHA) * mic_power +
                    TUNNER_AEC_POWER_EMA_ALPHA * (d * d);
        ref_power = (1.0f - TUNNER_AEC_POWER_EMA_ALPHA) * ref_power +
                    TUNNER_AEC_POWER_EMA_ALPHA * (x * x);
        err_power = (1.0f - TUNNER_AEC_POWER_EMA_ALPHA) * err_power +
                    TUNNER_AEC_POWER_EMA_ALPHA * (e * e);

        const int ref_active = (ref_energy > TUNNER_AEC_SILENCE_GATE_ENERGY);
        const int double_talk =
            (ref_power > TUNNER_AEC_SILENCE_GATE_ENERGY) &&
            (mic_power > dtd_threshold * ref_power);

        if (ref_active && !double_talk && step_size > 0.0f) {
            const float norm_step = step_size / (ref_energy + TUNNER_AEC_MIN_REF_ENERGY);
            const float grad = norm_step * e;
            tunner_aec_update_weights(weights, ref_window, tap_count, grad, leakage);
        }

        out[n] = isfinite(e) ? e : 0.0f;
    }

    state[0] = (float)head;
    state[1] = ref_energy;
    state[2] = mic_power;
    state[3] = ref_power;
    state[4] = step_size;
    state[5] = dtd_threshold;
    state[6] = leakage;
    if (err_power > 1.0e-12f && mic_power > 1.0e-12f) {
        state[7] = 10.0f * log10f(mic_power / err_power);
    } else {
        state[7] = 0.0f;
    }

    return 1;
}

TunnerAecFilter* tunner_aec_create(
    int tap_count,
    float step_size,
    float dtd_threshold
) {
    if (tap_count < 16 || tap_count > TUNNER_AEC_MAX_TAPS) {
        return NULL;
    }

    TunnerAecFilter* aec = (TunnerAecFilter*)calloc(1, sizeof(TunnerAecFilter));
    if (aec == NULL) {
        return NULL;
    }

    aec->weights = (float*)calloc((size_t)tap_count, sizeof(float));
    aec->ref_history = (float*)calloc((size_t)(tap_count * 2), sizeof(float));
    if (aec->weights == NULL || aec->ref_history == NULL) {
        free(aec->weights);
        free(aec->ref_history);
        free(aec);
        return NULL;
    }

    aec->tap_count = tap_count;
    tunner_aec_set_params(aec, step_size, dtd_threshold);
    aec->state[6] = TUNNER_AEC_DEFAULT_LEAKAGE;
    return aec;
}

void tunner_aec_destroy(TunnerAecFilter* aec) {
    if (aec == NULL) {
        return;
    }
    free(aec->weights);
    free(aec->ref_history);
    free(aec);
}

void tunner_aec_reset(TunnerAecFilter* aec) {
    if (aec == NULL) {
        return;
    }
    memset(aec->weights, 0, (size_t)aec->tap_count * sizeof(float));
    memset(aec->ref_history, 0, (size_t)(aec->tap_count * 2) * sizeof(float));
    aec->state[0] = 0.0f;
    aec->state[1] = 0.0f;
    aec->state[2] = 0.0f;
    aec->state[3] = 0.0f;
    aec->state[7] = 0.0f;
}

void tunner_aec_set_params(
    TunnerAecFilter* aec,
    float step_size,
    float dtd_threshold
) {
    if (aec == NULL) {
        return;
    }
    aec->state[4] = tunner_aec_clamp_f32(
        isfinite(step_size) ? step_size : 0.5f,
        0.0f,
        1.95f
    );
    aec->state[5] = tunner_aec_clamp_f32(
        isfinite(dtd_threshold) ? dtd_threshold : 1.5f,
        0.1f,
        16.0f
    );
}

int tunner_aec_process_f32(
    TunnerAecFilter* aec,
    const float* mic_in,
    const float* ref_in,
    float* out,
    int length
) {
    if (aec == NULL) {
        return 0;
    }
    return tunner_aec_nlms_process_block(
        mic_in,
        ref_in,
        out,
        length,
        aec->weights,
        aec->ref_history,
        aec->tap_count,
        aec->state
    );
}
