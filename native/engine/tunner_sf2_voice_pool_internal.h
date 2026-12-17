#ifndef TUNNER_SF2_VOICE_POOL_INTERNAL_H
#define TUNNER_SF2_VOICE_POOL_INTERNAL_H

#include <math.h>
#include <stdatomic.h>
#include <stddef.h>
#include <string.h>

static float tunner_sf2_voice_effective_amp(const struct tsf_voice* voice) {
    const float env_level = voice->ampenv.level > 0.0f ? voice->ampenv.level : 0.0f;
    const float db = voice->noteGainDB;
    const float gain = db > -100.0f ? powf(10.0f, db * 0.05f) : 0.0f;
    return env_level * gain;
}

static int32_t tunner_sf2_voice_steal_tier(
    const struct tsf_voice* voice,
    int32_t target_preset,
    int32_t target_key
) {
    const unsigned char seg = voice->ampenv.segment;
    if (seg == TSF_SEGMENT_DONE || seg == TSF_SEGMENT_NONE || voice->ampenv.level <= 1e-5f) {
        return 0;
    }
    if (seg == TSF_SEGMENT_RELEASE) {
        return 1;
    }
    if (voice->playingPreset == target_preset &&
        voice->playingKey == target_key &&
        seg != TSF_SEGMENT_ATTACK &&
        seg != TSF_SEGMENT_HOLD) {
        return 2;
    }
    if (seg == TSF_SEGMENT_DECAY || seg == TSF_SEGMENT_SUSTAIN) {
        return 3;
    }
    return 4;
}

static int32_t tunner_sf2_select_victim_voice(
    const tsf* engine,
    int32_t target_preset,
    int32_t target_key
) {
    int32_t best_idx = -1;
    int32_t best_tier = 100;
    float best_amp = 1e30f;
    unsigned int best_play_index = 0u;
    int32_t best_key = 128;

    for (int32_t i = 0; i < engine->voiceNum; i++) {
        const struct tsf_voice* v = &engine->voices[i];
        if (v->playingPreset < 0) {
            continue;
        }
        const int32_t tier = tunner_sf2_voice_steal_tier(v, target_preset, target_key);
        const float amp = tunner_sf2_voice_effective_amp(v);
        const int32_t key = (int32_t)v->playingKey;

        int take = 0;
        if (best_idx < 0 || tier < best_tier) {
            take = 1;
        } else if (tier == best_tier) {
            const float diff = amp - best_amp;
            if (diff < -1e-4f) {
                take = 1;
            } else if (fabsf(diff) <= 1e-4f) {
                const int32_t age_delta = (int32_t)(best_play_index - v->playIndex);
                if (age_delta > 0) {
                    take = 1;
                } else if (age_delta == 0 && key < best_key) {
                    take = 1;
                }
            }
        }

        if (take) {
            best_idx = i;
            best_tier = tier;
            best_amp = amp;
            best_play_index = v->playIndex;
            best_key = key;
        }
    }
    return best_idx;
}

static int32_t tunner_sf2_count_matching_regions(
    const tsf* engine,
    int32_t preset_index,
    int32_t midi_key,
    float velocity
) {
    if (preset_index < 0 || preset_index >= engine->presetNum) {
        return 0;
    }
    const short midi_vel = (short)(velocity * 127.0f);
    const struct tsf_preset* preset = &engine->presets[preset_index];
    int32_t count = 0;
    for (int i = 0; i < preset->regionNum; i++) {
        const struct tsf_region* r = &preset->regions[i];
        if (midi_key >= r->lokey &&
            midi_key <= r->hikey &&
            midi_vel >= r->lovel &&
            midi_vel <= r->hivel) {
            count++;
        }
    }
    return count;
}

static int32_t tunner_sf2_count_free_voices(const tsf* engine) {
    int32_t free_count = 0;
    for (int32_t i = 0; i < engine->voiceNum; i++) {
        if (engine->voices[i].playingPreset < 0) {
            free_count++;
        }
    }
    return free_count;
}

static void tunner_sf2_declick_and_kill_voice(
    TunnerSf2Synth* synth,
    int32_t voice_index
) {
    if (voice_index < 0 || voice_index >= synth->engine->voiceNum) {
        return;
    }
    struct tsf_voice* voice = &synth->engine->voices[voice_index];
    if (voice->playingPreset < 0) {
        return;
    }
    if (voice->ampenv.level > 1e-4f && voice->region != NULL) {
        const uint32_t frames = TUNNER_SF2_DECLICK_FRAMES;
        memset(synth->declick_scratch, 0, sizeof(synth->declick_scratch));
        tsf_voice_render(
            synth->engine,
            voice,
            synth->declick_scratch,
            (int)frames
        );
        for (uint32_t i = 0u; i < frames; i++) {
            const float gain = 1.0f - ((float)(i + 1u) / (float)frames);
            synth->declick_tail[i * 2u] += synth->declick_scratch[i * 2u] * gain;
            synth->declick_tail[i * 2u + 1u] += synth->declick_scratch[i * 2u + 1u] * gain;
        }
        synth->declick_frames_remaining = frames;
    }
    tsf_voice_kill(voice);
}

TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_publish_stats(
    TunnerSf2Synth* synth
) {
    if (synth == NULL || synth->engine == NULL) {
        return;
    }
    int32_t active = 0;
    int32_t releasing = 0;
    const tsf* engine = synth->engine;
    for (int32_t i = 0; i < engine->voiceNum; i++) {
        const struct tsf_voice* v = &engine->voices[i];
        if (v->playingPreset >= 0) {
            active++;
            if (v->ampenv.segment == TSF_SEGMENT_RELEASE) {
                releasing++;
            }
        }
    }
    atomic_store_explicit(&synth->active_voices, active, memory_order_release);
    atomic_store_explicit(&synth->releasing_voices, releasing, memory_order_release);
    int32_t prev_peak =
        atomic_load_explicit(&synth->peak_active_voices, memory_order_relaxed);
    while (active > prev_peak &&
           !atomic_compare_exchange_weak_explicit(
               &synth->peak_active_voices,
               &prev_peak,
               active,
               memory_order_release,
               memory_order_relaxed)) {
    }
}

TUNNER_SF2_ENGINE_INTERNAL int32_t _tunner_sf2_pool_note_on(
    TunnerSf2Synth* synth,
    int32_t preset_index,
    int32_t midi_key,
    float velocity
) {
    if (synth == NULL || synth->engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (velocity <= 0.0f) {
        _tunner_sf2_pool_note_off(synth, preset_index, midi_key);
        return TUNNER_SF2_OK;
    }

    tsf* engine = synth->engine;
    int32_t needed = tunner_sf2_count_matching_regions(
        engine, preset_index, midi_key, velocity
    );
    if (needed <= 0) {
        _tunner_sf2_pool_publish_stats(synth);
        return TUNNER_SF2_OK;
    }
    if (needed > engine->voiceNum) {
        needed = engine->voiceNum;
    }

    int32_t free_count = tunner_sf2_count_free_voices(engine);
    while (free_count < needed) {
        const int32_t victim_idx = tunner_sf2_select_victim_voice(
            engine, preset_index, midi_key
        );
        if (victim_idx < 0) {
            break;
        }
        const int was_released =
            engine->voices[victim_idx].ampenv.segment == TSF_SEGMENT_RELEASE ||
            engine->voices[victim_idx].ampenv.segment == TSF_SEGMENT_DONE;

        tunner_sf2_declick_and_kill_voice(synth, victim_idx);

        atomic_fetch_add_explicit(&synth->stolen_voices, 1u, memory_order_relaxed);
        if (was_released) {
            atomic_fetch_add_explicit(
                &synth->stolen_released_voices, 1u, memory_order_relaxed
            );
        } else {
            atomic_fetch_add_explicit(
                &synth->stolen_active_voices, 1u, memory_order_relaxed
            );
        }
        free_count++;
    }

    const int ok = tsf_note_on(engine, (int)preset_index, (int)midi_key, velocity);
    if (ok != 0) {
        atomic_fetch_add_explicit(
            &synth->total_notes_triggered, 1u, memory_order_relaxed
        );
    }
    _tunner_sf2_pool_publish_stats(synth);
    return ok != 0 ? TUNNER_SF2_OK : TUNNER_SF2_ERR_VOICE_ALLOC;
}

TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_note_off(
    TunnerSf2Synth* synth,
    int32_t preset_index,
    int32_t midi_key
) {
    if (synth == NULL || synth->engine == NULL) {
        return;
    }
    tsf_note_off(synth->engine, (int)preset_index, (int)midi_key);
    _tunner_sf2_pool_publish_stats(synth);
}

TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_note_off_all(
    TunnerSf2Synth* synth
) {
    if (synth == NULL || synth->engine == NULL) {
        return;
    }
    tsf_note_off_all(synth->engine);
    _tunner_sf2_pool_publish_stats(synth);
}

TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_reset(
    TunnerSf2Synth* synth
) {
    if (synth == NULL || synth->engine == NULL) {
        return;
    }
    tsf_reset(synth->engine);
    memset(synth->declick_tail, 0, sizeof(synth->declick_tail));
    synth->declick_frames_remaining = 0u;
    _tunner_sf2_pool_publish_stats(synth);
}

#endif /* TUNNER_SF2_VOICE_POOL_INTERNAL_H */
