#include "../dsp/tunner_dsp.h"
#include "../engine/tunner_sequencer.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum { SAMPLE_RATE = 48000, FRAMES = 128, BLOCKS = 8192, ROUNDS = 5 };
static const double budget_percent = 5.0;
static volatile float checksum;

static int measure_sequencer(double *percent) {
    TunnerSequencer *seq = tunner_sequencer_create(SAMPLE_RATE);
    if (seq == NULL) return 0;
    TunnerSeqNoteEvent notes[] = {
        {0, 120000, 60, 100, 0, 0, 0.2f},
        {0, 120000, 64, 100, 0, 0, 0.2f},
        {0, 120000, 67, 100, 0, 0, 0.2f},
        {0, 120000, 72, 100, 0, 0, 0.2f},
    };
    if (tunner_sequencer_set_score_notes(seq, notes, 4, 120000) != 0 ||
        tunner_sequencer_play(seq) != 0) {
        tunner_sequencer_destroy(seq);
        return 0;
    }
    clock_t start = clock();
    for (int i = 0; i < BLOCKS; ++i) {
        tunner_sequencer_process_block(seq, FRAMES);
        checksum += seq->score_buf_l[0] + seq->metronome_buf_l[0];
    }
    clock_t end = clock();
    int active = 0;
    for (unsigned i = 0; i < TUNNER_SEQ_MAX_VOICES; ++i) {
        if (seq->voices[i].active) ++active;
    }
    tunner_sequencer_destroy(seq);
    if (active != 4) return 0;
    if (start == (clock_t)-1 || end == (clock_t)-1 || end <= start) return 0;
    *percent = 100.0 * (double)(end - start) / CLOCKS_PER_SEC /
        ((double)BLOCKS * FRAMES / SAMPLE_RATE);
    return 1;
}

static int measure_dsp(double *percent) {
    float input[FRAMES], a[FRAMES], b[FRAMES], out[FRAMES];
    for (int i = 0; i < FRAMES; ++i) {
        input[i] = (float)i / FRAMES;
        b[i] = 1.0f - input[i];
    }
    clock_t start = clock();
    for (int i = 0; i < BLOCKS; ++i) {
        memcpy(a, input, sizeof(a));
        tunner_apply_gain(a, FRAMES, 0.5f);
        tunner_vector_sum(a, b, out, FRAMES);
        checksum += out[i % FRAMES];
    }
    clock_t end = clock();
    if (start == (clock_t)-1 || end == (clock_t)-1 || end <= start) return 0;
    *percent = 100.0 * (double)(end - start) / CLOCKS_PER_SEC /
        ((double)BLOCKS * FRAMES / SAMPLE_RATE);
    return 1;
}

static int compare(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

int main(void) {
    double sequencer[ROUNDS], dsp[ROUNDS];
    for (int i = 0; i < ROUNDS; ++i) {
        if (!measure_sequencer(&sequencer[i]) || !measure_dsp(&dsp[i])) {
            fprintf(stderr, "No se pudo medir el procesamiento nativo.\n");
            return EXIT_FAILURE;
        }
        printf("Ronda %d: secuenciador %.3f%%, DSP %.3f%%\n",
            i + 1, sequencer[i], dsp[i]);
    }
    qsort(sequencer, ROUNDS, sizeof(double), compare);
    qsort(dsp, ROUNDS, sizeof(double), compare);
    double seq_median = sequencer[ROUNDS / 2], dsp_median = dsp[ROUNDS / 2];
    double budget_us = 1000000.0 * FRAMES / SAMPLE_RATE;
    printf("Mediana: secuenciador %.3f%% (%.2f us/bloque), DSP %.3f%% (%.2f us/bloque)\n",
        seq_median, seq_median * budget_us / 100.0,
        dsp_median, dsp_median * budget_us / 100.0);
    return seq_median < budget_percent && dsp_median < budget_percent
        ? EXIT_SUCCESS : EXIT_FAILURE;
}
