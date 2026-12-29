/* Piezas sueltas de la cadena de tempo y tono (ADR 0365): el remuestreador
 * frente a la formula directa y la duracion del eco sin chasquido. */
#include "tunner_audio_engine.h"
#include "tunner_dj_fx_internal.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SR 48000u
#define PI_D 3.14159265358979323846

static int failures;
#define FAIL(...) do { \
    if (++failures <= 40) { \
        fprintf(stderr, "FAIL time_pitch_dsp_test:%d: ", __LINE__); \
        fprintf(stderr, __VA_ARGS__); \
        fputc('\n', stderr); \
    } \
} while (0)

static float* tone(size_t frames, double hz, double amp) {
    float* s = (float*)malloc(frames * sizeof(float));
    for (size_t i = 0u; i < frames; i++) {
        s[i] = (float)(amp * sin(2.0 * PI_D * hz * (double)i / SR));
    }
    return s;
}

static double max_step(const float* s, size_t from, size_t to) {
    double m = 0.0;
    for (size_t i = from + 1u; i < to; i++) {
        double d = fabs((double)s[i] - s[i - 1u]);
        if (d > m) m = d;
    }
    return m;
}

/* 7. Formula directa del remuestreador. */
static double window_bh(double u) {
    if (u <= 0.0 || u >= 1.0) return 0.0;
    return 0.35875 - 0.48829 * cos(2.0 * PI_D * u) + 0.14128 * cos(4.0 * PI_D * u) -
           0.01168 * cos(6.0 * PI_D * u);
}

static void test_resampler(void) {
    static const double rates[9] = {0.25, 0.5, 0.93, 1.0, 1.0000001, 1.05, 1.4142135623730951, 2.0, 4.0};
    const size_t in_total = 2000u;
    float in_l[2000], in_r[2000], out_l[8192], out_r[8192];
    uint32_t seed = 7u;
    for (size_t i = 0u; i < in_total; i++) {
        seed = seed * 1664525u + 1013904223u;
        in_l[i] = (float)((double)(seed >> 8) / 16777216.0 - 0.5);
        seed = seed * 1664525u + 1013904223u;
        in_r[i] = (float)((double)(seed >> 8) / 16777216.0 - 0.5);
    }
    double worst = 0.0;
    TunnerSincResampler* r = tunner_sinc_create();
    for (int c = 0; c < 9; c++) {
        tunner_sinc_init(r);
        const uint32_t n = tunner_sinc_process_stereo(r, in_l, in_r, (uint32_t)in_total,
                                                      out_l, out_r, 8192u, rates[c]);
        const double fc = rates[c] > 1.0 ? 0.90 / rates[c] : 1.0;
        double pos = 0.0;
        for (uint32_t o = 0u; o < n; o++) {
            const long idx0 = (long)floor(pos);
            double suml = 0.0, sumr = 0.0, norm = 0.0;
            for (int k = -15; k <= 16; k++) {
                const long at = idx0 + k;
                const double dt = (double)at - pos;
                const double x = fc * dt;
                const double sinc = fabs(x) < 1e-8 ? 1.0 : sin(PI_D * x) / (PI_D * x);
                const double w = fc * sinc * window_bh((dt / 16.0 + 1.0) * 0.5);
                norm += w;
                if (at >= 0 && at < (long)in_total) {
                    suml += w * in_l[at];
                    sumr += w * in_r[at];
                }
            }
            const double dl = fabs(out_l[o] - suml / norm);
            const double dr = fabs(out_r[o] - sumr / norm);
            if (dl > worst) worst = dl;
            if (dr > worst) worst = dr;
            pos += rates[c];
        }
        if (n < 400u) FAIL("remuestreador a %g: solo %u muestras", rates[c], n);
    }
    if (!(worst <= 1e-6)) FAIL("remuestreador: difiere %g de la formula directa", worst);
    printf("  7: diferencia maxima con la formula directa %g\n", worst);
    tunner_sinc_destroy(r);
}

/* 8. Duracion del eco sin chasquido. Copia literal de la linea de retardo
 * anterior: con -ffast-math, una version resumida puede redondear distinto. */
static void old_delay(TunnerStereoDelay* d, float* left, float* right, uint32_t frames) {
    uint32_t delay = d->delay_samples;
    float fb = d->feedback;
    for (uint32_t i = 0u; i < frames; i++) {
        float dl = tunner_fx_sanitize_f(left[i]);
        float dr = tunner_fx_sanitize_f(right[i]);
        uint32_t r_idx = (d->write_idx - delay) & TUNNER_FX_DELAY_MASK;
        float del_l = d->buf_l[r_idx];
        float del_r = d->buf_r[r_idx];
        d->buf_l[d->write_idx] = dl + del_l * fb;
        d->buf_r[d->write_idx] = dr + del_r * fb;
        d->write_idx = (d->write_idx + 1u) & TUNNER_FX_DELAY_MASK;

        float wet = tunner_fx_ramp_next(&d->wet_ramp);
        left[i] = dl * (1.0f - wet) + del_l * wet;
        right[i] = dr * (1.0f - wet) + del_r * wet;
    }
}

static TunnerStereoDelay* old_delay_new(uint32_t delay) {
    TunnerStereoDelay* d = (TunnerStereoDelay*)calloc(1, sizeof(*d));
    tunner_stereo_delay_init(d);
    tunner_stereo_delay_set(d, 1u, delay, 0.4f, 0.5f, 5.0f, SR);
    return d;
}

/* Procesa en bloques de 64; en las muestras `first` y `second` cambia la
 * duracion. Devuelve la salida. which: 0 delay, 1 eco de Beat FX. */
static void run_echo(int which, float* s, size_t total, uint32_t initial,
                     size_t first, uint32_t a, size_t second, uint32_t b) {
    TunnerStereoDelay* d = (TunnerStereoDelay*)calloc(1, sizeof(*d));
    TunnerDjBeatFx* fx = tunner_dj_beat_fx_create(SR);
    float right[64];
    tunner_stereo_delay_init(d);
    if (which == 0) {
        tunner_stereo_delay_set(d, 1u, initial, 0.4f, 0.5f, 5.0f, SR);
    } else {
        /* 60 BPM: el factor en pulsos son segundos. */
        tunner_dj_beat_fx_set_timing(fx, 60.0f, (float)initial / SR);
        tunner_dj_beat_fx_set(fx, TUNNER_BEAT_FX_ECHO, 1u, 0.5f, 0.45f, 5.0f);
    }
    for (size_t done = 0u; done < total; done += 64u) {
        uint32_t next = 0u;
        if (done == first) next = a;
        if (done == second) next = b;
        if (next != 0u) {
            if (which == 0) tunner_stereo_delay_set(d, 1u, next, 0.4f, 0.5f, 5.0f, SR);
            else tunner_dj_beat_fx_set_timing(fx, 60.0f, (float)next / SR);
        }
        memcpy(right, s + done, sizeof(right));
        if (which == 0) tunner_stereo_delay_process_stereo(d, s + done, right, 64u);
        else tunner_dj_beat_fx_process_stereo(fx, s + done, right, 64u);
    }
    free(d);
    tunner_dj_beat_fx_destroy(fx);
}

static void test_echo_duration(void) {
    const size_t total = 64u * 1500u;
    float* s = tone(total, 330.0, 0.4);
    float* ref = tone(total, 330.0, 0.4);
    float* ref_right = tone(total, 330.0, 0.4);
    TunnerStereoDelay* od = old_delay_new(6000u);
    run_echo(0, s, total, 6000u, total, 0u, total, 0u);
    for (size_t done = 0u; done < total; done += 64u) {
        old_delay(od, ref + done, ref_right + done, 64u);
    }
    if (memcmp(s, ref, total * sizeof(float)) != 0) FAIL("delay sin cambios: la salida no es la anterior");
    free(od);
    free(s);
    free(ref);
    free(ref_right);

    /* Tono de 100 Hz (periodo de 480 muestras). El cambio cae en la muestra
     * `first`, donde la onda retardada 6024 muestras esta en su maximo, y la
     * distancia nueva, 9144, anade seis periodos y medio: oposicion de fase, el
     * peor salto posible. */
    const size_t first = 64u * 606u;
    const uint32_t before = 6024u, changed = 9144u;
    /* Mayor escalon que puede dar la senal: parte seca 0,5 A mas parte humeda
     * 0,5 A / (1 - realimentacion), con A = 0,4 y realimentacion 0,4, que acota
     * la del Beat FX (0,45 * 0,85). El cruce suma, como mucho, la diferencia
     * entre dos lecturas, 2 A / (1 - realimentacion), repartida en 240
     * muestras, por la parte humeda 0,5. */
    const double wet_peak = 0.4 / (1.0 - 0.4);
    const double limit = (0.5 * 0.4 + 0.5 * wet_peak) * 2.0 * sin(PI_D * 100.0 / SR) +
                         0.5 * 2.0 * wet_peak / 240.0;
    /* La cota solo vale si el salto de golpe de la formula anterior la supera
     * de largo. */
    float* jump = tone(total, 100.0, 0.4);
    float* jump_right = tone(total, 100.0, 0.4);
    od = old_delay_new(before);
    old_delay(od, jump, jump_right, (uint32_t)first);
    od->delay_samples = changed;
    old_delay(od, jump + first, jump_right + first, (uint32_t)(total - first));
    const double abrupt = max_step(jump, first - 64u, total);
    if (!(abrupt >= 10.0 * limit)) {
        FAIL("la cota %.5f no discrimina: el salto de golpe es %.5f", limit, abrupt);
    }
    printf("  8: cota de escalon %.5f, salto de golpe %.5f\n", limit, abrupt);
    free(od);
    free(jump);
    free(jump_right);

    for (int which = 0; which < 2; which++) {
        /* Dos cambios seguidos: el segundo llega durante el cruce del primero. */
        for (int twice = 0; twice < 2; twice++) {
            float* y = tone(total, 100.0, 0.4);
            run_echo(which, y, total, before, first, changed, twice ? first + 128u : total, 4321u);
            const double after = max_step(y, first - 64u, total);
            if (after > limit) {
                FAIL("eco %d, cambios %d: escalon %.5f, cota %.5f", which, twice + 1, after, limit);
            }
            free(y);
        }
        /* Tras los dos cambios manda la ultima duracion. */
        float* y = (float*)calloc(total, sizeof(float));
        const size_t impulse = 64u * 900u;
        y[impulse] = 1.0f;
        run_echo(which, y, total, before, first, changed, first + 128u, 4321u);
        if (!(fabsf(y[impulse + 4321u]) > 0.3f)) {
            FAIL("eco %d: tras dos cambios no repite a las 4321 muestras (%g)", which, y[impulse + 4321u]);
        }
        free(y);
    }
}

int main(void) {
    test_resampler();
    test_echo_duration();
    if (failures != 0) {
        fprintf(stderr, "time_pitch_dsp_test: %d fallos\n", failures);
        return 1;
    }
    puts("PASS: time_pitch_dsp_test (remuestreador y duracion del eco)");
    return 0;
}
