#include "tunner_sequencer.h"

#include <math.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#define TUNNER_SEQ_PI 3.14159265358979323846
#define TUNNER_SEQ_TWO_PI 6.28318530717958647692
#define TUNNER_SEQ_PHI 1.61803398874989484820
#define TUNNER_SEQ_E 2.71828182845904523536
#define TUNNER_SEQ_CMD_MASK (TUNNER_SEQ_CMD_QUEUE_CAPACITY - 1u)
#define TUNNER_SEQ_EVENT_MASK (TUNNER_SEQ_EVENT_RING_CAPACITY - 1u)
#define TUNNER_SEQ_TICK_EPS 1e-9

static inline double _seq_clamp_bpm(double bpm) {
    if (!isfinite(bpm)) return TUNNER_SEQ_DEFAULT_BPM;
    if (bpm < TUNNER_SEQ_MIN_BPM) return TUNNER_SEQ_MIN_BPM;
    if (bpm > TUNNER_SEQ_MAX_BPM) return TUNNER_SEQ_MAX_BPM;
    return bpm;
}

static inline float _seq_clamp_f(float v, float lo, float hi) {
    if (!isfinite(v)) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static double _seq_midi_to_hz(uint8_t midi_note) {
    return TUNNER_SEQ_A4_HZ * pow(2.0, ((double)midi_note - (double)TUNNER_SEQ_A4_MIDI) / 12.0);
}

static uint64_t _seq_compute_ticks_per_beat(uint32_t denominator) {
    if (denominator == 0u) return TUNNER_SEQ_PPQ;
    uint64_t tpb = ((uint64_t)TUNNER_SEQ_PPQ * 4ull) / (uint64_t)denominator;
    return (tpb > 0ull) ? tpb : (uint64_t)TUNNER_SEQ_PPQ;
}

static void _seq_init_default_tempo_bank(TunnerSeqTempoBank* bank, double bpm) {
    bank->count = 1u;
    bank->events[0].tick = 0ull;
    bank->events[0].quarter_bpm = _seq_clamp_bpm(bpm);
    bank->events[0].curve = TUNNER_SEQ_TEMPO_STEP;
    bank->events[0].reserved = 0u;
}

TUNNER_SEQ_EXPORT double tunner_tempo_map_bpm_at_tick(
    const TunnerSeqTempoBank* bank,
    double tick
) {
    if (bank == NULL || bank->count == 0u) {
        return TUNNER_SEQ_DEFAULT_BPM;
    }
    if (tick <= 0.0 || bank->count == 1u) {
        return bank->events[0].quarter_bpm;
    }

    uint32_t low = 0u;
    uint32_t high = bank->count - 1u;
    uint32_t idx = 0u;
    while (low <= high) {
        uint32_t mid = low + ((high - low) >> 1u);
        if ((double)bank->events[mid].tick <= tick) {
            idx = mid;
            low = mid + 1u;
        } else {
            if (mid == 0u) break;
            high = mid - 1u;
        }
    }

    const TunnerSeqTempoEvent* cur = &bank->events[idx];
    if (cur->curve == TUNNER_SEQ_TEMPO_LINEAR && idx + 1u < bank->count) {
        const TunnerSeqTempoEvent* nxt = &bank->events[idx + 1u];
        double span = (double)(nxt->tick - cur->tick);
        if (span > 0.0) {
            double alpha = (tick - (double)cur->tick) / span;
            if (alpha < 0.0) alpha = 0.0;
            if (alpha > 1.0) alpha = 1.0;
            return cur->quarter_bpm + ((nxt->quarter_bpm - cur->quarter_bpm) * alpha);
        }
    }
    return cur->quarter_bpm;
}

TUNNER_SEQ_EXPORT double tunner_tempo_map_ticks_to_samples(
    const TunnerSeqTempoBank* bank,
    double tick,
    uint32_t sample_rate
) {
    if (bank == NULL || bank->count == 0u || sample_rate == 0u || tick <= 0.0) {
        return 0.0;
    }

    double total_sec = 0.0;
    for (uint32_t i = 0u; i < bank->count; i++) {
        const TunnerSeqTempoEvent* cur = &bank->events[i];
        double cur_tick = (double)cur->tick;
        if (tick <= cur_tick) {
            break;
        }

        int has_next = (i + 1u < bank->count);
        double seg_end = tick;
        if (has_next) {
            double nxt_tick = (double)bank->events[i + 1u].tick;
            if (nxt_tick < seg_end) {
                seg_end = nxt_tick;
            }
        }
        double delta_ticks = seg_end - cur_tick;
        if (delta_ticks <= 0.0) {
            continue;
        }

        if (has_next && cur->curve == TUNNER_SEQ_TEMPO_LINEAR) {
            const TunnerSeqTempoEvent* nxt = &bank->events[i + 1u];
            double full_span = (double)(nxt->tick - cur->tick);
            double b0 = cur->quarter_bpm;
            double b1 = nxt->quarter_bpm;
            if (full_span > 0.0 && fabs(b1 - b0) > 1e-9) {
                double bt = b0 + ((b1 - b0) * (delta_ticks / full_span));
                total_sec += ((60.0 * full_span) / ((double)TUNNER_SEQ_PPQ * (b1 - b0))) *
                             log(bt / b0);
                continue;
            }
        }

        total_sec += (delta_ticks * 60.0) / (cur->quarter_bpm * (double)TUNNER_SEQ_PPQ);
    }

    return total_sec * (double)sample_rate;
}

static double _seq_tempo_map_samples_to_ticks(
    const TunnerSeqTempoBank* bank,
    double samples,
    uint32_t sample_rate
) {
    if (bank == NULL || bank->count == 0u || sample_rate == 0u || !isfinite(samples) || samples <= 0.0) {
        return 0.0;
    }

    double target_sec = samples / (double)sample_rate;
    double elapsed_sec = 0.0;

    for (uint32_t i = 0u; i < bank->count; i++) {
        const TunnerSeqTempoEvent* cur = &bank->events[i];
        int has_next = (i + 1u < bank->count);
        if (!has_next) {
            double rem_sec = target_sec - elapsed_sec;
            double local_ticks = (rem_sec * cur->quarter_bpm * (double)TUNNER_SEQ_PPQ) / 60.0;
            return (double)cur->tick + local_ticks;
        }

        const TunnerSeqTempoEvent* nxt = &bank->events[i + 1u];
        double span_ticks = (double)(nxt->tick - cur->tick);
        if (span_ticks <= 0.0) {
            continue;
        }

        double b0 = cur->quarter_bpm;
        double b1 = nxt->quarter_bpm;
        int is_linear = (cur->curve == TUNNER_SEQ_TEMPO_LINEAR && fabs(b1 - b0) > 1e-9);
        double seg_sec = is_linear
            ? (((60.0 * span_ticks) / ((double)TUNNER_SEQ_PPQ * (b1 - b0))) * log(b1 / b0))
            : ((span_ticks * 60.0) / (b0 * (double)TUNNER_SEQ_PPQ));

        if (target_sec <= elapsed_sec + seg_sec) {
            double local_sec = target_sec - elapsed_sec;
            if (is_linear) {
                double k = ((double)TUNNER_SEQ_PPQ * (b1 - b0)) / (60.0 * span_ticks);
                double bt = b0 * exp(k * local_sec);
                double local_ticks = ((bt - b0) / (b1 - b0)) * span_ticks;
                return (double)cur->tick + local_ticks;
            }
            double local_ticks = (local_sec * b0 * (double)TUNNER_SEQ_PPQ) / 60.0;
            return (double)cur->tick + local_ticks;
        }

        elapsed_sec += seg_sec;
    }

    return (double)bank->events[bank->count - 1u].tick;
}

static uint32_t _seq_find_first_event_at_or_after(
    const TunnerSeqScoreBank* bank,
    double tick
) {
    uint32_t low = 0u;
    uint32_t high = bank->count;
    while (low < high) {
        uint32_t mid = low + ((high - low) >> 1u);
        if ((double)bank->events[mid].start_tick + TUNNER_SEQ_TICK_EPS < tick) {
            low = mid + 1u;
        } else {
            high = mid;
        }
    }
    return low;
}

static void _seq_panic_release_voices(TunnerSequencer* seq) {
    uint32_t sr = (seq->sample_rate > 0u) ? seq->sample_rate : 48000u;
    float panic_samples = TUNNER_SEQ_PANIC_RELEASE_MS * 0.001f * (float)sr;
    if (panic_samples < 1.0f) panic_samples = 1.0f;

    for (uint32_t v = 0u; v < TUNNER_SEQ_MAX_VOICES; v++) {
        TunnerSeqVoice* voice = &seq->voices[v];
        if (voice->active) {
            voice->releasing = 1u;
            voice->in_panic = 1u;
            voice->panic_step = (voice->env > 0.0f) ? (voice->env / panic_samples) : 1.0f;
            if (voice->panic_step <= 0.0f) voice->panic_step = 1.0f;
        }
    }
}

static void _seq_emit_event(
    TunnerSequencer* seq,
    uint32_t event_type,
    uint64_t sample_pos,
    uint64_t tick,
    double expected_sample,
    double bpm,
    uint32_t measure_index,
    uint32_t beat_index,
    uint8_t midi_note,
    uint8_t velocity,
    uint8_t is_downbeat
) {
    seq->emitted_event_count++;
    TunnerSeqEventRing* ring = &seq->event_ring;
    uint32_t w = atomic_load_explicit(&ring->write_idx, memory_order_relaxed);
    uint32_t r = atomic_load_explicit(&ring->read_idx, memory_order_acquire);
    if ((uint32_t)(w - r) >= TUNNER_SEQ_EVENT_RING_CAPACITY) {
        atomic_fetch_add_explicit(&seq->event_ring_dropped, 1ull, memory_order_relaxed);
        return;
    }

    TunnerSeqEmittedEvent* slot = &ring->slots[w & TUNNER_SEQ_EVENT_MASK];
    slot->sample_position = sample_pos;
    slot->tick = tick;
    slot->expected_sample = expected_sample;
    slot->bpm = bpm;
    slot->event_type = event_type;
    slot->measure_index = measure_index;
    slot->beat_index = beat_index;
    slot->midi_note = midi_note;
    slot->velocity = velocity;
    slot->is_downbeat = is_downbeat;
    slot->reserved = 0u;

    atomic_store_explicit(&ring->write_idx, w + 1u, memory_order_release);
}

static void _seq_trigger_click_with_gain(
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

static void _seq_trigger_click(TunnerSequencer* seq, uint8_t is_downbeat) {
    _seq_trigger_click_with_gain(seq, is_downbeat, 1.0f, 0u);
}

static void _seq_trigger_note_on(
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

/* DSP-04: fixed 5 ms ramp, N = round(fs * 0.005), at least one frame. */
static void _seq_gain_set(float current, float target, uint32_t sample_rate,
                          float* stored_target, float* step, uint32_t* remaining) {
    uint32_t frames = (uint32_t)lround((double)sample_rate * 0.005);
    if (frames == 0u) frames = 1u;
    *stored_target = target;
    *step = (target - current) / (float)frames;
    *remaining = frames;
}
static float _seq_gain_next(float* current, float target, float step, uint32_t* remaining) {
    if (*remaining > 0u) {
        *current += step;
        if (--*remaining == 0u) *current = target;
    }
    return *current;
}

static float _seq_render_clicks_sample(TunnerSequencer* seq) {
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
    return sum * _seq_gain_next(&seq->metronome_gain, seq->metronome_gain_target,
                                seq->metronome_gain_step, &seq->metronome_gain_remaining);
}

static float _seq_render_voices_sample(TunnerSequencer* seq) {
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
    return sum * _seq_gain_next(&seq->score_gain, seq->score_gain_target,
                                seq->score_gain_step, &seq->score_gain_remaining);
}

static void _seq_seek_to_tick_internal(TunnerSequencer* seq, uint64_t target_tick) {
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

static void _seq_apply_command(TunnerSequencer* seq, const TunnerSeqCommand* cmd) {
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
            _seq_gain_set(seq->metronome_gain, _seq_clamp_f((float)cmd->d1, 0.0f, 2.0f),
                          seq->sample_rate, &seq->metronome_gain_target,
                          &seq->metronome_gain_step, &seq->metronome_gain_remaining);
            break;
        case TUNNER_SEQ_CMD_SET_SCORE_GAIN:
            _seq_gain_set(seq->score_gain, _seq_clamp_f((float)cmd->d1, 0.0f, 2.0f),
                          seq->sample_rate, &seq->score_gain_target,
                          &seq->score_gain_step, &seq->score_gain_remaining);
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

static void _seq_update_snapshot(TunnerSequencer* seq) {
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

TUNNER_SEQ_EXPORT void tunner_sequencer_init(
    TunnerSequencer* seq,
    uint32_t sample_rate
) {
    if (seq == NULL) return;
    memset(seq, 0, sizeof(*seq));

    seq->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    seq->state = TUNNER_SEQ_STOPPED;
    seq->metronome_enabled = 1u;
    seq->score_enabled = 1u;
    seq->metronome_gain = 1.0f;
    seq->score_gain = 1.0f;
    seq->score_gain_target = 1.0f;
    seq->metronome_gain_target = 1.0f;
    seq->meter_numerator = 4u;
    seq->meter_denominator = 4u;
    seq->ticks_per_beat = TUNNER_SEQ_PPQ;
    seq->override_bpm = TUNNER_SEQ_DEFAULT_BPM;
    seq->current_bpm = TUNNER_SEQ_DEFAULT_BPM;
    seq->last_emitted_beat = UINT64_MAX;

    _seq_init_default_tempo_bank(&seq->tempo_banks[0], TUNNER_SEQ_DEFAULT_BPM);
    _seq_init_default_tempo_bank(&seq->tempo_banks[1], TUNNER_SEQ_DEFAULT_BPM);

    atomic_init(&seq->active_tempo_bank, 0u);
    atomic_init(&seq->pending_tempo_swap, 0u);
    atomic_init(&seq->active_score_bank, 0u);
    atomic_init(&seq->pending_score_swap, 0u);
    atomic_init(&seq->cmd_queue.write_idx, 0u);
    atomic_init(&seq->cmd_queue.read_idx, 0u);
    atomic_init(&seq->event_ring.write_idx, 0u);
    atomic_init(&seq->event_ring.read_idx, 0u);
    atomic_init(&seq->cmd_queue_dropped, 0ull);
    atomic_init(&seq->event_ring_dropped, 0ull);
    atomic_init(&seq->snapshot_seq, 0ull);

    _seq_update_snapshot(seq);
}

TUNNER_SEQ_EXPORT TunnerSequencer* tunner_sequencer_create(uint32_t sample_rate) {
    TunnerSequencer* seq = (TunnerSequencer*)calloc(1, sizeof(TunnerSequencer));
    if (seq == NULL) return NULL;
    tunner_sequencer_init(seq, sample_rate);
    return seq;
}

TUNNER_SEQ_EXPORT void tunner_sequencer_destroy(TunnerSequencer* seq) {
    if (seq != NULL) {
        free(seq);
    }
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_tempo_map(
    TunnerSequencer* seq,
    const TunnerSeqTempoEvent* events,
    uint32_t event_count
) {
    if (seq == NULL || events == NULL || event_count == 0u ||
        event_count > TUNNER_SEQ_MAX_TEMPO_EVENTS) {
        return -1;
    }

    uint32_t active = atomic_load_explicit(&seq->active_tempo_bank, memory_order_acquire);
    uint32_t inactive = 1u - active;
    TunnerSeqTempoBank* bank = &seq->tempo_banks[inactive];

    uint32_t out_count = 0u;
    if (events[0].tick > 0ull) {
        bank->events[0].tick = 0ull;
        bank->events[0].quarter_bpm = _seq_clamp_bpm(events[0].quarter_bpm);
        bank->events[0].curve = TUNNER_SEQ_TEMPO_STEP;
        bank->events[0].reserved = 0u;
        out_count = 1u;
    }

    for (uint32_t i = 0u; i < event_count && out_count < TUNNER_SEQ_MAX_TEMPO_EVENTS; i++) {
        TunnerSeqTempoEvent ev = events[i];
        ev.quarter_bpm = _seq_clamp_bpm(ev.quarter_bpm);
        ev.curve = (ev.curve == TUNNER_SEQ_TEMPO_LINEAR) ? TUNNER_SEQ_TEMPO_LINEAR : TUNNER_SEQ_TEMPO_STEP;
        ev.reserved = 0u;
        if (out_count > 0u && ev.tick == bank->events[out_count - 1u].tick) {
            bank->events[out_count - 1u] = ev;
        } else if (out_count == 0u || ev.tick > bank->events[out_count - 1u].tick) {
            bank->events[out_count++] = ev;
        }
    }

    bank->count = out_count;
    atomic_store_explicit(&seq->pending_tempo_swap, 1u, memory_order_release);
    return 0;
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_score_notes(
    TunnerSequencer* seq,
    const TunnerSeqNoteEvent* notes,
    uint32_t note_count,
    uint64_t total_ticks
) {
    if (seq == NULL || (note_count > 0u && notes == NULL) ||
        note_count > TUNNER_SEQ_MAX_NOTE_EVENTS) {
        return -1;
    }

    uint32_t active = atomic_load_explicit(&seq->active_score_bank, memory_order_acquire);
    uint32_t inactive = 1u - active;
    TunnerSeqScoreBank* bank = &seq->score_banks[inactive];

    uint32_t valid = 0u;
    uint64_t max_end = total_ticks;
    for (uint32_t i = 0u; i < note_count; i++) {
        if (notes[i].midi_note > 127u || notes[i].duration_ticks == 0ull) {
            continue;
        }
        bank->events[valid] = notes[i];
        uint64_t end_t = notes[i].start_tick + notes[i].duration_ticks;
        if (end_t > max_end) {
            max_end = end_t;
        }
        valid++;
    }

    /* Insercion ordenada por start_tick (estable, fuera del hilo de audio) */
    for (uint32_t i = 1u; i < valid; i++) {
        TunnerSeqNoteEvent key = bank->events[i];
        uint32_t j = i;
        while (j > 0u && bank->events[j - 1u].start_tick > key.start_tick) {
            bank->events[j] = bank->events[j - 1u];
            j--;
        }
        bank->events[j] = key;
    }

    bank->count = valid;
    bank->total_ticks = max_end;
    atomic_store_explicit(&seq->pending_score_swap, 1u, memory_order_release);
    return 0;
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_enqueue_command(
    TunnerSequencer* seq,
    const TunnerSeqCommand* cmd
) {
    if (seq == NULL || cmd == NULL) return -1;
    TunnerSeqCommandQueue* q = &seq->cmd_queue;
    uint32_t w = atomic_load_explicit(&q->write_idx, memory_order_relaxed);
    uint32_t r = atomic_load_explicit(&q->read_idx, memory_order_acquire);
    if ((uint32_t)(w - r) >= TUNNER_SEQ_CMD_QUEUE_CAPACITY) {
        atomic_fetch_add_explicit(&seq->cmd_queue_dropped, 1ull, memory_order_relaxed);
        return -2;
    }
    q->slots[w & TUNNER_SEQ_CMD_MASK] = *cmd;
    atomic_store_explicit(&q->write_idx, w + 1u, memory_order_release);
    return 0;
}

static int32_t _seq_enqueue_simple(
    TunnerSequencer* seq,
    uint32_t type,
    uint32_t u1,
    uint32_t u2,
    uint64_t u64_1,
    uint64_t u64_2,
    double d1
) {
    TunnerSeqCommand cmd;
    cmd.type = type;
    cmd.u1 = u1;
    cmd.u2 = u2;
    cmd.reserved = 0u;
    cmd.u64_1 = u64_1;
    cmd.u64_2 = u64_2;
    cmd.d1 = d1;
    return tunner_sequencer_enqueue_command(seq, &cmd);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_play(TunnerSequencer* seq) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_PLAY, 0u, 0u, 0ull, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_pause(TunnerSequencer* seq) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_PAUSE, 0u, 0u, 0ull, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_stop(TunnerSequencer* seq) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_STOP, 0u, 0u, 0ull, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_seek_tick(TunnerSequencer* seq, uint64_t tick) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SEEK_TICK, 0u, 0u, tick, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_seek_sample(TunnerSequencer* seq, uint64_t sample_pos) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SEEK_SAMPLE, 0u, 0u, sample_pos, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_bpm(TunnerSequencer* seq, double bpm) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SET_BPM, 0u, 0u, 0ull, 0ull, bpm);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_clear_bpm_override(TunnerSequencer* seq) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_CLEAR_BPM_OVERRIDE, 0u, 0u, 0ull, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_meter(
    TunnerSequencer* seq,
    uint32_t numerator,
    uint32_t denominator
) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SET_METER, numerator, denominator, 0ull, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_metronome_enabled(
    TunnerSequencer* seq,
    uint32_t enabled
) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SET_METRONOME_ENABLED, enabled, 0u, 0ull, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_score_enabled(
    TunnerSequencer* seq,
    uint32_t enabled
) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SET_SCORE_ENABLED, enabled, 0u, 0ull, 0ull, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_metronome_gain(
    TunnerSequencer* seq,
    double linear_gain
) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SET_METRONOME_GAIN, 0u, 0u, 0ull, 0ull, linear_gain);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_score_gain(
    TunnerSequencer* seq,
    double linear_gain
) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SET_SCORE_GAIN, 0u, 0u, 0ull, 0ull, linear_gain);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_loop(
    TunnerSequencer* seq,
    uint32_t enabled,
    uint64_t start_tick,
    uint64_t end_tick
) {
    return _seq_enqueue_simple(seq, TUNNER_SEQ_CMD_SET_LOOP, enabled, 0u, start_tick, end_tick, 0.0);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_trigger_click(
    TunnerSequencer* seq,
    uint32_t is_downbeat,
    double linear_gain
) {
    return _seq_enqueue_simple(
        seq,
        TUNNER_SEQ_CMD_TRIGGER_CLICK,
        is_downbeat ? 1u : 0u,
        0u,
        0ull,
        0ull,
        linear_gain
    );
}

/* ============================================================================
 * Ruta Real-Time (CERO malloc/calloc/realloc/free y CERO mutexes desde aqui)
 * ========================================================================== */

void tunner_sequencer_process_block(
    TunnerSequencer* seq,
    uint32_t frame_count
) {
    if (seq == NULL || frame_count == 0u) return;
    if (frame_count > TUNNER_SEQ_MAX_BLOCK_FRAMES) {
        frame_count = TUNNER_SEQ_MAX_BLOCK_FRAMES;
    }

    /* 1. Adquirir doble buffer de TempoMap / Score sin bloqueos */
    if (atomic_load_explicit(&seq->pending_tempo_swap, memory_order_acquire) != 0u) {
        uint32_t active = atomic_load_explicit(&seq->active_tempo_bank, memory_order_relaxed);
        uint32_t next_bank = 1u - active;
        atomic_store_explicit(&seq->active_tempo_bank, next_bank, memory_order_release);
        atomic_store_explicit(&seq->pending_tempo_swap, 0u, memory_order_release);
        seq->use_override_bpm = 0u;
        const TunnerSeqTempoBank* tbank = &seq->tempo_banks[next_bank];
        double ideal_s = tunner_tempo_map_ticks_to_samples(
            tbank,
            seq->current_tick,
            seq->sample_rate
        );
        seq->timeline_sample_offset = ideal_s - (double)seq->sample_position;
        seq->current_bpm = tunner_tempo_map_bpm_at_tick(tbank, seq->current_tick);
    }

    if (atomic_load_explicit(&seq->pending_score_swap, memory_order_acquire) != 0u) {
        uint32_t active = atomic_load_explicit(&seq->active_score_bank, memory_order_relaxed);
        uint32_t next_bank = 1u - active;
        atomic_store_explicit(&seq->active_score_bank, next_bank, memory_order_release);
        atomic_store_explicit(&seq->pending_score_swap, 0u, memory_order_release);
        seq->next_event_idx = _seq_find_first_event_at_or_after(
            &seq->score_banks[next_bank],
            seq->current_tick
        );
    }

    /* 2. Drenar comandos SPSC de transporte / BPM */
    {
        TunnerSeqCommandQueue* q = &seq->cmd_queue;
        uint32_t r = atomic_load_explicit(&q->read_idx, memory_order_relaxed);
        uint32_t w = atomic_load_explicit(&q->write_idx, memory_order_acquire);
        while (r != w) {
            _seq_apply_command(seq, &q->slots[r & TUNNER_SEQ_CMD_MASK]);
            r++;
        }
        atomic_store_explicit(&q->read_idx, r, memory_order_release);
    }

    uint32_t tbank_idx = atomic_load_explicit(&seq->active_tempo_bank, memory_order_relaxed);
    const TunnerSeqTempoBank* tbank = &seq->tempo_banks[tbank_idx];
    uint32_t sbank_idx = atomic_load_explicit(&seq->active_score_bank, memory_order_relaxed);
    const TunnerSeqScoreBank* sbank = &seq->score_banks[sbank_idx];

    uint64_t tpb = (seq->ticks_per_beat > 0ull) ? seq->ticks_per_beat : (uint64_t)TUNNER_SEQ_PPQ;
    uint32_t num = (seq->meter_numerator > 0u) ? seq->meter_numerator : 4u;

    for (uint32_t i = 0u; i < frame_count; i++) {
        if (seq->state == TUNNER_SEQ_PLAYING) {
            double tick_now;
            double bpm_now;
            if (seq->use_override_bpm) {
                bpm_now = seq->override_bpm;
                tick_now = seq->anchor_tick +
                           (((double)seq->sample_position - seq->anchor_sample_f) *
                            bpm_now * (double)TUNNER_SEQ_PPQ) /
                           (60.0 * (double)seq->sample_rate);
            } else {
                double timeline_s = (double)seq->sample_position + seq->timeline_sample_offset;
                tick_now = _seq_tempo_map_samples_to_ticks(tbank, timeline_s, seq->sample_rate);
                bpm_now = tunner_tempo_map_bpm_at_tick(tbank, tick_now);
            }

            /* Verificar bucle sample-accurate en loop_end_tick */
            if (seq->loop_enabled && seq->loop_end_tick > seq->loop_start_tick &&
                tick_now + TUNNER_SEQ_TICK_EPS >= (double)seq->loop_end_tick) {
                /* Liberar voces activas para evitar notas colgadas tras el salto */
                _seq_panic_release_voices(seq);

                double expected_wrap_s;
                if (seq->use_override_bpm) {
                    expected_wrap_s = seq->anchor_sample_f +
                        (((double)seq->loop_end_tick - seq->anchor_tick) * 60.0 * (double)seq->sample_rate) /
                        (seq->override_bpm * (double)TUNNER_SEQ_PPQ);
                } else {
                    expected_wrap_s = tunner_tempo_map_ticks_to_samples(
                        tbank,
                        (double)seq->loop_end_tick,
                        seq->sample_rate
                    ) - seq->timeline_sample_offset;
                }

                _seq_emit_event(
                    seq,
                    TUNNER_SEQ_EVT_LOOP_WRAP,
                    seq->sample_position,
                    seq->loop_end_tick,
                    expected_wrap_s,
                    bpm_now,
                    0u,
                    0u,
                    0u,
                    0u,
                    0u
                );

                seq->loop_count++;
                double loop_span = (double)(seq->loop_end_tick - seq->loop_start_tick);
                double overshoot_ticks = tick_now - (double)seq->loop_end_tick;
                if (overshoot_ticks < 0.0) overshoot_ticks = 0.0;
                if (loop_span > 0.0 && overshoot_ticks >= loop_span) {
                    overshoot_ticks = fmod(overshoot_ticks, loop_span);
                }

                if (seq->use_override_bpm) {
                    double overshoot_s = (overshoot_ticks * 60.0 * (double)seq->sample_rate) /
                                         (seq->override_bpm * (double)TUNNER_SEQ_PPQ);
                    seq->anchor_tick = (double)seq->loop_start_tick;
                    seq->anchor_sample_f = (double)seq->sample_position - overshoot_s;
                    tick_now = (double)seq->loop_start_tick + overshoot_ticks;
                } else {
                    double wrap_target_s = tunner_tempo_map_ticks_to_samples(
                        tbank,
                        (double)seq->loop_start_tick + overshoot_ticks,
                        seq->sample_rate
                    );
                    seq->timeline_sample_offset = wrap_target_s - (double)seq->sample_position;
                    tick_now = (double)seq->loop_start_tick + overshoot_ticks;
                    bpm_now = tunner_tempo_map_bpm_at_tick(tbank, tick_now);
                }

                seq->next_event_idx = _seq_find_first_event_at_or_after(
                    sbank,
                    (double)seq->loop_start_tick
                );
                if ((seq->loop_start_tick % tpb) == 0ull) {
                    seq->last_emitted_beat = UINT64_MAX;
                } else {
                    seq->last_emitted_beat = seq->loop_start_tick / tpb;
                }
            }

            seq->current_tick = tick_now;
            seq->current_bpm = bpm_now;

            /* 3a. NoteOff de voces cuya duracion concluye en tick_now */
            for (uint32_t v = 0u; v < TUNNER_SEQ_MAX_VOICES; v++) {
                TunnerSeqVoice* voice = &seq->voices[v];
                if (voice->active && !voice->releasing &&
                    tick_now + TUNNER_SEQ_TICK_EPS >= voice->end_tick) {
                    voice->releasing = 1u;
                    _seq_emit_event(
                        seq,
                        TUNNER_SEQ_EVT_NOTE_OFF,
                        seq->sample_position,
                        (uint64_t)llround(voice->end_tick),
                        (double)seq->sample_position,
                        bpm_now,
                        0u,
                        0u,
                        voice->midi_note,
                        0u,
                        0u
                    );
                }
            }

            /* 3b. Pulso de metronomo exacto por muestra */
            uint64_t beat_idx = (uint64_t)floor((tick_now + TUNNER_SEQ_TICK_EPS) / (double)tpb);
            if (seq->last_emitted_beat == UINT64_MAX || beat_idx > seq->last_emitted_beat) {
                uint64_t beat_tick = beat_idx * tpb;
                uint32_t m_idx = (uint32_t)(beat_idx / num);
                uint32_t b_in_m = (uint32_t)(beat_idx % num);
                uint8_t is_down = (b_in_m == 0u) ? 1u : 0u;

                double expected_s;
                if (seq->use_override_bpm) {
                    expected_s = seq->anchor_sample_f +
                        (((double)beat_tick - seq->anchor_tick) * 60.0 * (double)seq->sample_rate) /
                        (seq->override_bpm * (double)TUNNER_SEQ_PPQ);
                } else {
                    expected_s = tunner_tempo_map_ticks_to_samples(
                        tbank,
                        (double)beat_tick,
                        seq->sample_rate
                    ) - seq->timeline_sample_offset;
                }

                _seq_trigger_click(seq, is_down);
                _seq_emit_event(
                    seq,
                    is_down ? TUNNER_SEQ_EVT_METRONOME_DOWNBEAT : TUNNER_SEQ_EVT_METRONOME_BEAT,
                    seq->sample_position,
                    beat_tick,
                    expected_s,
                    bpm_now,
                    m_idx,
                    b_in_m,
                    0u,
                    is_down ? 127u : 90u,
                    is_down
                );
                seq->last_emitted_beat = beat_idx;
            }

            /* 3c. NoteOn de partitura exacto por muestra */
            while (seq->next_event_idx < sbank->count) {
                const TunnerSeqNoteEvent* note = &sbank->events[seq->next_event_idx];
                if ((double)note->start_tick > tick_now + TUNNER_SEQ_TICK_EPS) {
                    break;
                }

                double expected_note_s;
                if (seq->use_override_bpm) {
                    expected_note_s = seq->anchor_sample_f +
                        (((double)note->start_tick - seq->anchor_tick) * 60.0 * (double)seq->sample_rate) /
                        (seq->override_bpm * (double)TUNNER_SEQ_PPQ);
                } else {
                    expected_note_s = tunner_tempo_map_ticks_to_samples(
                        tbank,
                        (double)note->start_tick,
                        seq->sample_rate
                    ) - seq->timeline_sample_offset;
                }

                uint64_t note_beat = note->start_tick / tpb;
                _seq_trigger_note_on(seq, note);
                _seq_emit_event(
                    seq,
                    TUNNER_SEQ_EVT_NOTE_ON,
                    seq->sample_position,
                    note->start_tick,
                    expected_note_s,
                    bpm_now,
                    (uint32_t)(note_beat / num),
                    (uint32_t)(note_beat % num),
                    note->midi_note,
                    note->velocity,
                    0u
                );
                seq->next_event_idx++;
            }

            seq->sample_position++;
        }

        /* 4. Sintesis audio libre de clics (incluso colas de liberacion en pausa/stop) */
        float click_s = _seq_render_clicks_sample(seq);
        float note_s = _seq_render_voices_sample(seq);

        seq->metronome_buf_l[i] = click_s;
        seq->metronome_buf_r[i] = click_s;
        seq->score_buf_l[i] = note_s;
        seq->score_buf_r[i] = note_s;
    }

    /* Actualizar lectura final de tick/bpm al final del bloque */
    if (seq->state == TUNNER_SEQ_PLAYING) {
        if (seq->use_override_bpm) {
            seq->current_tick = seq->anchor_tick +
                (((double)seq->sample_position - seq->anchor_sample_f) *
                 seq->override_bpm * (double)TUNNER_SEQ_PPQ) /
                (60.0 * (double)seq->sample_rate);
            seq->current_bpm = seq->override_bpm;
        } else {
            double timeline_s = (double)seq->sample_position + seq->timeline_sample_offset;
            seq->current_tick = _seq_tempo_map_samples_to_ticks(tbank, timeline_s, seq->sample_rate);
            seq->current_bpm = tunner_tempo_map_bpm_at_tick(tbank, seq->current_tick);
        }
    }

    _seq_update_snapshot(seq);
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_read_snapshot(
    const TunnerSequencer* seq,
    TunnerSeqTransportSnapshot* out_snapshot
) {
    if (seq == NULL || out_snapshot == NULL) return -1;
    uint64_t s1 = 0ull;
    uint64_t s2 = 0ull;
    int retries = 0;
    do {
        s1 = atomic_load_explicit(&seq->snapshot_seq, memory_order_acquire);
        if ((s1 & 1ull) != 0ull) {
            retries++;
            continue;
        }
        memcpy(out_snapshot, &seq->snapshot, sizeof(TunnerSeqTransportSnapshot));
        s2 = atomic_load_explicit(&seq->snapshot_seq, memory_order_acquire);
        retries++;
    } while ((s1 != s2 || (s1 & 1ull) != 0ull) && retries < 8);
    return 0;
}

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_drain_events(
    TunnerSequencer* seq,
    TunnerSeqEmittedEvent* out_events,
    uint32_t max_events
) {
    if (seq == NULL || out_events == NULL || max_events == 0u) return -1;
    TunnerSeqEventRing* ring = &seq->event_ring;
    uint32_t r = atomic_load_explicit(&ring->read_idx, memory_order_relaxed);
    uint32_t w = atomic_load_explicit(&ring->write_idx, memory_order_acquire);
    uint32_t avail = w - r;
    uint32_t to_read = (avail < max_events) ? avail : max_events;
    for (uint32_t i = 0u; i < to_read; i++) {
        out_events[i] = ring->slots[(r + i) & TUNNER_SEQ_EVENT_MASK];
    }
    atomic_store_explicit(&ring->read_idx, r + to_read, memory_order_release);
    return (int32_t)to_read;
}
