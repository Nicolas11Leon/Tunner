#include "tunner_dsp.h"
#include <math.h>
#include <stddef.h>

#ifndef TUNNER_PI
#define TUNNER_PI 3.14159265358979323846
#endif

void tunner_apply_gain(float* buffer, int length, float gain) {
    if (buffer == NULL || length <= 0) {
        return;
    }

    int i = 0;
    /* Desenrollado de bucle para habilitar vectorizacion SIMD (SSE/AVX/NEON) */
    for (; i + 3 < length; i += 4) {
        buffer[i]     *= gain;
        buffer[i + 1] *= gain;
        buffer[i + 2] *= gain;
        buffer[i + 3] *= gain;
    }

    /* Muestras remanentes del bufer */
    for (; i < length; i++) {
        buffer[i] *= gain;
    }
}

void tunner_vector_sum(const float* a, const float* b, float* out, int length) {
    if (a == NULL || b == NULL || out == NULL || length <= 0) {
        return;
    }

    int i = 0;
    /* Desenrollado de bucle para optimizacion de sumas vectoriales en paralelo */
    for (; i + 3 < length; i += 4) {
        out[i]     = a[i]     + b[i];
        out[i + 1] = a[i + 1] + b[i + 1];
        out[i + 2] = a[i + 2] + b[i + 2];
        out[i + 3] = a[i + 3] + b[i + 3];
    }

    /* Muestras remanentes */
    for (; i < length; i++) {
        out[i] = a[i] + b[i];
    }
}

void tunner_autocorrelate(const float* input, int input_length, float* output, int output_length) {
    if (input == NULL || output == NULL || input_length <= 0 || output_length <= 0) {
        return;
    }

    for (int lag = 0; lag < output_length; lag++) {
        if (lag >= input_length) {
            output[lag] = 0.0f;
            continue;
        }

        double sum = 0.0;
        int limit = input_length - lag;
        int i = 0;

        /* Desenrollado de bucle para multiplicacion y acumulacion vectorial (FMA) en doble precision */
        for (; i + 3 < limit; i += 4) {
            sum += (double)input[i]     * (double)input[i + lag]
                 + (double)input[i + 1] * (double)input[i + 1 + lag]
                 + (double)input[i + 2] * (double)input[i + 2 + lag]
                 + (double)input[i + 3] * (double)input[i + 3 + lag];
        }

        /* Muestras remanentes del calculo de lag */
        for (; i < limit; i++) {
            sum += (double)input[i] * (double)input[i + lag];
        }

        output[lag] = (float)sum;
    }
}

static int tunner_next_pow2_at_least_16(int min_len) {
    int size = 16;
    while (size < min_len) {
        size <<= 1;
    }
    return size;
}

static void tunner_fft_complex_inplace(double* re, double* im, int n, int inverse) {
    /* Permutacion bit-reversal */
    int j = 0;
    for (int i = 1; i < n; i++) {
        int bit = n >> 1;
        while (j & bit) {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if (i < j) {
            double tr = re[i];
            double ti = im[i];
            re[i] = re[j];
            im[i] = im[j];
            re[j] = tr;
            im[j] = ti;
        }
    }

    /* Etapas Cooley-Tukey Radix-2 con signo -2*pi (forward) o +2*pi (inverse) */
    const double dir = inverse ? 1.0 : -1.0;
    for (int len = 2; len <= n; len <<= 1) {
        const int half = len >> 1;
        const double angle = dir * (2.0 * TUNNER_PI / (double)len);
        const double w_step_re = cos(angle);
        const double w_step_im = sin(angle);

        for (int start = 0; start < n; start += len) {
            double w_re = 1.0;
            double w_im = 0.0;
            for (int k = 0; k < half; k++) {
                const int even_idx = start + k;
                const int odd_idx = even_idx + half;
                const double odd_re = re[odd_idx];
                const double odd_im = im[odd_idx];
                const double prod_re = w_re * odd_re - w_im * odd_im;
                const double prod_im = w_re * odd_im + w_im * odd_re;

                const double even_re = re[even_idx];
                const double even_im = im[even_idx];
                re[even_idx] = even_re + prod_re;
                im[even_idx] = even_im + prod_im;
                re[odd_idx] = even_re - prod_re;
                im[odd_idx] = even_im - prod_im;

                const double next_w_re = w_re * w_step_re - w_im * w_step_im;
                w_im = w_re * w_step_im + w_im * w_step_re;
                w_re = next_w_re;
            }
        }
    }
}

int tunner_nsdf_fft_scratch_size(int input_length, int max_lag) {
    if (input_length <= 2 || max_lag <= 0) {
        return 0;
    }
    const int clamped_lag = max_lag < (input_length - 2) ? max_lag : (input_length - 2);
    if (clamped_lag <= 0) {
        return 0;
    }
    const int m = tunner_next_pow2_at_least_16(input_length + clamped_lag);
    const int k = m >> 1;
    /* fft_re[k] + fft_im[k] + power_half[k + 1] + energy_prefix[input_length + 1] */
    return (3 * k) + input_length + 2;
}

int tunner_nsdf_fft(
    const double* input,
    int input_length,
    double* nsdf_out,
    int max_lag,
    double* scratch,
    int scratch_doubles
) {
    if (input == NULL || nsdf_out == NULL || scratch == NULL || input_length <= 2 || max_lag <= 0) {
        return 0;
    }

    const int clamped_lag = max_lag < (input_length - 2) ? max_lag : (input_length - 2);
    if (clamped_lag <= 0) {
        return 0;
    }

    const int m = tunner_next_pow2_at_least_16(input_length + clamped_lag);
    const int half_m = m >> 1;
    const int required_scratch = (3 * half_m) + input_length + 2;
    if (scratch_doubles < required_scratch) {
        return 0;
    }

    double* fft_re = scratch;
    double* fft_im = scratch + half_m;
    double* power_half = scratch + (2 * half_m);
    double* energy_prefix = scratch + (3 * half_m) + 1;

    /* 1. Sumas prefijo de energia en O(N) y empaquetado real->complejo en K = M/2 */
    energy_prefix[0] = 0.0;
    for (int i = 0; i < input_length; i++) {
        const double s = input[i];
        energy_prefix[i + 1] = energy_prefix[i] + (s * s);
    }
    const double total_energy = energy_prefix[input_length];

    for (int idx = 0; idx < half_m; idx++) {
        const int s0 = idx << 1;
        const int s1 = s0 + 1;
        fft_re[idx] = (s0 < input_length) ? input[s0] : 0.0;
        fft_im[idx] = (s1 < input_length) ? input[s1] : 0.0;
    }

    /* 2. FFT directa compleja de longitud K = M/2 */
    tunner_fft_complex_inplace(fft_re, fft_im, half_m, 0);

    /* 3. Desempaquetado del espectro de potencia P[0..K] = |X[k]|^2 (Wiener-Khinchin) */
    const double dc_sum = fft_re[0] + fft_im[0];
    const double nyq_diff = fft_re[0] - fft_im[0];
    power_half[0] = dc_sum * dc_sum;
    power_half[half_m] = nyq_diff * nyq_diff;

    const double theta_step = 2.0 * TUNNER_PI / (double)m;
    const double step_cos = cos(theta_step);
    const double step_sin = sin(theta_step);
    double c = step_cos;
    double s = step_sin;

    const int quarter_m = half_m >> 1;
    for (int k = 1; k <= quarter_m; k++) {
        const int kp = half_m - k;
        const double ar = fft_re[k];
        const double ai = fft_im[k];
        const double br = fft_re[kp];
        const double bi = -fft_im[kp];

        const double er = 0.5 * (ar + br);
        const double ei = 0.5 * (ai + bi);
        const double or_ = 0.5 * (ai - bi);
        const double oi = -0.5 * (ar - br);

        const double w_or = (c * or_) + (s * oi);
        const double w_oi = (c * oi) - (s * or_);

        const double xk_re = er + w_or;
        const double xk_im = ei + w_oi;
        power_half[k] = (xk_re * xk_re) + (xk_im * xk_im);

        if (kp != k) {
            const double xkp_re = er - w_or;
            const double xkp_im = ei - w_oi;
            power_half[kp] = (xkp_re * xkp_re) + (xkp_im * xkp_im);
        }

        const double next_c = (c * step_cos) - (s * step_sin);
        s = (c * step_sin) + (s * step_cos);
        c = next_c;
    }

    /* 4. Empaquetado inverso del espectro real simetrico P[0..K] en Z_r[0..K-1] */
    fft_re[0] = 0.5 * (power_half[0] + power_half[half_m]);
    fft_im[0] = 0.5 * (power_half[0] - power_half[half_m]);

    c = step_cos;
    s = step_sin;
    for (int k = 1; k <= quarter_m; k++) {
        const int kp = half_m - k;
        const double pk = power_half[k];
        const double pkp = power_half[kp];
        const double a = 0.5 * (pk + pkp);
        const double d = 0.5 * (pk - pkp);
        const double bc = d * c;
        const double bs = d * s;

        fft_re[k] = a - bs;
        fft_im[k] = bc;
        if (kp != k) {
            fft_re[kp] = a + bs;
            fft_im[kp] = bc;
        }

        const double next_c = (c * step_cos) - (s * step_sin);
        s = (c * step_sin) + (s * step_cos);
        c = next_c;
    }

    /* 5. FFT inversa compleja de longitud K = M/2 (escala 1/K recupera r[0..M-1]) */
    tunner_fft_complex_inplace(fft_re, fft_im, half_m, 1);

    /* 6. Normalizacion NSDF r'(tau) = 2*r(tau) / (E[N-tau] + E[N] - E[tau]) */
    nsdf_out[0] = 1.0;
    const double inv_k = 1.0 / (double)half_m;
    for (int tau = 1; tau <= clamped_lag; tau++) {
        const int pair_idx = tau >> 1;
        const double raw_corr = ((tau & 1) == 0) ? fft_re[pair_idx] : fft_im[pair_idx];
        const double cross = raw_corr * inv_k;
        const double denom = energy_prefix[input_length - tau] + total_energy - energy_prefix[tau];
        if (denom > 1e-12) {
            double val = (2.0 * cross) / denom;
            if (val > 1.0) val = 1.0;
            if (val < -1.0) val = -1.0;
            nsdf_out[tau] = val;
        } else {
            nsdf_out[tau] = 0.0;
        }
    }

    return 1;
}
