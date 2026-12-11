#include "tunner_sequencer_internal.h"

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

TUNNER_SEQ_INTERNAL int32_t _seq_enqueue_simple(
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
