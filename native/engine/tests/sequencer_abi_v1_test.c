/* Compile this consumer against the frozen header, link to the current engine. */
#include "fixtures/tunner_sequencer_v1.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct GuardedSequencer {
    TunnerSequencer seq;
    unsigned char guard[64];
} GuardedSequencer;

int main(void) {
    GuardedSequencer* guarded = malloc(sizeof(*guarded));
    if (!guarded) return 1;
    memset(guarded, 0xa5, sizeof(*guarded));
    tunner_sequencer_init(&guarded->seq, 48000u);
    tunner_sequencer_set_metronome_gain(&guarded->seq, 0.5);
    tunner_sequencer_process_block(&guarded->seq, 32u);
    for (size_t i = 0; i < sizeof(guarded->guard); ++i) {
        if (guarded->guard[i] != 0xa5) {
            free(guarded);
            return 2;
        }
    }
    if (guarded->seq.sample_rate != 48000u || guarded->seq.metronome_gain != 0.5f) {
        free(guarded);
        return 3;
    }
    free(guarded);
    puts("legacy preallocated sequencer ABI passed");
    return 0;
}
