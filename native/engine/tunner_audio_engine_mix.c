#include "tunner_audio_engine_internal.h"

static inline void _tunner_biquad_d_step_stereo(
    TunnerBiquadD* bq,
    double in_l,
    double in_r,
    double* out_l,
    double* out_r
) {
    double yl = bq->b0 * in_l + bq->z1_l;
    bq->z1_l = bq->b1 * in_l - bq->a1 * yl + bq->z2_l;
    bq->z2_l = bq->b2 * in_l - bq->a2 * yl;

    double yr = bq->b0 * in_r + bq->z1_r;
    bq->z1_r = bq->b1 * in_r - bq->a1 * yr + bq->z2_r;
    bq->z2_r = bq->b2 * in_r - bq->a2 * yr;

    *out_l = yl;
    *out_r = yr;
}

static inline float _tunner_limiter_band_step(
    TunnerLimiterBand* band,
    float in_l,
    float in_r,
    uint32_t lookahead,
    float ceiling,
    float attack_coeff,
    float release_coeff,
    float* out_delayed_l,
    float* out_delayed_r
) {
    uint32_t pos = band->write_pos;
    float dl = band->left_buf[pos];
    float dr = band->right_buf[pos];
    float outgoing_peak = band->peak_buf[pos];

    float in_peak = fmaxf(fabsf(in_l), fabsf(in_r));
    band->left_buf[pos] = in_l;
    band->right_buf[pos] = in_r;
    band->peak_buf[pos] = in_peak;

    pos++;
    if (pos >= lookahead) pos = 0u;
    band->write_pos = pos;

    if (in_peak >= band->window_max) {
        band->window_max = in_peak;
    } else if (outgoing_peak >= band->window_max) {
        float m = 0.0f;
        for (uint32_t k = 0u; k < lookahead; k++) {
            if (band->peak_buf[k] > m) m = band->peak_buf[k];
        }
        band->window_max = m;
    }

    float target = (band->window_max > ceiling && band->window_max > TUNNER_MIN_DENOM)
                       ? (ceiling / band->window_max)
                       : 1.0f;
    if (target < band->envelope_gain) {
        band->envelope_gain += attack_coeff * (target - band->envelope_gain);
    } else {
        band->envelope_gain += release_coeff * (target - band->envelope_gain);
    }
    float g = _tunner_clamp_f(band->envelope_gain, 0.0f, 1.0f);
    if (outgoing_peak > ceiling && outgoing_peak * g > ceiling) {
        g = ceiling / outgoing_peak;
        band->envelope_gain = g;
    }
    *out_delayed_l = dl;
    *out_delayed_r = dr;
    return g;
}

static void _tunner_limiter_process_multiband(
    TunnerMasterLimiter* lim,
    float ml,
    float mr,
    float ceiling,
    uint32_t lookahead,
    float* out_l,
    float* out_r
) {
    TunnerLimiterCrossover* xo = &lim->crossover;
    double l1_l, l1_r, h1_l, h1_r;
    double low_l, low_r, mid_l, mid_r, high_l, high_r;
    _tunner_biquad_d_step_stereo(&xo->lp1_a, (double)ml, (double)mr, &l1_l, &l1_r);
    _tunner_biquad_d_step_stereo(&xo->lp1_b, l1_l, l1_r, &l1_l, &l1_r);
    _tunner_biquad_d_step_stereo(&xo->ap2_low, l1_l, l1_r, &low_l, &low_r);

    _tunner_biquad_d_step_stereo(&xo->hp1_a, (double)ml, (double)mr, &h1_l, &h1_r);
    _tunner_biquad_d_step_stereo(&xo->hp1_b, h1_l, h1_r, &h1_l, &h1_r);

    _tunner_biquad_d_step_stereo(&xo->lp2_a, h1_l, h1_r, &mid_l, &mid_r);
    _tunner_biquad_d_step_stereo(&xo->lp2_b, mid_l, mid_r, &mid_l, &mid_r);

    _tunner_biquad_d_step_stereo(&xo->hp2_a, h1_l, h1_r, &high_l, &high_r);
    _tunner_biquad_d_step_stereo(&xo->hp2_b, high_l, high_r, &high_l, &high_r);

    float in_l[TUNNER_LIMITER_BANDS] = {(float)low_l, (float)mid_l, (float)high_l};
    float in_r[TUNNER_LIMITER_BANDS] = {(float)low_r, (float)mid_r, (float)high_r};
    float sum_l = 0.0f;
    float sum_r = 0.0f;
    float min_band_g = 1.0f;
    for (uint32_t b = 0u; b < TUNNER_LIMITER_BANDS; b++) {
        float dl = 0.0f;
        float dr = 0.0f;
        float gb = _tunner_limiter_band_step(
            &lim->bands[b],
            in_l[b],
            in_r[b],
            lookahead,
            ceiling,
            lim->attack_coeff,
            lim->release_coeff,
            &dl,
            &dr
        );
        sum_l += dl * gb;
        sum_r += dr * gb;
        if (gb < min_band_g) min_band_g = gb;
    }

    uint32_t pos = lim->write_pos + 1u;
    lim->write_pos = (pos >= lookahead) ? 0u : pos;

    float recomb_peak = fmaxf(fabsf(sum_l), fabsf(sum_r));
    float guard_target = (recomb_peak > ceiling && recomb_peak > TUNNER_MIN_DENOM)
                             ? (ceiling / recomb_peak)
                             : 1.0f;
    if (guard_target < lim->envelope_gain) {
        lim->envelope_gain += lim->attack_coeff * (guard_target - lim->envelope_gain);
    } else {
        lim->envelope_gain += lim->release_coeff * (guard_target - lim->envelope_gain);
    }
    float g_guard = _tunner_clamp_f(lim->envelope_gain, 0.0f, 1.0f);
    if (recomb_peak > ceiling && recomb_peak * g_guard > ceiling) {
        g_guard = ceiling / recomb_peak;
        lim->envelope_gain = g_guard;
        lim->guard_correction_count++;
    }
    float eff_g = g_guard * min_band_g;
    if (eff_g < lim->min_block_gain) lim->min_block_gain = eff_g;

    *out_l = sum_l * g_guard;
    *out_r = sum_r * g_guard;
}

TUNNER_ENGINE_INTERNAL void _tunner_process_chunk(
    TunnerAudioEngine* engine,
    const float* capture_in,
    const float* cap_l,
    const float* cap_r,
    float* stereo_out,
    float* out_l_planar,
    float* out_r_planar,
    uint32_t frames,
    float* track_peaks,
    float* bus_peaks,
    float* master_peak_l,
    float* master_peak_r,
    double* sum_sq_l,
    double* sum_sq_r
) {
    /* 1. Drenar comandos SPSC acumulados al inicio del bloque */
    _tunner_drain_commands(engine);

    /* 1b. Avanzar secuenciador y metronomo sample-accurate una vez por chunk */
    tunner_sequencer_process_with_gain_state(&engine->sequencer, frames, &engine->sequencer_gain_state);

    /* 2. Captura full-duplex -> AEC adaptativo opcional -> anillo SPSC sin bloqueos ni malloc */
    if (atomic_exchange_explicit(&engine->aec_reset_requested, 0, memory_order_acq_rel) != 0) {
        _tunner_engine_aec_reset(&engine->aec_state);
    }
    const int aec_on = atomic_load_explicit(&engine->aec_enabled, memory_order_acquire);
    if (capture_in != NULL || (cap_l != NULL && cap_r != NULL)) {
        TunnerPcmRing* cap = &engine->capture_ring;
        uint32_t w = atomic_load_explicit(&cap->write_idx, memory_order_relaxed);
        uint32_t r = atomic_load_explicit(&cap->read_idx, memory_order_acquire);
        uint32_t free_slots = TUNNER_ENGINE_PCM_RING_FRAMES - (w - r);
        uint32_t to_write = (frames <= free_slots) ? frames : free_slots;
        if (aec_on && to_write > 0u) {
            for (uint32_t i = 0u; i < to_write; i++) {
                float ml = (capture_in != NULL) ? capture_in[i * 2u] : cap_l[i];
                float mr = (capture_in != NULL) ? capture_in[i * 2u + 1u] : cap_r[i];
                engine->aec_state.mic_mono_scratch[i] = 0.5f * (ml + mr);
            }
            _tunner_engine_aec_process_mono(
                &engine->aec_state,
                engine->aec_state.mic_mono_scratch,
                engine->aec_state.out_mono_scratch,
                to_write
            );
            for (uint32_t i = 0u; i < to_write; i++) {
                uint32_t idx = (w + i) & TUNNER_PCM_RING_MASK;
                float clean = engine->aec_state.out_mono_scratch[i];
                cap->left[idx] = clean;
                cap->right[idx] = clean;
            }
        } else {
            for (uint32_t i = 0u; i < to_write; i++) {
                uint32_t idx = (w + i) & TUNNER_PCM_RING_MASK;
                if (capture_in != NULL) {
                    cap->left[idx] = capture_in[i * 2u];
                    cap->right[idx] = capture_in[i * 2u + 1u];
                } else {
                    cap->left[idx] = cap_l[i];
                    cap->right[idx] = cap_r[i];
                }
            }
        }
        if (to_write < frames) {
            atomic_fetch_add_explicit(
                &engine->capture_overruns,
                (uint64_t)(frames - to_write),
                memory_order_relaxed
            );
        }
        atomic_store_explicit(&cap->write_idx, w + to_write, memory_order_release);
    }

    /* 3. Limpiar buffers de buses en float */
    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        memset(engine->buses[b].buf_l, 0, frames * sizeof(float));
        memset(engine->buses[b].buf_r, 0, frames * sizeof(float));
    }

    /* 4. Evaluar mascara de solo en pistas y hacer pull de fuentes -> pistas -> buses */
    int any_track_solo = 0;
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        if (engine->tracks[t].solo) {
            any_track_solo = 1;
            break;
        }
    }

    uint32_t track_active_mask = 0u;
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        TunnerTrack* track = &engine->tracks[t];
        /* Lock-free quiesce check: skip track if control thread is mutating buffers/DSP. */
        if (atomic_load_explicit(&track->rt_quiesce_count, memory_order_acquire) != 0u) {
            memset(track->block_left, 0, frames * sizeof(float));
            memset(track->block_right, 0, frames * sizeof(float));
            continue;
        }
        atomic_fetch_add_explicit(&track->rt_in_flight, 1u, memory_order_seq_cst);
        if (atomic_load_explicit(&track->rt_quiesce_count, memory_order_seq_cst) != 0u) {
            atomic_fetch_sub_explicit(&track->rt_in_flight, 1u, memory_order_release);
            memset(track->block_left, 0, frames * sizeof(float));
            memset(track->block_right, 0, frames * sizeof(float));
            continue;
        }

        uint32_t track_active = atomic_load_explicit(&track->active, memory_order_relaxed);
        uint32_t source_type = atomic_load_explicit(&track->source_type, memory_order_relaxed);
        if (!track_active && source_type == TUNNER_SOURCE_NONE) {
            atomic_fetch_sub_explicit(&track->rt_in_flight, 1u, memory_order_release);
            memset(track->block_left, 0, frames * sizeof(float));
            memset(track->block_right, 0, frames * sizeof(float));
            continue;
        }
        track_active_mask |= (1u << t);

        float* src_l = track->block_left;
        float* src_r = track->block_right;
        int needs_time_pitch =
            (fabsf(track->tempo_ratio - 1.0f) > 0.001f ||
             fabsf(track->pitch_semitones) > 0.01f) &&
            (source_type == TUNNER_SOURCE_DECK_BUFFER ||
             source_type == TUNNER_SOURCE_PCM_RING);

        if (track->paused) {
            memset(src_l, 0, frames * sizeof(float));
            memset(src_r, 0, frames * sizeof(float));
        } else if (needs_time_pitch && track->key_lock && track->wsola != NULL &&
            fabsf(track->tempo_ratio - 1.0f) > 0.001f) {
            uint32_t raw_req = (uint32_t)ceil((double)frames * (double)track->tempo_ratio) + 64u;
            if (raw_req > TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u) {
                raw_req = TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u;
            }
            _tunner_pull_track_source(
                engine,
                track,
                capture_in,
                cap_l,
                cap_r,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req
            );
            uint32_t got = tunner_wsola_process_stereo(
                track->wsola,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req,
                src_l,
                src_r,
                frames,
                (double)track->tempo_ratio
            );
            for (uint32_t i = got; i < frames; i++) {
                src_l[i] = 0.0f;
                src_r[i] = 0.0f;
            }
        } else if (needs_time_pitch && !track->key_lock && track->sinc != NULL) {
            double rate = (double)track->tempo_ratio *
                          pow(2.0, (double)track->pitch_semitones / 12.0);
            uint32_t raw_req = (uint32_t)ceil((double)frames * rate) + 32u;
            if (raw_req > TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u) {
                raw_req = TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u;
            }
            _tunner_pull_track_source(
                engine,
                track,
                capture_in,
                cap_l,
                cap_r,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req
            );
            uint32_t got = tunner_sinc_process_stereo(
                track->sinc,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req,
                src_l,
                src_r,
                frames,
                rate
            );
            for (uint32_t i = got; i < frames; i++) {
                src_l[i] = 0.0f;
                src_r[i] = 0.0f;
            }
        } else {
            _tunner_pull_track_source(
                engine,
                track,
                capture_in,
                cap_l,
                cap_r,
                src_l,
                src_r,
                frames
            );
        }

        atomic_fetch_sub_explicit(&track->rt_in_flight, 1u, memory_order_release);

        /* Cadena de efectos por pista con estado persistente y bypass crossfade */
        tunner_dj_eq_process_stereo(&track->eq, src_l, src_r, frames);
        tunner_bipolar_filter_process_stereo(&track->filter, src_l, src_r, frames);
        tunner_binaural_panner_process_stereo(
            &track->binaural_panner, src_l, src_r, frames
        );
        if (track->delay != NULL && !track->paused) {
            tunner_stereo_delay_process_stereo(track->delay, src_l, src_r, frames);
        }
        if (track->beat_fx != NULL && !track->paused) {
            tunner_dj_beat_fx_process_stereo(track->beat_fx, src_l, src_r, frames);
        }

    }

    const uint32_t split_config = atomic_load_explicit(
        &engine->split_cue_config, memory_order_acquire);
    const int split_enabled = (split_config & 0x80000000u) != 0u;
    if (split_enabled) {
        memset(engine->split_cue_block, 0, frames * sizeof(float));
        if (!engine->split_cue_was_enabled) {
            memset(engine->split_cue_delay, 0, sizeof(engine->split_cue_delay));
        }
    }
    engine->split_cue_was_enabled = split_enabled ? 1u : 0u;

    /* 5. Mezclar con buffers completos disponibles para claves de cualquier índice. */
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        TunnerTrack* track = &engine->tracks[t];
        if ((track_active_mask & (1u << t)) == 0u) {
            continue;
        }
        float audible = (!track->mute && (!any_track_solo || track->solo)) ? 1.0f : 0.0f;
        if (audible != track->audible_ramp.target) {
            _tunner_ramp_set(&track->audible_ramp, audible, engine->dezipper_ms, engine->sample_rate);
        }
        float t_peak = 0.0f;
        const int cue_selected = split_enabled && !track->mute &&
            (split_config & (1u << t)) != 0u;

        for (uint32_t i = 0u; i < frames; i++) {
            if (cue_selected) {
                engine->split_cue_block[i] +=
                    0.5f * (track->block_left[i] + track->block_right[i]);
            }
            float gain = _tunner_ramp_next(&track->gain_ramp) * _tunner_ramp_next(&track->audible_ramp);
            float pan_l = 0.0f;
            float pan_r = 0.0f;
            _tunner_track_pan_next(&track->pan_ramp, &pan_l, &pan_r);

            float sidechain_gain = 1.0f;
            if (track->sidechain_enabled || track->sidechain_envelope > 1e-6f) {
                const TunnerTrack* key = track->sidechain_key_track < TUNNER_ENGINE_MAX_TRACKS
                    ? &engine->tracks[track->sidechain_key_track]
                    : NULL;
                const float key_left = key != NULL ? key->block_left[i] : 0.0f;
                const float key_right = key != NULL ? key->block_right[i] : 0.0f;
                sidechain_gain = _tunner_sidechain_gain_next(track, key_left, key_right);
            }

            float sl = track->block_left[i] * gain * pan_l * sidechain_gain;
            float sr = track->block_right[i] * gain * pan_r * sidechain_gain;

            {
                float al = fabsf(sl);
                float ar = fabsf(sr);
                if (al > t_peak) t_peak = al;
                if (ar > t_peak) t_peak = ar;

                for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
                    float route_gain = _tunner_ramp_next(&track->route_ramp[b]);
                    engine->buses[b].buf_l[i] += sl * route_gain;
                    engine->buses[b].buf_r[i] += sr * route_gain;
                    if (track->send_ramp[b].current > 0.0f ||
                        track->send_ramp[b].remaining > 0u) {
                        float sg = _tunner_ramp_next(&track->send_ramp[b]);
                        engine->buses[b].buf_l[i] += sl * sg;
                        engine->buses[b].buf_r[i] += sr * sg;
                    }
                }
            }
        }

        if (t_peak > track_peaks[t]) {
            track_peaks[t] = t_peak;
        }
    }

    /* 6. Sumar Buses (en float puro sin clipping/tanh) -> Master */
    memset(engine->scratch_master_l, 0, frames * sizeof(float));
    memset(engine->scratch_master_r, 0, frames * sizeof(float));

    int any_bus_solo = 0;
    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        if (engine->buses[b].solo) {
            any_bus_solo = 1;
            break;
        }
    }

    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        TunnerBus* bus = &engine->buses[b];
        if (!bus->active) {
            continue;
        }
        if (bus->reverb != NULL) {
            tunner_freeverb_process_stereo(
                bus->reverb,
                bus->buf_l,
                bus->buf_r,
                bus->buf_l,
                bus->buf_r,
                frames
            );
        }
        float audible = (!bus->mute && (!any_bus_solo || bus->solo)) ? 1.0f : 0.0f;
        if (audible != bus->audible_ramp.target) {
            _tunner_ramp_set(&bus->audible_ramp, audible, engine->dezipper_ms, engine->sample_rate);
        }
        float b_peak = 0.0f;

        for (uint32_t i = 0u; i < frames; i++) {
            float bg = _tunner_ramp_next(&bus->gain_ramp) * _tunner_ramp_next(&bus->audible_ramp);
            float bpl = 1.0f;
            float bpr = 1.0f;
            _tunner_bus_pan_next(&bus->pan_ramp, &bpl, &bpr);

            {
                float bl = bus->buf_l[i] * bg * bpl;
                float br = bus->buf_r[i] * bg * bpr;
                float al = fabsf(bl);
                float ar = fabsf(br);
                if (al > b_peak) b_peak = al;
                if (ar > b_peak) b_peak = ar;

                engine->scratch_master_l[i] += bl;
                engine->scratch_master_r[i] += br;
            }
        }

        if (b_peak > bus_peaks[b]) {
            bus_peaks[b] = b_peak;
        }
    }

    /* 6. Etapa Master: Mono Collapse + Master EQ + Dinamica + Ganancia dB + Limitador Look-Ahead */
    if (engine->master_mono) {
        for (uint32_t i = 0u; i < frames; i++) {
            float mono = 0.5f * (engine->scratch_master_l[i] + engine->scratch_master_r[i]);
            engine->scratch_master_l[i] = mono;
            engine->scratch_master_r[i] = mono;
        }
    }
    tunner_dj_eq_process_stereo(&engine->master_eq, engine->scratch_master_l, engine->scratch_master_r, frames);

    TunnerMasterLimiter* lim = &engine->limiter;
    float ceiling = lim->ceiling_linear;
    uint32_t lookahead = lim->lookahead_samples;
    int master_cap_on = atomic_load_explicit(&engine->master_capture_enabled, memory_order_acquire);
    TunnerMasterPcmRing* m_ring = &engine->master_capture_ring;
    uint32_t m_w = 0u;
    uint32_t m_avail_write = 0u;
    uint32_t m_written = 0u;
    if (master_cap_on) {
        m_w = atomic_load_explicit(&m_ring->write_idx, memory_order_relaxed);
        uint32_t m_r = atomic_load_explicit(&m_ring->read_idx, memory_order_acquire);
        m_avail_write = TUNNER_ENGINE_MASTER_RING_FRAMES - (m_w - m_r);
    }

    float master_audible = engine->master_mute ? 0.0f : 1.0f;
    if (master_audible != engine->master_audible_ramp.target) {
        _tunner_ramp_set(&engine->master_audible_ramp, master_audible, engine->dezipper_ms, engine->sample_rate);
    }
    for (uint32_t i = 0u; i < frames; i++) {
        float mg = _tunner_ramp_next(&engine->master_gain_ramp) * _tunner_ramp_next(&engine->master_audible_ramp);
        float ml = engine->scratch_master_l[i] * mg;
        float mr = engine->scratch_master_r[i] * mg;

        _tunner_master_dynamics_process_sample(&engine->master_comp, &ml, &mr);

        if (!isfinite(ml)) ml = 0.0f;
        if (!isfinite(mr)) mr = 0.0f;

        float out_l = ml;
        float out_r = mr;

        if (lim->enabled && lookahead > 0u) {
            if (lim->multiband_enabled) {
                _tunner_limiter_process_multiband(
                    lim, ml, mr, ceiling, lookahead, &out_l, &out_r
                );
            } else {
                uint32_t pos = lim->write_pos;
                float delayed_l = lim->left_buf[pos];
                float delayed_r = lim->right_buf[pos];
                float outgoing_peak = lim->peak_buf[pos];

                float in_peak = fmaxf(fabsf(ml), fabsf(mr));
                lim->left_buf[pos] = ml;
                lim->right_buf[pos] = mr;
                lim->peak_buf[pos] = in_peak;

                pos++;
                if (pos >= lookahead) {
                    pos = 0u;
                }
                lim->write_pos = pos;

                if (in_peak >= lim->window_max) {
                    lim->window_max = in_peak;
                } else if (outgoing_peak >= lim->window_max) {
                    float m = 0.0f;
                    for (uint32_t k = 0u; k < lookahead; k++) {
                        if (lim->peak_buf[k] > m) {
                            m = lim->peak_buf[k];
                        }
                    }
                    lim->window_max = m;
                }

                float target_gain = (lim->window_max > ceiling && lim->window_max > TUNNER_MIN_DENOM)
                                        ? (ceiling / lim->window_max)
                                        : 1.0f;

                if (target_gain < lim->envelope_gain) {
                    lim->envelope_gain +=
                        lim->attack_coeff * (target_gain - lim->envelope_gain);
                } else {
                    lim->envelope_gain +=
                        lim->release_coeff * (target_gain - lim->envelope_gain);
                }

                float g = lim->envelope_gain;
                if (outgoing_peak > ceiling && outgoing_peak * g > ceiling) {
                    g = ceiling / outgoing_peak;
                    lim->envelope_gain = g;
                }
                if (g < lim->min_block_gain) {
                    lim->min_block_gain = g;
                }

                out_l = delayed_l * g;
                out_r = delayed_r * g;
            }
        }

        float physical_l = out_l;
        float physical_r = out_r;
        if (split_enabled) {
            float cue = engine->split_cue_block[i];
            if (lim->enabled && lookahead > 0u) {
                /* Match the master limiter's lookahead using its previous slot. */
                uint32_t cue_pos = (lim->write_pos + lookahead - 1u) % lookahead;
                float delayed_cue = engine->split_cue_delay[cue_pos];
                engine->split_cue_delay[cue_pos] = cue;
                cue = delayed_cue;
            }
            physical_l = isfinite(cue) ? fmaxf(-1.0f, fminf(1.0f, cue)) : 0.0f;
            physical_r = 0.5f * (out_l + out_r);
        }
        if (stereo_out != NULL) {
            stereo_out[i * 2u] = physical_l;
            stereo_out[i * 2u + 1u] = physical_r;
        }
        if (out_l_planar != NULL && out_r_planar != NULL) {
            out_l_planar[i] = physical_l;
            out_r_planar[i] = physical_r;
        }
        if (master_cap_on && m_written < m_avail_write) {
            uint32_t m_idx = (m_w + m_written) & TUNNER_MASTER_RING_MASK;
            m_ring->left[m_idx] = out_l;
            m_ring->right[m_idx] = out_r;
            m_written++;
        }
        if (aec_on && i < TUNNER_ENGINE_AEC_MAX_BLOCK) {
            engine->aec_state.last_master_mono[i] = 0.5f * (out_l + out_r);
        }

        float al = fabsf(out_l);
        float ar = fabsf(out_r);
        if (al > *master_peak_l) *master_peak_l = al;
        if (ar > *master_peak_r) *master_peak_r = ar;
        *sum_sq_l += (double)out_l * (double)out_l;
        *sum_sq_r += (double)out_r * (double)out_r;
    }

    if (master_cap_on && m_written > 0u) {
        atomic_store_explicit(&m_ring->write_idx, m_w + m_written, memory_order_release);
    }
    if (aec_on) {
        engine->aec_state.last_master_frames =
            (frames <= TUNNER_ENGINE_AEC_MAX_BLOCK) ? frames : TUNNER_ENGINE_AEC_MAX_BLOCK;
    }
}

#if TUNNER_HAS_MINIAUDIO
TUNNER_ENGINE_INTERNAL void _tunner_ma_duplex_callback(
    ma_device* pDevice,
    void* pOutput,
    const void* pInput,
    ma_uint32 frameCount
) {
    TunnerAudioEngine* engine = (TunnerAudioEngine*)pDevice->pUserData;
    if (engine == NULL) {
        if (pOutput != NULL) {
            memset(pOutput, 0, (size_t)frameCount * 2u * sizeof(float));
        }
        return;
    }
    tunner_engine_render_block(
        engine,
        (const float*)pInput,
        (float*)pOutput,
        (uint32_t)frameCount
    );
}
#endif

/* ============================================================================
 * Ciclo de vida (asignacion unica en tunner_engine_create / free en destroy)
 * ========================================================================== */
