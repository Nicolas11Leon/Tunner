#include "tunner_audio_engine.h"
#include <math.h>
#include <stdio.h>

#define FRAMES 4800u
#define BLOCK 240u
#define PI 3.14159265358979323846

static double tone_power(const float* samples, unsigned channel, double hz) {
    double re = 0.0, im = 0.0;
    for (unsigned i = 0; i < FRAMES; ++i) {
        double phase = 2.0 * PI * hz * i / 48000.0;
        double x = samples[2u * i + channel];
        re += x * cos(phase);
        im += x * sin(phase);
    }
    return re * re + im * im;
}

int main(void) {
    TunnerAudioEngine* engine = tunner_engine_create(48000u, BLOCK);
    if (!engine) return 1;
    float a[FRAMES], b[FRAMES], block[BLOCK * 2u];
    static float output[FRAMES * 2u], capture[FRAMES * 2u], cap_l[FRAMES], cap_r[FRAMES];
    for (unsigned i = 0; i < FRAMES; ++i) {
        a[i] = 0.1f * (float)sin(2.0 * PI * 440.0 * i / 48000.0);
        b[i] = 0.1f * (float)sin(2.0 * PI * 880.0 * i / 48000.0);
    }
    if (tunner_engine_load_track_buffer(engine, 7u, a, NULL, FRAMES, 1u) ||
        tunner_engine_load_track_buffer(engine, 8u, b, NULL, FRAMES, 1u) ||
        tunner_engine_enqueue_scalar(engine, TUNNER_CMD_SET_TRACK_GAIN_DB,
            8u, 0u, 0u, -60.0f, 0.0f) ||
        tunner_engine_set_split_cue(engine, 1u, 1u << 8u)) return 2;
    if (tunner_engine_set_split_cue(engine, 1u, 1u << 20u) != -1) return 3;
    for (unsigned i = 0; i < FRAMES / BLOCK; ++i)
        tunner_engine_render_block(engine, NULL, block, BLOCK);
    tunner_engine_set_master_capture_enabled(engine, 1);
    for (unsigned i = 0; i < FRAMES / BLOCK; ++i)
        tunner_engine_render_block(engine, NULL, output + 2u * i * BLOCK, BLOCK);
    if (tunner_engine_read_master_pcm(engine, cap_l, cap_r, FRAMES) != FRAMES) return 4;
    for (unsigned i = 0; i < FRAMES; ++i) {
        capture[2u * i] = cap_l[i];
        capture[2u * i + 1u] = cap_r[i];
    }
    double master_a = tone_power(output, 1u, 440.0);
    double master_b = tone_power(output, 1u, 880.0);
    double cue_a = tone_power(output, 0u, 440.0);
    double cue_b = tone_power(output, 0u, 880.0);
    if (master_a < 1.0 || master_b > master_a * 0.01 ||
        cue_b < 1.0 || cue_a > cue_b * 0.01 ||
        tone_power(capture, 0u, 440.0) < 1.0 ||
        tone_power(capture, 1u, 880.0) > master_a * 0.01) return 5;
    tunner_engine_set_master_capture_enabled(engine, 0);
    if (tunner_engine_set_split_cue(engine, 1u, 0u)) return 6;
    /* Drain the lookahead from the previous selection. */
    for (unsigned i = 0; i < FRAMES / BLOCK; ++i)
        tunner_engine_render_block(engine, NULL, block, BLOCK);
    for (unsigned i = 0; i < FRAMES / BLOCK; ++i)
        tunner_engine_render_block(engine, NULL, output + 2u * i * BLOCK, BLOCK);
    if (tone_power(output, 0u, 880.0) > 0.01) return 7;
    if (tunner_engine_set_split_cue(engine, 0u, 0u)) return 8;
    for (unsigned i = 0; i < FRAMES / BLOCK; ++i)
        tunner_engine_render_block(engine, NULL, output + 2u * i * BLOCK, BLOCK);
    if (tone_power(output, 1u, 440.0) < 1.0) return 9;
    tunner_engine_destroy(engine);
    puts("Split-Cue: routing, pre-fader, capture, silence and stereo restoration passed");
    return 0;
}
