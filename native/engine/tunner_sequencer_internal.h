#ifndef TUNNER_SEQUENCER_INTERNAL_H
#define TUNNER_SEQUENCER_INTERNAL_H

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

#if defined(__GNUC__) || defined(__clang__)
#define TUNNER_SEQ_INTERNAL __attribute__((visibility("hidden")))
#else
#define TUNNER_SEQ_INTERNAL
#endif

typedef struct TunnerSeqGainState {
    float metronome_gain_target, metronome_gain_step;
    float score_gain_target, score_gain_step;
    uint32_t metronome_gain_remaining, score_gain_remaining;
    float ramp_ms;
} TunnerSeqGainState;

TUNNER_SEQ_INTERNAL void tunner_sequencer_process_with_gain_state(
    TunnerSequencer* seq, uint32_t frame_count, TunnerSeqGainState* gain_state);

TUNNER_SEQ_INTERNAL double _seq_clamp_bpm(double bpm);
TUNNER_SEQ_INTERNAL float _seq_clamp_f(float v, float lo, float hi);
TUNNER_SEQ_INTERNAL double _seq_midi_to_hz(uint8_t midi_note);
TUNNER_SEQ_INTERNAL uint64_t _seq_compute_ticks_per_beat(uint32_t denominator);
TUNNER_SEQ_INTERNAL void _seq_init_default_tempo_bank(TunnerSeqTempoBank* bank, double bpm);
TUNNER_SEQ_INTERNAL double _seq_tempo_map_samples_to_ticks(
    const TunnerSeqTempoBank* bank,
    double samples,
    uint32_t sample_rate
);
TUNNER_SEQ_INTERNAL uint32_t _seq_find_first_event_at_or_after(
    const TunnerSeqScoreBank* bank,
    double tick
);
TUNNER_SEQ_INTERNAL void _seq_panic_release_voices(TunnerSequencer* seq);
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
);
TUNNER_SEQ_INTERNAL void _seq_trigger_click_with_gain(
    TunnerSequencer* seq,
    uint8_t is_downbeat,
    float gain_scale,
    uint8_t force
);
TUNNER_SEQ_INTERNAL void _seq_trigger_click(TunnerSequencer* seq, uint8_t is_downbeat);
TUNNER_SEQ_INTERNAL void _seq_trigger_note_on(
    TunnerSequencer* seq,
    const TunnerSeqNoteEvent* note
);
TUNNER_SEQ_INTERNAL void _seq_gain_set(float current, float target, uint32_t sample_rate,
                          float ramp_ms, float* stored_target, float* step, uint32_t* remaining);
TUNNER_SEQ_INTERNAL float _seq_gain_next(float* current, float target, float step, uint32_t* remaining);
TUNNER_SEQ_INTERNAL float _seq_render_clicks_sample(TunnerSequencer* seq, TunnerSeqGainState* gain_state);
TUNNER_SEQ_INTERNAL float _seq_render_voices_sample(TunnerSequencer* seq, TunnerSeqGainState* gain_state);
TUNNER_SEQ_INTERNAL void _seq_seek_to_tick_internal(TunnerSequencer* seq, uint64_t target_tick);
TUNNER_SEQ_INTERNAL void _seq_apply_command(TunnerSequencer* seq, const TunnerSeqCommand* cmd, TunnerSeqGainState* gain_state);
TUNNER_SEQ_INTERNAL void _seq_update_snapshot(TunnerSequencer* seq);
TUNNER_SEQ_INTERNAL int32_t _seq_enqueue_simple(
    TunnerSequencer* seq,
    uint32_t type,
    uint32_t u1,
    uint32_t u2,
    uint64_t u64_1,
    uint64_t u64_2,
    double d1
);

#endif
