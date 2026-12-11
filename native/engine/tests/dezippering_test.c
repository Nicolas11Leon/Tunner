#include "tunner_audio_engine.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void dc(void *user, float *l, float *r, uint32_t n, uint32_t sr) {
    (void)sr;
    *(unsigned *)user += n;
    for (uint32_t i = 0; i < n; ++i) l[i] = r[i] = 0.5f;
}
static void command(TunnerAudioEngine *e, uint32_t type, uint32_t flag, float value) {
    if (tunner_engine_enqueue_scalar(e, type, 0, 0, flag, value, 0) != 0) abort();
}
static void render(TunnerAudioEngine *e, float *l, float *r, uint32_t n) {
    if (tunner_engine_render_block_planar(e, NULL, NULL, l, r, n)) abort();
}
static int close_to(float a, float b, float tol) { return fabsf(a-b) < tol; }
static int check_transition(uint32_t sr, uint32_t type, int gain_control, float duration_ms) {
    enum { B = 32 }; float l[B], r[B]; unsigned pulled = 0;
    TunnerAudioEngine *e = tunner_engine_create(sr, B);
    if (!e) return 0;
    tunner_engine_set_track_pull_callback(e, 0, dc, &pulled);
    command(e, TUNNER_CMD_SET_MASTER_LIMITER, 0, 0);
    command(e, TUNNER_CMD_SET_DEZIPPER_MS, 0, duration_ms);
    render(e, l, r, B); float base = l[B-1], previous = base;
    if (base < 0.1f) return 0;
    command(e, type, 1, gain_control ? -96.0f : 0.0f);
    unsigned n = (unsigned)lround((double)sr * (double)duration_ms * 0.001);
    unsigned done = 0;
    while (done < n + B) {
        render(e, l, r, B);
        for (unsigned i = 0; i < B; ++i) {
            if (l[i] > previous + 0.0001f || fabsf(l[i]-previous) > base / n + 0.0001f || !close_to(l[i], r[i], 0.0001f)) return 0;
            previous = l[i];
        }
        done += B;
    }
    if (!close_to(previous, 0, 0.0001f) || pulled < n) return 0;
    command(e, type, 0, 0); render(e, l, r, B);
    if (!(l[0] > 0 && l[B-1] > l[0])) return 0;
    float before = l[B-1]; command(e, type, 1, gain_control ? -96.0f : 0.0f); render(e, l, r, B);
    if (!(l[0] < before && before-l[0] <= base / n + 0.0001f)) return 0;
    tunner_engine_destroy(e); return 1;
}
static int check_route(void) {
    enum { B = 32 }; float l[B], r[B]; unsigned pulled = 0;
    TunnerAudioEngine *e = tunner_engine_create(48000, B);
    if (!e) return 0;
    tunner_engine_set_track_pull_callback(e, 0, dc, &pulled);
    command(e, TUNNER_CMD_SET_MASTER_LIMITER, 0, 0);
    render(e, l, r, B); float base = l[B-1];
    if (tunner_engine_enqueue_scalar(e, TUNNER_CMD_SET_TRACK_ROUTE_BUS, 0, 1, 0, 0, 0)) return 0;
    for (unsigned b = 0; b < 9; ++b) {
        render(e, l, r, B);
        for (unsigned i = 0; i < B; ++i)
            if (!close_to(l[i], base, 0.0001f) || !close_to(r[i], base, 0.0001f)) return 0;
    }
    tunner_engine_destroy(e); return 1;
}
static int check_clip_and_sequencer(void) {
    enum { B = 32, N = 512 }; float l[B], r[B], samples[N];
    for (unsigned i = 0; i < N; ++i) samples[i] = 0.5f;
    TunnerAudioEngine *e = tunner_engine_create(48000, B);
    if (!e) return 0;
    command(e, TUNNER_CMD_SET_MASTER_LIMITER, 0, 0);
    int slot = tunner_engine_play_pcm_clip(e, 0, TUNNER_CLIP_CAT_CHANNEL,
                                          samples, samples, N, 48000, 1, 1.0f, 1.0f);
    if (slot < 0) return 0;
    for (unsigned i = 0; i < 4; ++i) render(e, l, r, B);
    float previous = l[B-1], base = previous;
    if (base < 0.1f || tunner_engine_set_clip_gain(e, (uint32_t)slot, 0.0f)) return 0;
    for (unsigned b = 0; b < 8; ++b) {
        render(e, l, r, B);
        for (unsigned i = 0; i < B; ++i) {
            if (l[i] > previous + 0.0001f || fabsf(l[i]-previous) > base/240 + 0.0001f) return 0;
            previous = l[i];
        }
    }
    if (!close_to(previous, 0, 0.0001f)) return 0;
    TunnerSequencer *seq = tunner_engine_get_sequencer(e);
    if (tunner_sequencer_set_metronome_gain(seq, 0.0) || tunner_sequencer_set_score_gain(seq, 0.0)) return 0;
    render(e, l, r, B);
    if (!close_to(seq->metronome_gain, 1.0f - (float)B/240.0f, 0.0001f) ||
        !close_to(seq->score_gain, seq->metronome_gain, 0.0001f)) return 0;
    for (unsigned i = 0; i < 7; ++i) render(e, l, r, B);
    if (seq->metronome_gain != 0.0f || seq->score_gain != 0.0f) return 0;
    tunner_engine_destroy(e); return 1;
}
int main(void) {
    const uint32_t types[] = {TUNNER_CMD_SET_TRACK_MUTE, TUNNER_CMD_SET_BUS_MUTE, TUNNER_CMD_SET_MASTER_MUTE};
    for (unsigned i = 0; i < sizeof(types)/sizeof(types[0]); ++i)
        if (!check_transition(48000, types[i], 0, 5.0f) || !check_transition(44100, types[i], 0, 5.0f) || !check_transition(48000, types[i], 0, 20.0f)) {
            fprintf(stderr, "mute transition failed: %u\n", types[i]); return 1;
        }
    const uint32_t gains[] = {TUNNER_CMD_SET_TRACK_GAIN_DB, TUNNER_CMD_SET_BUS_GAIN_DB, TUNNER_CMD_SET_MASTER_GAIN_DB};
    for (unsigned i = 0; i < sizeof(gains)/sizeof(gains[0]); ++i)
        if (!check_transition(48000, gains[i], 1, 5.0f) || !check_transition(44100, gains[i], 1, 5.0f) || !check_transition(48000, gains[i], 1, 20.0f)) {
            fprintf(stderr, "gain transition failed: %u\n", gains[i]); return 1;
        }
    if (!check_clip_and_sequencer()) { fputs("clip or sequencer gain failed\n", stderr); return 1; }
    if (!check_route()) { fputs("route crossfade failed\n", stderr); return 1; }
    puts("dezippering gain, mute and route transitions passed"); return 0;
}
