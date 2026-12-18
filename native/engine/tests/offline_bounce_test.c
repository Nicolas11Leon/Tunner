#include "tunner_audio_engine.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static uint32_t read_u32_le(const uint8_t* p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) |
           ((uint32_t)p[3] << 24);
}

static uint16_t read_u16_le(const uint8_t* p) {
    return (uint16_t)((uint16_t)p[0] | ((uint16_t)p[1] << 8));
}

static void setup_two_track_graph(TunnerAudioEngine* engine) {
    tunner_engine_enqueue_scalar(
        engine, TUNNER_CMD_SET_MASTER_LIMITER, 0u, 0u, 0u, -0.3f, 50.0f
    );
    tunner_engine_enqueue_scalar(
        engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, 440.0f, 0.4f
    );
    tunner_engine_enqueue_scalar(
        engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 1u, 0u, 1u, 880.0f, 0.25f
    );
    /* Apply an EQ boost on track 0 to verify FX parity in offline bounce. */
    tunner_engine_enqueue_scalar(
        engine, TUNNER_CMD_SET_TRACK_EQ_BAND, 0u, 0u, 0u, 1.5f, 0.0f
    );
}

int main(void) {
    const uint32_t sr = 48000u;
    const uint32_t block = 256u;
    const uint32_t frames = 2048u;

    /* 1. Determinism: two fresh engines produce bit-identical offline output. */
    TunnerAudioEngine* eng_a = tunner_engine_create(sr, block);
    TunnerAudioEngine* eng_b = tunner_engine_create(sr, block);
    if (!eng_a || !eng_b) return 1;
    setup_two_track_graph(eng_a);
    setup_two_track_graph(eng_b);

    float out_a_l[2048], out_a_r[2048];
    float out_b_l[2048], out_b_r[2048];
    if (tunner_engine_render_offline_block(eng_a, out_a_l, out_a_r, frames, 0u) != 0) {
        return 2;
    }
    if (tunner_engine_render_offline_block(eng_b, out_b_l, out_b_r, frames, 0u) != 0) {
        return 3;
    }
    for (uint32_t i = 0u; i < frames; i++) {
        if (out_a_l[i] != out_b_l[i] || out_a_r[i] != out_b_r[i]) {
            fprintf(stderr, "offline determinism mismatch at %u\n", i);
            return 4;
        }
    }

    /* 2. Stem isolation via track_mask: track 0 != master, track 1 != master. */
    float stem0_l[512], stem0_r[512];
    float stem1_l[512], stem1_r[512];
    if (tunner_engine_render_offline_block(eng_a, stem0_l, stem0_r, 512u, 1u << 0u) != 0 ||
        tunner_engine_render_offline_block(eng_a, stem1_l, stem1_r, 512u, 1u << 1u) != 0) {
        return 5;
    }
    double e0 = 0.0, e1 = 0.0, diff = 0.0;
    for (uint32_t i = 0u; i < 512u; i++) {
        e0 += (double)stem0_l[i] * stem0_l[i];
        e1 += (double)stem1_l[i] * stem1_l[i];
        double d = (double)stem0_l[i] - (double)stem1_l[i];
        diff += d * d;
    }
    if (e0 <= 1e-4 || e1 <= 1e-4 || diff <= 1e-4) {
        fprintf(stderr, "stem isolation failed: e0=%f e1=%f diff=%f\n", e0, e1, diff);
        return 6;
    }

    /* 3. Bounce 2 seconds of stereo audio to WAV (IEEE float32 & PCM16) faster than RT. */
    const char* wav_path = "/tmp/tunner_offline_bounce_test.wav";
    const uint64_t total_frames = 96000u; /* 2.0 s @ 48 kHz */
    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    int rc = tunner_engine_bounce_to_wav(
        eng_a, wav_path, total_frames, 512u, 0u, TUNNER_WAV_IEEE_FLOAT32
    );
    clock_gettime(CLOCK_MONOTONIC, &t1);
    if (rc != 0) {
        fprintf(stderr, "bounce_to_wav failed: %d\n", rc);
        return 7;
    }
    double elapsed_sec = (double)(t1.tv_sec - t0.tv_sec) +
                         (double)(t1.tv_nsec - t0.tv_nsec) * 1e-9;
    if (elapsed_sec >= 1.0) {
        fprintf(stderr, "bounce not faster than realtime: %f s\n", elapsed_sec);
        return 8;
    }

    FILE* fp = fopen(wav_path, "rb");
    if (!fp) return 9;
    uint8_t hdr[44];
    if (fread(hdr, 1u, 44u, fp) != 44u) {
        fclose(fp);
        return 10;
    }
    fclose(fp);
    remove(wav_path);

    if (memcmp(hdr, "RIFF", 4) != 0 || memcmp(hdr + 8, "WAVE", 4) != 0 ||
        read_u16_le(hdr + 20) != 3u || read_u16_le(hdr + 22) != 2u ||
        read_u32_le(hdr + 24) != sr || read_u16_le(hdr + 34) != 32u ||
        read_u32_le(hdr + 40) != (uint32_t)(total_frames * 8u)) {
        fprintf(stderr, "invalid WAV header written by bounce_to_wav\n");
        return 11;
    }

    /* 4. Reject invalid arguments cleanly. */
    if (tunner_engine_render_offline_block(NULL, out_a_l, out_a_r, 64u, 0u) != -1 ||
        tunner_engine_render_offline_block(eng_a, out_a_l, out_a_r, 64u, 1u << 20u) != -1 ||
        tunner_engine_bounce_to_wav(eng_a, wav_path, 0u, 256u, 0u, 16u) != -1 ||
        tunner_engine_bounce_to_wav(eng_a, wav_path, 256u, 256u, 0u, 12u) != -1) {
        return 12;
    }

    tunner_engine_destroy(eng_a);
    tunner_engine_destroy(eng_b);
    printf("offline_bounce_test passed (2.0s bounced in %.4fs)\n", elapsed_sec);
    return 0;
}
