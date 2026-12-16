#include "tunner_sequencer_internal.h"

TUNNER_SEQ_INTERNAL double _seq_clamp_bpm(double bpm) {
    if (!isfinite(bpm)) return TUNNER_SEQ_DEFAULT_BPM;
    if (bpm < TUNNER_SEQ_MIN_BPM) return TUNNER_SEQ_MIN_BPM;
    if (bpm > TUNNER_SEQ_MAX_BPM) return TUNNER_SEQ_MAX_BPM;
    return bpm;
}

TUNNER_SEQ_INTERNAL float _seq_clamp_f(float v, float lo, float hi) {
    if (!isfinite(v)) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

TUNNER_SEQ_INTERNAL double _seq_midi_to_hz(uint8_t midi_note) {
    return TUNNER_SEQ_A4_HZ * pow(2.0, ((double)midi_note - (double)TUNNER_SEQ_A4_MIDI) / 12.0);
}

TUNNER_SEQ_INTERNAL uint64_t _seq_compute_ticks_per_beat(uint32_t denominator) {
    if (denominator == 0u) return TUNNER_SEQ_PPQ;
    uint64_t tpb = ((uint64_t)TUNNER_SEQ_PPQ * 4ull) / (uint64_t)denominator;
    return (tpb > 0ull) ? tpb : (uint64_t)TUNNER_SEQ_PPQ;
}

TUNNER_SEQ_INTERNAL void _seq_init_default_tempo_bank(TunnerSeqTempoBank* bank, double bpm) {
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

TUNNER_SEQ_INTERNAL double _seq_tempo_map_samples_to_ticks(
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

TUNNER_SEQ_INTERNAL uint32_t _seq_find_first_event_at_or_after(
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

TUNNER_SEQ_INTERNAL void _seq_panic_release_voices(TunnerSequencer* seq) {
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

TUNNER_SEQ_INTERNAL void _seq_emit_event(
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
