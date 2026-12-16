#ifndef TUNNER_SEQUENCER_V1_FIXTURE_H
#define TUNNER_SEQUENCER_V1_FIXTURE_H

#include <stddef.h>
#include <stdint.h>

/* Frozen ABI contract captured from the pre-modularization public header. */
typedef struct TunnerSequencer {
    uint32_t sample_rate;
    uint32_t state;
    uint32_t metronome_enabled;
    uint32_t score_enabled;
    float metronome_gain;
    float score_gain;
    uint64_t frozen_v1_storage[49449];
} TunnerSequencer;

_Static_assert(offsetof(TunnerSequencer, sample_rate) == 0u,
               "TunnerSequencer v1 sample_rate offset changed");
_Static_assert(offsetof(TunnerSequencer, metronome_gain) == 16u,
               "TunnerSequencer v1 metronome_gain offset changed");
_Static_assert(offsetof(TunnerSequencer, score_gain) == 20u,
               "TunnerSequencer v1 score_gain offset changed");
_Static_assert(sizeof(TunnerSequencer) == 395616u,
               "TunnerSequencer v1 size changed");

void tunner_sequencer_init(TunnerSequencer* seq, uint32_t sample_rate);
int32_t tunner_sequencer_set_metronome_gain(
    TunnerSequencer* seq, double linear_gain
);
void tunner_sequencer_process_block(TunnerSequencer* seq, uint32_t frame_count);

#endif
