#include "tunner_dj_fx.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static float compute_rms(const float* buf, uint32_t frames) {
    double sum = 0.0;
    for (uint32_t i = 0u; i < frames; i++) {
        sum += (double)buf[i] * (double)buf[i];
    }
    return (frames > 0u) ? (float)sqrt(sum / (double)frames) : 0.0f;
}

int main(void) {
    const uint32_t sr = 48000u;
    const uint32_t frames = 4096u;
    float left[4096];
    float right[4096];

    /* 1. Sub-bass 60 Hz: isolating Bass preserves energy; muting Bass attenuates > 20 dB */
    for (uint32_t i = 0u; i < frames; i++) {
        float s = 0.8f * sinf(2.0f * 3.14159265f * 60.0f * (float)i / (float)sr);
        left[i] = s;
        right[i] = s;
    }

    TunnerDjStemsIsolator iso;
    tunner_dj_stems_init(&iso, sr);
    tunner_dj_stems_set_gains(&iso, 0.0f, 0.0f, 1.0f, 0.0f, 0.0f);
    tunner_dj_stems_process_stereo(&iso, left, right, frames);
    float bass_solo_rms = compute_rms(left + 1024u, frames - 1024u);
    assert(bass_solo_rms > 0.45f);

    for (uint32_t i = 0u; i < frames; i++) {
        float s = 0.8f * sinf(2.0f * 3.14159265f * 60.0f * (float)i / (float)sr);
        left[i] = s;
        right[i] = s;
    }
    tunner_dj_stems_init(&iso, sr);
    tunner_dj_stems_set_gains(&iso, 1.0f, 1.0f, 0.0f, 1.0f, 0.0f);
    tunner_dj_stems_process_stereo(&iso, left, right, frames);
    float bass_muted_rms = compute_rms(left + 2048u, frames - 2048u);
    assert(bass_muted_rms < bass_solo_rms * 0.1f);

    /* 2. Center-panned 1 kHz vocal tone goes to Vocals, side-panned 1 kHz goes to Other */
    for (uint32_t i = 0u; i < frames; i++) {
        float s = 0.6f * sinf(2.0f * 3.14159265f * 1000.0f * (float)i / (float)sr);
        left[i] = s;
        right[i] = s;
    }
    tunner_dj_stems_init(&iso, sr);
    tunner_dj_stems_set_gains(&iso, 1.0f, 0.0f, 0.0f, 0.0f, 0.0f);
    tunner_dj_stems_process_stereo(&iso, left, right, frames);
    float center_vocal_rms = compute_rms(left + 1024u, frames - 1024u);
    assert(center_vocal_rms > 0.35f);

    /* Anti-phase side-only 1 kHz tone should be rejected by Vocals and kept in Other */
    for (uint32_t i = 0u; i < frames; i++) {
        float s = 0.6f * sinf(2.0f * 3.14159265f * 1000.0f * (float)i / (float)sr);
        left[i] = s;
        right[i] = -s;
    }
    tunner_dj_stems_init(&iso, sr);
    tunner_dj_stems_set_gains(&iso, 1.0f, 0.0f, 0.0f, 0.0f, 0.0f);
    tunner_dj_stems_process_stereo(&iso, left, right, frames);
    float side_in_vocal_rms = compute_rms(left + 1024u, frames - 1024u);
    assert(side_in_vocal_rms < 0.01f);

    for (uint32_t i = 0u; i < frames; i++) {
        float s = 0.6f * sinf(2.0f * 3.14159265f * 1000.0f * (float)i / (float)sr);
        left[i] = s;
        right[i] = -s;
    }
    tunner_dj_stems_init(&iso, sr);
    tunner_dj_stems_set_gains(&iso, 0.0f, 0.0f, 0.0f, 1.0f, 0.0f);
    tunner_dj_stems_process_stereo(&iso, left, right, frames);
    float side_in_other_rms = compute_rms(left + 1024u, frames - 1024u);
    assert(side_in_other_rms > 0.35f);

    /* 3. Complementary sum: Vocals + Drums + Bass + Other == unity magnitude */
    float mix_l[4096];
    float mix_r[4096];
    for (uint32_t i = 0u; i < frames; i++) {
        float t = (float)i / (float)sr;
        float s = 0.3f * sinf(2.0f * 3.14159265f * 80.0f * t) +
                  0.3f * sinf(2.0f * 3.14159265f * 1000.0f * t) +
                  0.2f * sinf(2.0f * 3.14159265f * 6000.0f * t);
        mix_l[i] = s;
        mix_r[i] = s;
    }
    float dry_rms = compute_rms(mix_l + 1024u, frames - 1024u);
    tunner_dj_stems_init(&iso, sr);
    tunner_dj_stems_set_gains(&iso, 1.0f, 1.0f, 1.0f, 1.0f, 0.0f);
    tunner_dj_stems_set_bypass(&iso, 0u, 0.0f);
    tunner_dj_stems_process_stereo(&iso, mix_l, mix_r, frames);
    float wet_rms = compute_rms(mix_l + 1024u, frames - 1024u);
    assert(fabsf(wet_rms - dry_rms) < 0.02f);

    printf("dj_stems_isolation_test passed (bass_solo=%.3f, bass_muted=%.4f, vocal=%.3f, other=%.3f, unity_diff=%.5f)\n",
           bass_solo_rms, bass_muted_rms, center_vocal_rms, side_in_other_rms, fabsf(wet_rms - dry_rms));
    return 0;
}
