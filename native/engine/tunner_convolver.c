#include "tunner_dj_fx_internal.h"
#include <stdlib.h>
#include <string.h>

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
            h_re[k] = tunner_fx_sanitize_f(ir[offset + k]);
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
        float dry = tunner_fx_sanitize_f(in_samples[i]);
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
            hr[k] = tunner_fx_sanitize_f(ir[off + k]);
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
            x_re[k] = tunner_fx_sanitize_f(signal[x_off + k]);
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
