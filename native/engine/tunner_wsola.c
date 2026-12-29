#include "tunner_dj_fx_internal.h"
#include <stdlib.h>
#include <string.h>

/* ============================================================================
 * Time-Stretch WSOLA (Waveform Similarity Overlap-Add)
 * ========================================================================== */

TUNNER_FX_EXPORT TunnerWsolaStretcher* tunner_wsola_create(uint32_t sample_rate) {
    TunnerWsolaStretcher* w = (TunnerWsolaStretcher*)calloc(1, sizeof(TunnerWsolaStretcher));
    if (w != NULL) {
        tunner_wsola_init(w, sample_rate);
    }
    return w;
}

TUNNER_FX_EXPORT void tunner_wsola_destroy(TunnerWsolaStretcher* w) {
    free(w);
}

TUNNER_FX_EXPORT void tunner_wsola_init(
    TunnerWsolaStretcher* w,
    uint32_t sample_rate
) {
    if (w == NULL) return;
    memset(w, 0, sizeof(*w));
    w->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    for (uint32_t i = 0u; i < TUNNER_FX_WSOLA_WIN_SIZE; i++) {
        w->hann[i] = 0.5f * (1.0f - cosf(TUNNER_FX_TWO_PI_F * (float)i / (float)TUNNER_FX_WSOLA_WIN_SIZE));
    }
}

TUNNER_FX_EXPORT void tunner_wsola_reset(TunnerWsolaStretcher* w) {
    if (w == NULL) return;
    w->in_count = 0u;
    w->out_read_idx = 0u;
    w->out_avail = 0u;
    w->next_analysis_pos = 0.0;
    w->initialized = 0;
}

static inline double _fx_wsola_clamp_ratio(double ratio) {
    if (!isfinite(ratio) || ratio < TUNNER_FX_WSOLA_MIN_RATIO) {
        return TUNNER_FX_WSOLA_MIN_RATIO;
    }
    return ratio > TUNNER_FX_WSOLA_MAX_RATIO ? TUNNER_FX_WSOLA_MAX_RATIO : ratio;
}

static inline uint32_t _fx_wsola_advance(double ratio) {
    return (uint32_t)llround((double)TUNNER_FX_WSOLA_HOP_SYNTH * ratio);
}

/* Muestras que una trama necesita desde su posicion nominal. Las posteriores a
 * la primera incluyen el avance completo, que la busqueda de transitorios
 * recorre: asi el resultado no depende de cuantas haya de mas en el bufer. */
static inline uint32_t _fx_wsola_frame_need(int first_frame, double ratio) {
    if (first_frame) return TUNNER_FX_WSOLA_WIN_SIZE;
    const uint32_t search = TUNNER_FX_WSOLA_WIN_SIZE + TUNNER_FX_WSOLA_TOLERANCE;
    const uint32_t advance = _fx_wsola_advance(ratio);
    return advance > search ? advance : search;
}

TUNNER_FX_EXPORT uint32_t tunner_wsola_input_needed(
    const TunnerWsolaStretcher* w,
    uint32_t out_frames,
    double tempo_ratio
) {
    if (w == NULL || out_frames <= w->out_avail) return 0u;
    tempo_ratio = _fx_wsola_clamp_ratio(tempo_ratio);
    const uint32_t hop = TUNNER_FX_WSOLA_HOP_SYNTH;
    const uint32_t hops = (out_frames - w->out_avail + hop - 1u) / hop;
    const int64_t need =
        llround(w->next_analysis_pos +
                (double)(hops - 1u) * (double)hop * tempo_ratio) +
        (int64_t)_fx_wsola_frame_need(!w->initialized && hops == 1u, tempo_ratio) -
        (int64_t)w->in_count;
    return need > 0 ? (uint32_t)need : 0u;
}

static int32_t _fx_wsola_find_best_delta(
    const float* in_l,
    const float* in_r,
    uint32_t in_count,
    const float* ref_l,
    const float* ref_r,
    int32_t nom_pos
) {
    const int32_t hop = (int32_t)TUNNER_FX_WSOLA_HOP_SYNTH;
    const int32_t win = (int32_t)TUNNER_FX_WSOLA_WIN_SIZE;
    const int32_t tol = (int32_t)TUNNER_FX_WSOLA_TOLERANCE;

    int32_t d_min = -tol;
    int32_t d_max = tol;
    if (nom_pos + d_min < 0) d_min = -nom_pos;
    if (nom_pos + d_max + win > (int32_t)in_count) {
        d_max = (int32_t)in_count - win - nom_pos;
    }
    if (d_min > d_max) return 0;

    double ref_energy = 0.0;
    for (int32_t k = 0; k < hop; k += 4) {
        double ref_left = (double)ref_l[k];
        double ref_right = (double)ref_r[k];
        ref_energy += ref_left * ref_left + ref_right * ref_right;
    }
    if (ref_energy < 1e-12) return 0;

    /* Busqueda gruesa paso 4 */
    int32_t best_d = 0;
    double best_score = -1e30;
    for (int32_t d = d_min; d <= d_max; d += 4) {
        const float* cand = in_l + nom_pos + d;
        const float* cand_r = in_r + nom_pos + d;
        double dot = 0.0;
        double ce = 0.0;
        for (int32_t k = 0; k < hop; k += 4) {
            double left = (double)cand[k];
            double right = (double)cand_r[k];
            dot += left * (double)ref_l[k] + right * (double)ref_r[k];
            ce += left * left + right * right;
        }
        double score = dot / (sqrt(ce * ref_energy) + 1e-12);
        if (score > best_score) {
            best_score = score;
            best_d = d;
        }
    }

    /* Busqueda fina alrededor del mejor candidato */
    int32_t f_min = best_d - 4;
    int32_t f_max = best_d + 4;
    if (f_min < d_min) f_min = d_min;
    if (f_max > d_max) f_max = d_max;

    ref_energy = 0.0;
    for (int32_t k = 0; k < hop; k++) {
        double ref_left = (double)ref_l[k];
        double ref_right = (double)ref_r[k];
        ref_energy += ref_left * ref_left + ref_right * ref_right;
    }

    best_score = -1e30;
    for (int32_t d = f_min; d <= f_max; d++) {
        const float* cand = in_l + nom_pos + d;
        const float* cand_r = in_r + nom_pos + d;
        double dot = 0.0;
        double ce = 0.0;
        for (int32_t k = 0; k < hop; k++) {
            double left = (double)cand[k];
            double right = (double)cand_r[k];
            dot += left * (double)ref_l[k] + right * (double)ref_r[k];
            ce += left * left + right * right;
        }
        double score = dot / (sqrt(ce * ref_energy) + 1e-12);
        if (score > best_score) {
            best_score = score;
            best_d = d;
        }
    }
    return best_d;
}

static int _fx_wsola_find_transient(
    const float* in_l,
    const float* in_r,
    uint32_t in_count,
    uint32_t start,
    uint32_t end,
    uint32_t* transient_pos
) {
    if (in_l == NULL || in_r == NULL || transient_pos == NULL ||
        start >= end || end > in_count || start >= in_count) {
        return 0;
    }

    double derivative_energy = 0.0;
    double peak_derivative_energy = 0.0;
    uint32_t peak_pos = start;
    uint32_t derivative_count = 0u;
    uint32_t first = (start > 0u) ? start : 1u;
    for (uint32_t i = first; i < end; ++i) {
        double dl = (double)in_l[i] - (double)in_l[i - 1u];
        double dr = (double)in_r[i] - (double)in_r[i - 1u];
        double derivative_squared = dl * dl + dr * dr;
        derivative_energy += derivative_squared;
        derivative_count++;
        if (derivative_squared > peak_derivative_energy) {
            peak_derivative_energy = derivative_squared;
            peak_pos = i;
        }
    }
    if (derivative_count == 0u) return 0;

    double rms_derivative_energy = derivative_energy / (double)derivative_count;
    /* For a steady sinusoid, the stereo derivative-vector peak/RMS ratio is
     * about sqrt(2). A ratio of 6 (15.6 dB) rejects periodic content while
     * retaining abrupt musical attacks in either channel. */
    if (rms_derivative_energy <= 1e-24 ||
        peak_derivative_energy <=
            TUNNER_FX_WSOLA_TRANSIENT_PEAK_TO_RMS *
                TUNNER_FX_WSOLA_TRANSIENT_PEAK_TO_RMS * rms_derivative_energy) {
        return 0;
    }
    *transient_pos = peak_pos;
    return 1;
}

static void _fx_wsola_compact_input(TunnerWsolaStretcher* w) {
    uint32_t keep_from = (w->next_analysis_pos > (double)TUNNER_FX_WSOLA_TOLERANCE)
                             ? (uint32_t)floor(w->next_analysis_pos - (double)TUNNER_FX_WSOLA_TOLERANCE)
                             : 0u;
    if (keep_from > 0u && keep_from < w->in_count) {
        uint32_t rem = w->in_count - keep_from;
        memmove(w->in_l, w->in_l + keep_from, rem * sizeof(float));
        memmove(w->in_r, w->in_r + keep_from, rem * sizeof(float));
        w->in_count = rem;
        w->next_analysis_pos -= (double)keep_from;
    } else if (keep_from >= w->in_count) {
        w->next_analysis_pos -= (double)w->in_count;
        w->in_count = 0u;
    }
}

TUNNER_FX_EXPORT uint32_t tunner_wsola_process_stereo(
    TunnerWsolaStretcher* w,
    const float* in_l,
    const float* in_r,
    uint32_t in_frames,
    float* out_l,
    float* out_r,
    uint32_t max_out_frames,
    double tempo_ratio
) {
    if (w == NULL || out_l == NULL || max_out_frames == 0u) return 0u;
    tempo_ratio = _fx_wsola_clamp_ratio(tempo_ratio);

    const uint32_t win = TUNNER_FX_WSOLA_WIN_SIZE;
    const uint32_t hop = TUNNER_FX_WSOLA_HOP_SYNTH;
    const uint32_t tol = TUNNER_FX_WSOLA_TOLERANCE;

    uint32_t in_offset = 0u;
    uint32_t total_out = 0u;

    while (total_out < max_out_frames) {
        /* 1. Rellenar buffer de entrada disponible */
        while (in_offset < in_frames && w->in_count < TUNNER_FX_WSOLA_BUF_LEN) {
            w->in_l[w->in_count] = (in_l != NULL) ? tunner_fx_sanitize_f(in_l[in_offset]) : 0.0f;
            w->in_r[w->in_count] = (in_r != NULL) ? tunner_fx_sanitize_f(in_r[in_offset]) : w->in_l[w->in_count];
            w->in_count++;
            in_offset++;
        }

        /* 2. Sintetizar tramas WSOLA mientras haya suficientes muestras de entrada */
        while (w->out_avail + hop <= TUNNER_FX_WSOLA_BUF_LEN) {
            int32_t nom = (int32_t)llround(w->next_analysis_pos);
            if (nom < 0) nom = 0;
            uint32_t needed = (uint32_t)nom +
                              _fx_wsola_frame_need(!w->initialized, tempo_ratio);
            if (needed > w->in_count) {
                break;
            }

            int32_t opt = nom;
            int is_first_frame = 0;
            if (!w->initialized) {
                w->initialized = 1;
                is_first_frame = 1;
                opt = 0;
            } else {
                uint32_t analysis_advance = _fx_wsola_advance(tempo_ratio);
                uint32_t transient_pos = 0u;
                uint32_t transient_end = (uint32_t)nom + analysis_advance;
                if (transient_end > w->in_count) transient_end = w->in_count;

                int32_t delta;
                if (_fx_wsola_find_transient(
                        w->in_l,
                        w->in_r,
                        w->in_count,
                        (uint32_t)nom,
                        transient_end,
                        &transient_pos
                    )) {
                    /* Map the attack into the output hop's nominal time. Clamp
                     * to the existing WSOLA search tolerance to preserve the
                     * processor's bounded lookahead and callback work. */
                    double output_offset =
                        ((double)transient_pos - (double)nom) / tempo_ratio;
                    int32_t anchored_pos = (int32_t)llround((double)transient_pos - output_offset);
                    delta = anchored_pos - nom;
                    if (delta < -(int32_t)tol) delta = -(int32_t)tol;
                    if (delta > (int32_t)tol) delta = (int32_t)tol;
                } else {
                    delta = _fx_wsola_find_best_delta(
                        w->in_l,
                        w->in_r,
                        w->in_count,
                        w->ref_l,
                        w->ref_r,
                        nom
                    );
                }
                opt = nom + delta;
                if (opt < 0) opt = 0;
                if ((uint32_t)opt + win > w->in_count) {
                    opt = (int32_t)(w->in_count - win);
                }
            }

            /* Emision de hop muestras OLA hacia FIFO de salida */
            if (w->out_read_idx > 0u && w->out_avail > 0u) {
                memmove(w->out_l, w->out_l + w->out_read_idx, w->out_avail * sizeof(float));
                memmove(w->out_r, w->out_r + w->out_read_idx, w->out_avail * sizeof(float));
                w->out_read_idx = 0u;
            } else if (w->out_avail == 0u) {
                w->out_read_idx = 0u;
            }

            for (uint32_t i = 0u; i < hop; i++) {
                float sl = is_first_frame
                               ? w->in_l[i]
                               : (w->ola_l[i] + w->in_l[opt + (int32_t)i] * w->hann[i]);
                float sr = is_first_frame
                               ? w->in_r[i]
                               : (w->ola_r[i] + w->in_r[opt + (int32_t)i] * w->hann[i]);
                w->out_l[w->out_avail + i] = sl;
                w->out_r[w->out_avail + i] = sr;

                /* Guardar cola de solapamiento y referencia de continuacion natural */
                uint32_t tail_idx = (uint32_t)opt + hop + i;
                w->ola_l[i] = w->in_l[tail_idx] * w->hann[hop + i];
                w->ola_r[i] = w->in_r[tail_idx] * w->hann[hop + i];
                w->ref_l[i] = w->in_l[tail_idx];
                w->ref_r[i] = w->in_r[tail_idx];
            }
            w->out_avail += hop;
            w->next_analysis_pos += (double)hop * tempo_ratio;
            _fx_wsola_compact_input(w);
        }

        /* 3. Copiar muestras listas hacia los buffers de salida del invocador */
        uint32_t to_copy = max_out_frames - total_out;
        if (to_copy > w->out_avail) to_copy = w->out_avail;
        if (to_copy > 0u) {
            memcpy(out_l + total_out, w->out_l + w->out_read_idx, to_copy * sizeof(float));
            if (out_r != NULL) {
                memcpy(out_r + total_out, w->out_r + w->out_read_idx, to_copy * sizeof(float));
            }
            w->out_read_idx += to_copy;
            w->out_avail -= to_copy;
            total_out += to_copy;
        } else if (in_offset >= in_frames) {
            break;
        }
    }

    return total_out;
}

TUNNER_FX_EXPORT uint32_t tunner_wsola_stretch_mono(
    const float* in_samples,
    uint32_t in_frames,
    float* out_samples,
    uint32_t max_out_frames,
    double tempo_ratio,
    uint32_t sample_rate
) {
    if (in_samples == NULL || out_samples == NULL || in_frames == 0u || max_out_frames == 0u) {
        return 0u;
    }
    TunnerWsolaStretcher* w = tunner_wsola_create(sample_rate);
    if (w == NULL) return 0u;

    uint32_t written = tunner_wsola_process_stereo(
        w,
        in_samples,
        NULL,
        in_frames,
        out_samples,
        NULL,
        max_out_frames,
        tempo_ratio
    );

    /* Vaciar cola final agregando silencio de ventana */
    if (written < max_out_frames) {
        float tail_zeros[TUNNER_FX_WSOLA_WIN_SIZE + TUNNER_FX_WSOLA_TOLERANCE];
        memset(tail_zeros, 0, sizeof(tail_zeros));
        written += tunner_wsola_process_stereo(
            w,
            tail_zeros,
            NULL,
            TUNNER_FX_WSOLA_WIN_SIZE + TUNNER_FX_WSOLA_TOLERANCE,
            out_samples + written,
            NULL,
            max_out_frames - written,
            tempo_ratio
        );
    }

    tunner_wsola_destroy(w);
    return written;
}
