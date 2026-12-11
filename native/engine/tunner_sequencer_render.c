#include "tunner_sequencer_internal.h"

TUNNER_SEQ_INTERNAL void tunner_sequencer_process_with_gain_state(
    TunnerSequencer* seq,
    uint32_t frame_count,
    TunnerSeqGainState* gain_state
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
            _seq_apply_command(seq, &q->slots[r & TUNNER_SEQ_CMD_MASK], gain_state);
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
        float click_s = _seq_render_clicks_sample(seq, gain_state);
        float note_s = _seq_render_voices_sample(seq, gain_state);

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

void tunner_sequencer_process_block(TunnerSequencer* seq, uint32_t frame_count) {
    tunner_sequencer_process_with_gain_state(seq, frame_count, NULL);
}
