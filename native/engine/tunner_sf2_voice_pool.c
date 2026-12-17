#include "third_party/tsf.h"
#include "tunner_sf2_synth_internal.h"

#include <stdatomic.h>
#include <stddef.h>
#include <string.h>

static void tunner_sf2_consume_declick_tail(
    TunnerSf2Synth* synth,
    uint32_t consumed_frames
) {
    const uint32_t left = synth->declick_frames_remaining - consumed_frames;
    if (left > 0u) {
        memmove(
            synth->declick_tail,
            &synth->declick_tail[consumed_frames * 2u],
            (size_t)left * 2u * sizeof(float)
        );
    }
    memset(
        &synth->declick_tail[left * 2u],
        0,
        (size_t)(TUNNER_SF2_DECLICK_FRAMES - left) * 2u * sizeof(float)
    );
    synth->declick_frames_remaining = left;
}

TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_mix_declick_interleaved(
    TunnerSf2Synth* synth,
    float* stereo_out,
    uint32_t frame_count
) {
    if (synth->declick_frames_remaining == 0u || frame_count == 0u) {
        return;
    }
    const uint32_t mix_frames = frame_count < synth->declick_frames_remaining
        ? frame_count
        : synth->declick_frames_remaining;
    for (uint32_t i = 0u; i < mix_frames; i++) {
        stereo_out[i * 2u] += synth->declick_tail[i * 2u];
        stereo_out[i * 2u + 1u] += synth->declick_tail[i * 2u + 1u];
    }
    tunner_sf2_consume_declick_tail(synth, mix_frames);
}

TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_mix_declick_planar(
    TunnerSf2Synth* synth,
    float* out_left,
    float* out_right,
    uint32_t frame_count
) {
    if (synth->declick_frames_remaining == 0u || frame_count == 0u) {
        return;
    }
    const uint32_t mix_frames = frame_count < synth->declick_frames_remaining
        ? frame_count
        : synth->declick_frames_remaining;
    for (uint32_t i = 0u; i < mix_frames; i++) {
        out_left[i] += synth->declick_tail[i * 2u];
        out_right[i] += synth->declick_tail[i * 2u + 1u];
    }
    tunner_sf2_consume_declick_tail(synth, mix_frames);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_voice_pool_stats(
    const TunnerSf2Synth* synth,
    TunnerSf2VoicePoolStats* out_stats
) {
    if (synth == NULL || synth->engine == NULL || out_stats == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    out_stats->max_voices = synth->max_voices;
    out_stats->active_voices =
        atomic_load_explicit(&synth->active_voices, memory_order_acquire);
    out_stats->releasing_voices =
        atomic_load_explicit(&synth->releasing_voices, memory_order_acquire);
    out_stats->peak_active_voices =
        atomic_load_explicit(&synth->peak_active_voices, memory_order_acquire);
    out_stats->total_notes_triggered =
        atomic_load_explicit(&synth->total_notes_triggered, memory_order_relaxed);
    out_stats->stolen_voices =
        atomic_load_explicit(&synth->stolen_voices, memory_order_relaxed);
    out_stats->stolen_released_voices =
        atomic_load_explicit(&synth->stolen_released_voices, memory_order_relaxed);
    out_stats->stolen_active_voices =
        atomic_load_explicit(&synth->stolen_active_voices, memory_order_relaxed);
    out_stats->dropped_note_events =
        atomic_load_explicit(&synth->dropped_note_events, memory_order_relaxed);
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT uint64_t tunner_sf2_get_stolen_voice_count(
    const TunnerSf2Synth* synth
) {
    if (synth == NULL) {
        return 0u;
    }
    return atomic_load_explicit(&synth->stolen_voices, memory_order_relaxed);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_max_voices(
    const TunnerSf2Synth* synth
) {
    if (synth == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return synth->max_voices;
}

TUNNER_ENGINE_EXPORT void tunner_sf2_reset_voice_pool_stats(
    TunnerSf2Synth* synth
) {
    if (synth == NULL) {
        return;
    }
    atomic_store_explicit(&synth->peak_active_voices, 0, memory_order_release);
    atomic_store_explicit(&synth->total_notes_triggered, 0u, memory_order_relaxed);
    atomic_store_explicit(&synth->stolen_voices, 0u, memory_order_relaxed);
    atomic_store_explicit(&synth->stolen_released_voices, 0u, memory_order_relaxed);
    atomic_store_explicit(&synth->stolen_active_voices, 0u, memory_order_relaxed);
    atomic_store_explicit(&synth->dropped_note_events, 0u, memory_order_relaxed);
}
