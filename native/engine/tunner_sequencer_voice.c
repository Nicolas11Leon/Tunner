#include "tunner_sequencer_internal.h"

TUNNER_SEQ_INTERNAL void _seq_trigger_click_with_gain(
    TunnerSequencer* seq,
    uint8_t is_downbeat,
    float gain_scale,
    uint8_t force
) {
    if (!force && !seq->metronome_enabled) return;

    TunnerSeqClickVoice* cv = &seq->click_voices[seq->next_click_voice];
    seq->next_click_voice = (seq->next_click_voice + 1u) % TUNNER_SEQ_MAX_CLICK_VOICES;

    uint32_t sr = (seq->sample_rate > 0u) ? seq->sample_rate : 48000u;
    double dur_ms = is_downbeat ? 25.0 : 18.0;
    uint32_t total = (uint32_t)llround((dur_ms * 0.001) * (double)sr);
    uint32_t attack = (uint32_t)llround((TUNNER_SEQ_CLICK_ATTACK_MS * 0.001) * (double)sr);
    if (total < 4u) total = 4u;
    if (attack < 2u) attack = 2u;

    float safe_scale = _seq_clamp_f(gain_scale, 0.0f, 2.0f);
    cv->active = 1u;
    cv->is_downbeat = is_downbeat ? 1u : 0u;
    cv->sample_age = 0u;
    cv->total_samples = total;
    cv->attack_samples = attack;
    cv->f_start = is_downbeat ? 3800.0 : 2800.0;
    cv->tau_chirp = is_downbeat ? 0.0012 : 0.0010;
    cv->tau_decay = is_downbeat ? 0.0015 : 0.0012;
    cv->gain = (is_downbeat ? 0.85f : 0.55f) * safe_scale;
}

TUNNER_SEQ_INTERNAL void _seq_trigger_click(TunnerSequencer* seq, uint8_t is_downbeat) {
    _seq_trigger_click_with_gain(seq, is_downbeat, 1.0f, 0u);
}

TUNNER_SEQ_INTERNAL void _seq_trigger_note_on(
    TunnerSequencer* seq,
    const TunnerSeqNoteEvent* note
) {
    if (!seq->score_enabled || note->midi_note > 127u || note->duration_ticks == 0ull) {
        return;
    }

    int slot_idx = -1;
    for (uint32_t v = 0u; v < TUNNER_SEQ_MAX_VOICES; v++) {
        if (!seq->voices[v].active) {
            slot_idx = (int)v;
            break;
        }
    }
    if (slot_idx < 0) {
        /* Voice stealing: prefer releasing voice, else voice 0 */
        slot_idx = 0;
        for (uint32_t v = 0u; v < TUNNER_SEQ_MAX_VOICES; v++) {
            if (seq->voices[v].releasing) {
                slot_idx = (int)v;
                break;
            }
        }
    }

    uint32_t sr = (seq->sample_rate > 0u) ? seq->sample_rate : 48000u;
    float atk_samples = TUNNER_SEQ_NOTE_ATTACK_MS * 0.001f * (float)sr;
    float rel_samples = TUNNER_SEQ_NOTE_RELEASE_MS * 0.001f * (float)sr;
    if (atk_samples < 1.0f) atk_samples = 1.0f;
    if (rel_samples < 1.0f) rel_samples = 1.0f;

    float vel_norm = (note->velocity > 0u) ? ((float)note->velocity / 127.0f) : 0.75f;
    float note_gain = (note->gain > 0.0f) ? _seq_clamp_f(note->gain, 0.0f, 1.0f) : 1.0f;

    TunnerSeqVoice* voice = &seq->voices[slot_idx];
    voice->active = 1u;
    voice->releasing = 0u;
    voice->in_panic = 0u;
    voice->midi_note = note->midi_note;
    voice->channel = note->channel;
    voice->end_tick = (double)(note->start_tick + note->duration_ticks);
    voice->phase = 0.0;
    voice->phase_inc = (TUNNER_SEQ_TWO_PI * _seq_midi_to_hz(note->midi_note)) / (double)sr;
    voice->target_amp = 0.25f * vel_norm * note_gain;
    voice->env = 0.0f;
    voice->attack_step = 1.0f / atk_samples;
    voice->release_step = 1.0f / rel_samples;
    voice->panic_step = 0.0f;
}

/* N = round(fs * ramp_ms / 1000), at least one frame. */
TUNNER_SEQ_INTERNAL void _seq_gain_set(float current, float target, uint32_t sample_rate,
                          float ramp_ms, float* stored_target, float* step, uint32_t* remaining) {
    uint32_t frames = (uint32_t)lround((double)sample_rate * (double)ramp_ms * 0.001);
    if (frames == 0u) frames = 1u;
    *stored_target = target;
    *step = (target - current) / (float)frames;
    *remaining = frames;
}
TUNNER_SEQ_INTERNAL float _seq_gain_next(float* current, float target, float step, uint32_t* remaining) {
    if (*remaining > 0u) {
        *current += step;
        if (--*remaining == 0u) *current = target;
    }
    return *current;
}

TUNNER_SEQ_INTERNAL float _seq_render_clicks_sample(TunnerSequencer* seq, TunnerSeqGainState* gain_state) {
    float sum = 0.0f;
    double inv_sr = 1.0 / (double)((seq->sample_rate > 0u) ? seq->sample_rate : 48000u);

    for (uint32_t c = 0u; c < TUNNER_SEQ_MAX_CLICK_VOICES; c++) {
        TunnerSeqClickVoice* cv = &seq->click_voices[c];
        if (!cv->active) continue;

        double t = (double)cv->sample_age * inv_sr;
        double env = exp(-t / cv->tau_decay);
        double phase = TUNNER_SEQ_TWO_PI * cv->f_start * cv->tau_chirp *
                       (1.0 - exp(-t / cv->tau_chirp));
        double s1 = sin(phase);
        double s2 = sin(phase * TUNNER_SEQ_PHI);
        double s3 = sin(phase * TUNNER_SEQ_E);
        double sig = (s1 + 0.6 * s2 + 0.4 * s3) * 0.5;

        double atk = 1.0;
        if (cv->sample_age < cv->attack_samples) {
            atk = (double)(cv->sample_age + 1u) / (double)cv->attack_samples;
        }

        sum += (float)(sig * env * atk) * cv->gain;
        cv->sample_age++;
        if (cv->sample_age >= cv->total_samples) {
            cv->active = 0u;
        }
    }
    return sum * (gain_state ? _seq_gain_next(&seq->metronome_gain, gain_state->metronome_gain_target,
                                gain_state->metronome_gain_step, &gain_state->metronome_gain_remaining) : seq->metronome_gain);
}

TUNNER_SEQ_INTERNAL float _seq_render_voices_sample(TunnerSequencer* seq, TunnerSeqGainState* gain_state) {
    float sum = 0.0f;
    for (uint32_t v = 0u; v < TUNNER_SEQ_MAX_VOICES; v++) {
        TunnerSeqVoice* voice = &seq->voices[v];
        if (!voice->active) continue;

        if (voice->in_panic) {
            voice->env -= voice->panic_step;
            if (voice->env <= 0.0f) {
                voice->env = 0.0f;
                voice->active = 0u;
                continue;
            }
        } else if (voice->releasing) {
            voice->env -= voice->release_step;
            if (voice->env <= 0.0f) {
                voice->env = 0.0f;
                voice->active = 0u;
                continue;
            }
        } else if (voice->env < 1.0f) {
            voice->env += voice->attack_step;
            if (voice->env > 1.0f) {
                voice->env = 1.0f;
            }
        }

        /* Timbre polifonico calido con fundamental + 2o y 3er armonico atenuados */
        double s = sin(voice->phase) +
                   0.25 * sin(2.0 * voice->phase) +
                   0.10 * sin(3.0 * voice->phase);
        sum += (float)(s * 0.74) * voice->target_amp * voice->env;

        voice->phase += voice->phase_inc;
        if (voice->phase >= TUNNER_SEQ_TWO_PI) {
            voice->phase -= TUNNER_SEQ_TWO_PI;
        }
    }
    return sum * (gain_state ? _seq_gain_next(&seq->score_gain, gain_state->score_gain_target,
                                gain_state->score_gain_step, &gain_state->score_gain_remaining) : seq->score_gain);
}

TUNNER_SEQ_INTERNAL void _seq_seek_to_tick_internal(TunnerSequencer* seq, uint64_t target_tick) {
    uint32_t tempo_idx = atomic_load_explicit(&seq->active_tempo_bank, memory_order_relaxed);
    const TunnerSeqTempoBank* tbank = &seq->tempo_banks[tempo_idx];
    uint32_t score_idx = atomic_load_explicit(&seq->active_score_bank, memory_order_relaxed);
    const TunnerSeqScoreBank* sbank = &seq->score_banks[score_idx];

    _seq_panic_release_voices(seq);

    double t_d = (double)target_tick;
    if (seq->use_override_bpm) {
        double bpm = seq->override_bpm;
        double ideal_s = (t_d * 60.0 * (double)seq->sample_rate) /
                         (bpm * (double)TUNNER_SEQ_PPQ);
        seq->sample_position = (uint64_t)llround(ideal_s);
        seq->anchor_sample_f = (double)seq->sample_position;
        seq->anchor_tick = t_d;
        seq->timeline_sample_offset = 0.0;
        seq->current_bpm = bpm;
    } else {
        double ideal_s = tunner_tempo_map_ticks_to_samples(tbank, t_d, seq->sample_rate);
        seq->sample_position = (uint64_t)llround(ideal_s);
        seq->timeline_sample_offset = ideal_s - (double)seq->sample_position;
        seq->current_bpm = tunner_tempo_map_bpm_at_tick(tbank, t_d);
    }

    seq->current_tick = t_d;
    seq->next_event_idx = _seq_find_first_event_at_or_after(sbank, t_d);

    uint64_t tpb = (seq->ticks_per_beat > 0ull) ? seq->ticks_per_beat : (uint64_t)TUNNER_SEQ_PPQ;
    if ((target_tick % tpb) == 0ull) {
        seq->last_emitted_beat = UINT64_MAX;
    } else {
        seq->last_emitted_beat = target_tick / tpb;
    }
    seq->beat_phase = fmod(t_d, (double)tpb) / (double)tpb;
}

TUNNER_SEQ_INTERNAL void _seq_apply_command(TunnerSequencer* seq, const TunnerSeqCommand* cmd, TunnerSeqGainState* gain_state) {
    switch (cmd->type) {
        case TUNNER_SEQ_CMD_PLAY:
            seq->state = TUNNER_SEQ_PLAYING;
            break;
        case TUNNER_SEQ_CMD_PAUSE:
            if (seq->state == TUNNER_SEQ_PLAYING) {
                seq->state = TUNNER_SEQ_PAUSED;
                _seq_panic_release_voices(seq);
            }
            break;
        case TUNNER_SEQ_CMD_STOP:
            seq->state = TUNNER_SEQ_STOPPED;
            seq->loop_count = 0ull;
            _seq_seek_to_tick_internal(seq, 0ull);
            break;
        case TUNNER_SEQ_CMD_SEEK_TICK:
            _seq_seek_to_tick_internal(seq, cmd->u64_1);
            break;
        case TUNNER_SEQ_CMD_SEEK_SAMPLE: {
            uint32_t tempo_idx = atomic_load_explicit(&seq->active_tempo_bank, memory_order_relaxed);
            const TunnerSeqTempoBank* tbank = &seq->tempo_banks[tempo_idx];
            double target_tick_f;
            if (seq->use_override_bpm) {
                target_tick_f = ((double)cmd->u64_1 * seq->override_bpm * (double)TUNNER_SEQ_PPQ) /
                                (60.0 * (double)seq->sample_rate);
            } else {
                target_tick_f = _seq_tempo_map_samples_to_ticks(tbank, (double)cmd->u64_1, seq->sample_rate);
            }
            _seq_seek_to_tick_internal(seq, (uint64_t)llround(target_tick_f));
            break;
        }
        case TUNNER_SEQ_CMD_SET_BPM: {
            double new_bpm = _seq_clamp_bpm(cmd->d1);
            /* Preserva la fase exacta y tick actual sin reiniciar */
            seq->anchor_sample_f = (double)seq->sample_position;
            seq->anchor_tick = seq->current_tick;
            seq->override_bpm = new_bpm;
            seq->use_override_bpm = 1u;
            seq->current_bpm = new_bpm;
            break;
        }
        case TUNNER_SEQ_CMD_CLEAR_BPM_OVERRIDE: {
            uint32_t tempo_idx = atomic_load_explicit(&seq->active_tempo_bank, memory_order_relaxed);
            const TunnerSeqTempoBank* tbank = &seq->tempo_banks[tempo_idx];
            double ideal_s = tunner_tempo_map_ticks_to_samples(
                tbank,
                seq->current_tick,
                seq->sample_rate
            );
            seq->timeline_sample_offset = ideal_s - (double)seq->sample_position;
            seq->use_override_bpm = 0u;
            seq->current_bpm = tunner_tempo_map_bpm_at_tick(tbank, seq->current_tick);
            break;
        }
        case TUNNER_SEQ_CMD_SET_METER: {
            uint32_t num = (cmd->u1 >= 1u && cmd->u1 <= 32u) ? cmd->u1 : 4u;
            uint32_t den = (cmd->u2 >= 1u && cmd->u2 <= 32u) ? cmd->u2 : 4u;
            seq->meter_numerator = num;
            seq->meter_denominator = den;
            seq->ticks_per_beat = _seq_compute_ticks_per_beat(den);
            break;
        }
        case TUNNER_SEQ_CMD_SET_METRONOME_ENABLED:
            seq->metronome_enabled = cmd->u1 ? 1u : 0u;
            break;
        case TUNNER_SEQ_CMD_SET_SCORE_ENABLED:
            seq->score_enabled = cmd->u1 ? 1u : 0u;
            if (!seq->score_enabled) {
                _seq_panic_release_voices(seq);
            }
            break;
        case TUNNER_SEQ_CMD_SET_LOOP:
            seq->loop_enabled = cmd->u1 ? 1u : 0u;
            seq->loop_start_tick = cmd->u64_1;
            seq->loop_end_tick = (cmd->u64_2 > cmd->u64_1) ? cmd->u64_2 : (cmd->u64_1 + TUNNER_SEQ_PPQ);
            break;
        case TUNNER_SEQ_CMD_SET_METRONOME_GAIN:
            if (gain_state) {
                _seq_gain_set(seq->metronome_gain, _seq_clamp_f((float)cmd->d1, 0.0f, 2.0f),
                              seq->sample_rate, gain_state->ramp_ms, &gain_state->metronome_gain_target,
                              &gain_state->metronome_gain_step, &gain_state->metronome_gain_remaining);
            } else seq->metronome_gain = _seq_clamp_f((float)cmd->d1, 0.0f, 2.0f);
            break;
        case TUNNER_SEQ_CMD_SET_SCORE_GAIN:
            if (gain_state) {
                _seq_gain_set(seq->score_gain, _seq_clamp_f((float)cmd->d1, 0.0f, 2.0f),
                              seq->sample_rate, gain_state->ramp_ms, &gain_state->score_gain_target,
                              &gain_state->score_gain_step, &gain_state->score_gain_remaining);
            } else seq->score_gain = _seq_clamp_f((float)cmd->d1, 0.0f, 2.0f);
            break;
        case TUNNER_SEQ_CMD_TRIGGER_CLICK:
            _seq_trigger_click_with_gain(
                seq,
                cmd->u1 ? 1u : 0u,
                (float)cmd->d1,
                1u
            );
            break;
        case TUNNER_SEQ_CMD_NOP:
        default:
            break;
    }
}

TUNNER_SEQ_INTERNAL void _seq_update_snapshot(TunnerSequencer* seq) {
    uint64_t s = atomic_load_explicit(&seq->snapshot_seq, memory_order_relaxed);
    atomic_store_explicit(&seq->snapshot_seq, s + 1ull, memory_order_release);
    seq->snapshot.sequence = s + 1ull;

    uint32_t score_idx = atomic_load_explicit(&seq->active_score_bank, memory_order_relaxed);
    uint64_t tpb = (seq->ticks_per_beat > 0ull) ? seq->ticks_per_beat : (uint64_t)TUNNER_SEQ_PPQ;
    uint64_t beat_idx = (uint64_t)floor((seq->current_tick + TUNNER_SEQ_TICK_EPS) / (double)tpb);
    uint32_t num = (seq->meter_numerator > 0u) ? seq->meter_numerator : 4u;

    seq->snapshot.sample_position = seq->sample_position;
    seq->snapshot.total_score_ticks = seq->score_banks[score_idx].total_ticks;
    seq->snapshot.current_tick = seq->current_tick;
    seq->snapshot.current_bpm = seq->current_bpm;
    seq->snapshot.beat_phase = fmod(seq->current_tick, (double)tpb) / (double)tpb;
    seq->snapshot.state = seq->state;
    seq->snapshot.metronome_enabled = seq->metronome_enabled;
    seq->snapshot.score_enabled = seq->score_enabled;
    seq->snapshot.loop_enabled = seq->loop_enabled;
    seq->snapshot.loop_start_tick = seq->loop_start_tick;
    seq->snapshot.loop_end_tick = seq->loop_end_tick;
    seq->snapshot.meter_numerator = seq->meter_numerator;
    seq->snapshot.meter_denominator = seq->meter_denominator;
    seq->snapshot.current_measure = (uint32_t)(beat_idx / num);
    seq->snapshot.current_beat = (uint32_t)(beat_idx % num);
    seq->snapshot.loop_count = seq->loop_count;
    seq->snapshot.emitted_event_count = seq->emitted_event_count;
    seq->snapshot.event_ring_dropped =
        atomic_load_explicit(&seq->event_ring_dropped, memory_order_relaxed);
    seq->snapshot.cmd_queue_dropped =
        atomic_load_explicit(&seq->cmd_queue_dropped, memory_order_relaxed);

    seq->snapshot.sequence = s + 2ull;
    atomic_store_explicit(&seq->snapshot_seq, s + 2ull, memory_order_release);
}

/* ============================================================================
 * Inicializacion y ciclo de vida (sin malloc en ruta real-time)
 * ========================================================================== */
