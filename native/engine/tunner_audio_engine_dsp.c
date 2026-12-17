#include "tunner_audio_engine_internal.h"



TUNNER_ENGINE_INTERNAL uint32_t _tunner_float_to_bits(float v) {
    uint32_t bits = 0u;
    memcpy(&bits, &v, sizeof(uint32_t));
    return bits;
}

TUNNER_ENGINE_INTERNAL float _tunner_bits_to_float(uint32_t bits) {
    float v = 0.0f;
    memcpy(&v, &bits, sizeof(float));
    return v;
}

TUNNER_ENGINE_INTERNAL void _tunner_poly_trigger_note(
    TunnerAudioEngine* engine,
    float frequency_hz,
    uint32_t duration_ms,
    float gain
) {
    if (!isfinite(frequency_hz) || frequency_hz <= 20.0f || frequency_hz >= 20000.0f) {
        return;
    }
    float safe_gain = _tunner_clamp_f(gain, 0.0f, 1.0f);
    if (safe_gain <= 0.001f) {
        return;
    }

    int slot_idx = -1;
    for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
        if (!engine->poly_voices[v].active) {
            slot_idx = (int)v;
            break;
        }
    }
    if (slot_idx < 0) {
        /* Robo de voz: preferir voces en release o menor amplitud */
        float min_env = 1e9f;
        uint64_t max_age = 0ull;
        for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
            TunnerPolyNoteVoice* pv = &engine->poly_voices[v];
            if (pv->stage == 4u && pv->env < min_env) {
                min_env = pv->env;
                slot_idx = (int)v;
            }
        }
        if (slot_idx < 0) {
            slot_idx = 0;
            for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
                if (engine->poly_voices[v].age_samples >= max_age) {
                    max_age = engine->poly_voices[v].age_samples;
                    slot_idx = (int)v;
                }
            }
        }
    }

    uint32_t sr = (engine->sample_rate > 0u) ? engine->sample_rate : 48000u;
    uint32_t safe_dur_ms = (duration_ms < 20u) ? 20u : duration_ms;
    double dur_sec = (double)safe_dur_ms * 0.001;
    double atk_sec = (dur_sec * 0.15 < 0.015) ? (dur_sec * 0.15) : 0.015;
    double dec_sec = (dur_sec * 0.20 < 0.035) ? (dur_sec * 0.20) : 0.035;
    double rel_sec = (dur_sec * 0.20 < 0.025) ? (dur_sec * 0.20) : 0.025;
    if (atk_sec < 0.002) atk_sec = 0.002;
    if (rel_sec < 0.002) rel_sec = 0.002;

    uint32_t atk_samples = (uint32_t)lround(atk_sec * (double)sr);
    uint32_t dec_samples = (uint32_t)lround(dec_sec * (double)sr);
    uint32_t rel_samples = (uint32_t)lround(rel_sec * (double)sr);
    uint32_t total_samples = (uint32_t)lround(dur_sec * (double)sr);
    if (atk_samples < 1u) atk_samples = 1u;
    if (dec_samples < 1u) dec_samples = 1u;
    if (rel_samples < 1u) rel_samples = 1u;

    uint32_t hold_samples = 0u;
    if (total_samples > atk_samples + dec_samples + rel_samples) {
        hold_samples = total_samples - atk_samples - dec_samples - rel_samples;
    }

    TunnerPolyNoteVoice* pv = &engine->poly_voices[slot_idx];
    pv->active = 1u;
    pv->stage = 1u;
    pv->remaining_sustain_samples = hold_samples;
    pv->age_samples = 0ull;
    pv->phase = 0.0;
    pv->phase_inc = ((double)TUNNER_TWO_PI_F * (double)frequency_hz) / (double)sr;
    pv->env = 0.0f;
    pv->sustain_level = 0.85f;
    pv->attack_step = 1.0f / (float)atk_samples;
    pv->decay_step = (1.0f - pv->sustain_level) / (float)dec_samples;
    pv->release_step = pv->sustain_level / (float)rel_samples;
    pv->gain = safe_gain * 0.35f;
}

TUNNER_ENGINE_INTERNAL void _tunner_poly_stop_all(TunnerAudioEngine* engine) {
    uint32_t sr = (engine->sample_rate > 0u) ? engine->sample_rate : 48000u;
    float panic_samples = 0.002f * (float)sr;
    if (panic_samples < 1.0f) panic_samples = 1.0f;
    for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
        TunnerPolyNoteVoice* pv = &engine->poly_voices[v];
        if (pv->active) {
            pv->stage = 4u;
            pv->release_step = (pv->env > 0.0f) ? (pv->env / panic_samples) : 1.0f;
        }
    }
}

TUNNER_ENGINE_INTERNAL void _tunner_pull_poly_synth(
    TunnerAudioEngine* engine,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    memset(out_l, 0, frames * sizeof(float));
    memset(out_r, 0, frames * sizeof(float));

    for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
        TunnerPolyNoteVoice* pv = &engine->poly_voices[v];
        if (!pv->active) continue;

        for (uint32_t i = 0u; i < frames; i++) {
            if (!pv->active) break;

            switch (pv->stage) {
                case 1u:
                    pv->env += pv->attack_step;
                    if (pv->env >= 1.0f) {
                        pv->env = 1.0f;
                        pv->stage = 2u;
                    }
                    break;
                case 2u:
                    pv->env -= pv->decay_step;
                    if (pv->env <= pv->sustain_level) {
                        pv->env = pv->sustain_level;
                        pv->stage = (pv->remaining_sustain_samples > 0u) ? 3u : 4u;
                    }
                    break;
                case 3u:
                    if (pv->remaining_sustain_samples > 0u) {
                        pv->remaining_sustain_samples--;
                    } else {
                        pv->stage = 4u;
                    }
                    break;
                case 4u:
                default:
                    pv->env -= pv->release_step;
                    if (pv->env <= 0.0f) {
                        pv->env = 0.0f;
                        pv->active = 0u;
                        pv->stage = 0u;
                        continue;
                    }
                    break;
            }

            /* Sintesis armonica aditiva coincidente con PcmWavSynthesizer */
            double ph = pv->phase;
            float sig = (float)(0.72 * sin(ph) + 0.20 * sin(2.0 * ph) + 0.08 * sin(3.0 * ph));
            float sample = sig * pv->env * pv->gain;
            out_l[i] += sample;
            out_r[i] += sample;

            ph += pv->phase_inc;
            if (ph >= (double)TUNNER_TWO_PI_F) {
                ph -= (double)TUNNER_TWO_PI_F;
            }
            pv->phase = ph;
            pv->age_samples++;
        }
    }
}


TUNNER_ENGINE_INTERNAL void _tunner_pull_pcm_clips(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    memset(out_l, 0, frames * sizeof(float));
    memset(out_r, 0, frames * sizeof(float));

    uint32_t sr = (engine->sample_rate > 0u) ? engine->sample_rate : 48000u;

    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        TunnerPcmClipSlot* slot = &engine->clip_slots[s];
        uint32_t st = atomic_load_explicit(&slot->state, memory_order_acquire);
        if (st == TUNNER_CLIP_FREE || st == TUNNER_CLIP_FINISHED) {
            continue;
        }
        if (slot->track_index != track_index) {
            continue;
        }
        if (st == TUNNER_CLIP_READY) {
            uint32_t expected = TUNNER_CLIP_READY;
            if (atomic_compare_exchange_strong_explicit(
                    &slot->state,
                    &expected,
                    TUNNER_CLIP_PLAYING,
                    memory_order_acq_rel,
                    memory_order_acquire)) {
                st = TUNNER_CLIP_PLAYING;
            } else {
                st = expected;
            }
        }
        if (st == TUNNER_CLIP_FREE || st == TUNNER_CLIP_FINISHED) {
            continue;
        }
        if (slot->left == NULL || slot->frame_count == 0u) {
            atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
            continue;
        }

        if (atomic_exchange_explicit(&slot->seek_pending, 0u, memory_order_acq_rel) != 0u) {
            uint32_t target = atomic_load_explicit(&slot->seek_frame, memory_order_acquire);
            if (target >= slot->frame_count) {
                target = slot->frame_count - 1u;
            }
            slot->playhead_pos = (double)target;
        }

        if (atomic_load_explicit(&slot->paused, memory_order_acquire) != 0u) {
            if (st == TUNNER_CLIP_STOPPING) {
                atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
            }
            continue;
        }

        float gain = _tunner_clamp_f(
            _tunner_bits_to_float(atomic_load_explicit(&slot->gain_bits, memory_order_relaxed)),
            0.0f,
            2.0f
        );
        if (gain != slot->gain_ramp.target) {
            _tunner_ramp_set(&slot->gain_ramp, gain, engine->dezipper_ms, sr);
        }
        float rate = _tunner_clamp_f(
            _tunner_bits_to_float(atomic_load_explicit(&slot->rate_bits, memory_order_relaxed)),
            0.25f,
            4.0f
        );
        double src_sr = (slot->source_sample_rate > 0u) ? (double)slot->source_sample_rate : (double)sr;
        double step = (src_sr / (double)sr) * (double)rate;
        uint32_t n = slot->frame_count;
        const float* buf_l = slot->left;
        const float* buf_r = (slot->right != NULL) ? slot->right : slot->left;

        for (uint32_t i = 0u; i < frames; i++) {
            if (st == TUNNER_CLIP_STOPPING) {
                slot->fade_env -= slot->fade_step;
                if (slot->fade_env <= 0.0f) {
                    slot->fade_env = 0.0f;
                    atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
                    st = TUNNER_CLIP_FINISHED;
                    break;
                }
            } else if (slot->fade_env < 1.0f) {
                slot->fade_env += slot->fade_step;
                if (slot->fade_env > 1.0f) {
                    slot->fade_env = 1.0f;
                }
            }

            if (slot->playhead_pos >= (double)n) {
                if (slot->loop) {
                    slot->playhead_pos = fmod(slot->playhead_pos, (double)n);
                } else {
                    atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
                    st = TUNNER_CLIP_FINISHED;
                    break;
                }
            }

            float sl = 0.0f;
            float sr_s = 0.0f;
            tunner_clip_resampler_sample_stereo(
                engine->clip_resampler,
                buf_l,
                buf_r,
                n,
                slot->playhead_pos,
                slot->loop,
                step,
                &sl,
                &sr_s
            );
            float env_g = _tunner_ramp_next(&slot->gain_ramp) * slot->fade_env;

            out_l[i] += sl * env_g;
            out_r[i] += sr_s * env_g;

            slot->playhead_pos += step;
        }
    }
}







TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_init(TunnerMasterDynamics* comp, uint32_t sample_rate) {
    comp->bypassed = 0u;
    comp->threshold_db = 0.0f;
    comp->ratio = 2.0f;
    comp->attack_ms = 10.0f;
    comp->release_ms = 100.0f;
    comp->sample_rate = sample_rate > 0 ? sample_rate : 44100u;
    comp->envelope = 0.0f;
    comp->current_gr_db = 0.0f;
    float attack_samples = fmaxf(1.0f, (comp->attack_ms * 0.001f * (float)comp->sample_rate));
    float release_samples = fmaxf(1.0f, (comp->release_ms * 0.001f * (float)comp->sample_rate));
    comp->alpha_attack = expf(-1.0f / attack_samples);
    comp->alpha_release = expf(-1.0f / release_samples);
}

TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_set_threshold(TunnerMasterDynamics* comp, float db) {
    comp->threshold_db = _tunner_clamp_f(db, -30.0f, 0.0f);
}

TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_set_ratio(TunnerMasterDynamics* comp, float ratio) {
    comp->ratio = _tunner_clamp_f(ratio, 1.0f, 20.0f);
}

TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_set_bypass(TunnerMasterDynamics* comp, uint32_t bypassed) {
    comp->bypassed = bypassed ? 1u : 0u;
}



TUNNER_ENGINE_INTERNAL void _tunner_ramp_init(TunnerRamp* r, float value) {
    r->current = value;
    r->target = value;
    r->step = 0.0f;
    r->remaining = 0u;
}

TUNNER_ENGINE_INTERNAL void _tunner_ramp_set(
    TunnerRamp* r,
    float target,
    float ramp_ms,
    uint32_t sample_rate
) {
    if (!isfinite(target)) return;
    if (!isfinite(ramp_ms) || ramp_ms <= 0.0f || sample_rate == 0u) {
        r->current = target;
        r->target = target;
        r->step = 0.0f;
        r->remaining = 0u;
        return;
    }
    long rounded = lroundf(ramp_ms * 0.001f * (float)sample_rate);
    uint32_t samples = (rounded > 1L) ? (uint32_t)rounded : 1u;
    r->target = target;
    r->step = (target - r->current) / (float)samples;
    r->remaining = samples;
}



TUNNER_ENGINE_INTERNAL void _tunner_track_pan_init(TunnerPanRamp* p, float pan) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    float theta = ((clamped + 1.0f) * 0.5f) * (TUNNER_PI_F * 0.5f);
    _tunner_ramp_init(&p->angle_ramp, theta);
    p->cached_l = cosf(theta);
    p->cached_r = sinf(theta);
}

TUNNER_ENGINE_INTERNAL void _tunner_track_pan_set(
    TunnerPanRamp* p,
    float pan,
    float ramp_ms,
    uint32_t sample_rate
) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    float theta = ((clamped + 1.0f) * 0.5f) * (TUNNER_PI_F * 0.5f);
    _tunner_ramp_set(&p->angle_ramp, theta, ramp_ms, sample_rate);
    if (p->angle_ramp.remaining == 0u) {
        p->cached_l = cosf(theta);
        p->cached_r = sinf(theta);
    }
}





TUNNER_ENGINE_INTERNAL void _tunner_bus_pan_init(TunnerBusPanRamp* p, float pan) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    _tunner_ramp_init(&p->pan_ramp, clamped);
    _tunner_bus_pan_eval(clamped, &p->cached_l, &p->cached_r);
}

TUNNER_ENGINE_INTERNAL void _tunner_bus_pan_set(
    TunnerBusPanRamp* p,
    float pan,
    float ramp_ms,
    uint32_t sample_rate
) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    _tunner_ramp_set(&p->pan_ramp, clamped, ramp_ms, sample_rate);
    if (p->pan_ramp.remaining == 0u) {
        _tunner_bus_pan_eval(clamped, &p->cached_l, &p->cached_r);
    }
}



static void _tunner_biquad_d_reset(TunnerBiquadD* bq) {
    bq->z1_l = 0.0;
    bq->z2_l = 0.0;
    bq->z1_r = 0.0;
    bq->z2_r = 0.0;
}

static void _tunner_biquad_d_butterworth_coeffs(
    TunnerBiquadD* bq,
    double fc_hz,
    uint32_t sample_rate,
    int mode /* 0=LP, 1=HP, 2=AP */
) {
    double sr = (sample_rate > 0u) ? (double)sample_rate : 48000.0;
    double max_fc = 0.45 * sr;
    double fc = (fc_hz < 10.0) ? 10.0 : ((fc_hz > max_fc) ? max_fc : fc_hz);
    /* Bilinear transform of 2nd-order Butterworth (Q = 1/sqrt(2)) */
    double k = tan(3.14159265358979323846 * fc / sr);
    double k2 = k * k;
    double root2_k = 1.41421356237309504880 * k;
    double denom = 1.0 + root2_k + k2;
    double a1 = 2.0 * (k2 - 1.0) / denom;
    double a2 = (1.0 - root2_k + k2) / denom;
    if (mode == 0) {
        double b0 = k2 / denom;
        bq->b0 = b0;
        bq->b1 = 2.0 * b0;
        bq->b2 = b0;
    } else if (mode == 1) {
        double b0 = 1.0 / denom;
        bq->b0 = b0;
        bq->b1 = -2.0 * b0;
        bq->b2 = b0;
    } else {
        bq->b0 = a2;
        bq->b1 = a1;
        bq->b2 = 1.0;
    }
    bq->a1 = a1;
    bq->a2 = a2;
}

static void _tunner_limiter_crossover_init(TunnerLimiterCrossover* xo, uint32_t sample_rate) {
    _tunner_biquad_d_butterworth_coeffs(&xo->lp1_a, TUNNER_LIMITER_CROSSOVER_LOW_HZ, sample_rate, 0);
    _tunner_biquad_d_butterworth_coeffs(&xo->lp1_b, TUNNER_LIMITER_CROSSOVER_LOW_HZ, sample_rate, 0);
    _tunner_biquad_d_butterworth_coeffs(&xo->hp1_a, TUNNER_LIMITER_CROSSOVER_LOW_HZ, sample_rate, 1);
    _tunner_biquad_d_butterworth_coeffs(&xo->hp1_b, TUNNER_LIMITER_CROSSOVER_LOW_HZ, sample_rate, 1);
    _tunner_biquad_d_butterworth_coeffs(&xo->lp2_a, TUNNER_LIMITER_CROSSOVER_HIGH_HZ, sample_rate, 0);
    _tunner_biquad_d_butterworth_coeffs(&xo->lp2_b, TUNNER_LIMITER_CROSSOVER_HIGH_HZ, sample_rate, 0);
    _tunner_biquad_d_butterworth_coeffs(&xo->hp2_a, TUNNER_LIMITER_CROSSOVER_HIGH_HZ, sample_rate, 1);
    _tunner_biquad_d_butterworth_coeffs(&xo->hp2_b, TUNNER_LIMITER_CROSSOVER_HIGH_HZ, sample_rate, 1);
    _tunner_biquad_d_butterworth_coeffs(&xo->ap2_low, TUNNER_LIMITER_CROSSOVER_HIGH_HZ, sample_rate, 2);
}

static void _tunner_limiter_reset_multiband_state(TunnerMasterLimiter* lim) {
    _tunner_biquad_d_reset(&lim->crossover.lp1_a);
    _tunner_biquad_d_reset(&lim->crossover.lp1_b);
    _tunner_biquad_d_reset(&lim->crossover.hp1_a);
    _tunner_biquad_d_reset(&lim->crossover.hp1_b);
    _tunner_biquad_d_reset(&lim->crossover.lp2_a);
    _tunner_biquad_d_reset(&lim->crossover.lp2_b);
    _tunner_biquad_d_reset(&lim->crossover.hp2_a);
    _tunner_biquad_d_reset(&lim->crossover.hp2_b);
    _tunner_biquad_d_reset(&lim->crossover.ap2_low);
    for (uint32_t b = 0u; b < TUNNER_LIMITER_BANDS; b++) {
        lim->bands[b].write_pos = 0u;
        lim->bands[b].envelope_gain = 1.0f;
        lim->bands[b].window_max = 0.0f;
        memset(lim->bands[b].left_buf, 0, sizeof(lim->bands[b].left_buf));
        memset(lim->bands[b].right_buf, 0, sizeof(lim->bands[b].right_buf));
        memset(lim->bands[b].peak_buf, 0, sizeof(lim->bands[b].peak_buf));
    }
    lim->guard_correction_count = 0u;
}

TUNNER_ENGINE_INTERNAL void _tunner_limiter_configure(
    TunnerMasterLimiter* lim,
    uint32_t enabled,
    float threshold_db,
    float release_ms,
    uint32_t sample_rate
) {
    lim->enabled = enabled ? 1u : 0u;
    lim->threshold_db = _tunner_clamp_f(threshold_db, -48.0f, 0.0f);
    lim->ceiling_linear = _tunner_db_to_linear(lim->threshold_db);
    lim->release_ms = _tunner_clamp_f(release_ms, 5.0f, 2000.0f);

    uint32_t sr = (sample_rate > 0u) ? sample_rate : 48000u;
    long la = lroundf(TUNNER_ENGINE_LIMITER_LOOKAHEAD_MS * 0.001f * (float)sr);
    if (la < 1L) la = 1L;
    if (la > (long)TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD) {
        la = (long)TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD;
    }
    lim->lookahead_samples = (uint32_t)la;
    /* 5 constantes de tiempo dentro de la ventana look-ahead -> 99.3% de asentamiento */
    lim->attack_coeff = 1.0f - expf(-5.0f / (float)lim->lookahead_samples);
    lim->release_coeff =
        1.0f - expf(-1.0f / (lim->release_ms * 0.001f * (float)sr));
    if (lim->sample_rate != sr) {
        lim->sample_rate = sr;
        _tunner_limiter_crossover_init(&lim->crossover, sr);
        _tunner_limiter_reset_multiband_state(lim);
    }
}

TUNNER_ENGINE_INTERNAL void _tunner_limiter_set_multiband(
    TunnerMasterLimiter* lim,
    uint32_t enabled,
    uint32_t sample_rate
) {
    uint32_t next = enabled ? 1u : 0u;
    uint32_t sr = (sample_rate > 0u) ? sample_rate : 48000u;
    if (lim->sample_rate != sr) {
        lim->sample_rate = sr;
        _tunner_limiter_crossover_init(&lim->crossover, sr);
    }
    if (lim->multiband_enabled != next) {
        lim->multiband_enabled = next;
        lim->envelope_gain = 1.0f;
        lim->window_max = 0.0f;
        lim->write_pos = 0u;
        memset(lim->left_buf, 0, sizeof(lim->left_buf));
        memset(lim->right_buf, 0, sizeof(lim->right_buf));
        memset(lim->peak_buf, 0, sizeof(lim->peak_buf));
        _tunner_limiter_reset_multiband_state(lim);
    }
}

TUNNER_ENGINE_INTERNAL void _tunner_limiter_init(TunnerMasterLimiter* lim, uint32_t sample_rate) {
    memset(lim, 0, sizeof(*lim));
    lim->envelope_gain = 1.0f;
    lim->min_block_gain = 1.0f;
    for (uint32_t b = 0u; b < TUNNER_LIMITER_BANDS; b++) {
        lim->bands[b].envelope_gain = 1.0f;
    }
    _tunner_limiter_configure(
        lim,
        1u,
        TUNNER_ENGINE_DEFAULT_LIMITER_DB,
        TUNNER_ENGINE_DEFAULT_RELEASE_MS,
        sample_rate
    );
}
