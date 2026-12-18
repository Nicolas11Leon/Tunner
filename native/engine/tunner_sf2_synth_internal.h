#ifndef TUNNER_SF2_SYNTH_INTERNAL_H
#define TUNNER_SF2_SYNTH_INTERNAL_H

#include "tunner_sf2_synth.h"

#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>

#define TUNNER_SF2_NOTE_QUEUE_MASK (TUNNER_SF2_NOTE_QUEUE_CAPACITY - 1u)

#if defined(__GNUC__) || defined(__clang__)
    #define TUNNER_SF2_ENGINE_INTERNAL __attribute__((visibility("hidden")))
#else
    #define TUNNER_SF2_ENGINE_INTERNAL
#endif

typedef void (*TunnerTrackPullDetachCallback)(void* user_data);

extern TUNNER_SF2_ENGINE_INTERNAL int32_t _tunner_engine_set_track_pull_callback_ex(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback callback,
    void* user_data,
    TunnerTrackPullDetachCallback on_detach
);

extern TUNNER_SF2_ENGINE_INTERNAL int32_t _tunner_engine_detach_track_pull_callback_if_match(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback expected_callback,
    void* expected_user_data
);

typedef enum TunnerSf2CommandType {
    TUNNER_SF2_CMD_NOTE_OFF = 0,
    TUNNER_SF2_CMD_NOTE_ON = 1,
    TUNNER_SF2_CMD_NOTE_OFF_ALL = 2,
    TUNNER_SF2_CMD_RESET = 3,
    TUNNER_SF2_CMD_SET_SAMPLE_RATE = 4,
    TUNNER_SF2_CMD_SET_GLOBAL_GAIN_DB = 5
} TunnerSf2CommandType;

typedef struct TunnerSf2Command {
    uint32_t type;
    int32_t preset_index;
    int32_t midi_key;
    uint32_t value_u32;
    float value_f32;
} TunnerSf2Command;

typedef struct TunnerSf2CommandQueue {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    TunnerSf2Command slots[TUNNER_SF2_NOTE_QUEUE_CAPACITY];
} TunnerSf2CommandQueue;

struct TunnerSf2Synth {
    tsf* engine;
    atomic_uint_least32_t sample_rate;
    uint32_t rt_sample_rate;
    int32_t max_voices;
    float rt_global_gain_db;
    atomic_int_least32_t active_voices;
    atomic_int_least32_t releasing_voices;
    atomic_int_least32_t peak_active_voices;
    atomic_uint_least64_t total_notes_triggered;
    atomic_uint_least64_t stolen_voices;
    atomic_uint_least64_t stolen_released_voices;
    atomic_uint_least64_t stolen_active_voices;
    atomic_uint_least64_t dropped_note_events;
    TunnerAudioEngine* attached_engine;
    uint32_t attached_track_index;
    atomic_int is_attached;
    TunnerSf2CommandQueue cmd_queue;
    float scratch_interleaved[TUNNER_SF2_SCRATCH_FRAMES * 2u];
    float declick_tail[TUNNER_SF2_DECLICK_FRAMES * 2u];
    float declick_scratch[TUNNER_SF2_DECLICK_FRAMES * 2u];
    uint32_t declick_frames_remaining;
};

extern TUNNER_SF2_ENGINE_INTERNAL int32_t _tunner_sf2_pool_note_on(
    TunnerSf2Synth* synth,
    int32_t preset_index,
    int32_t midi_key,
    float velocity
);

extern TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_note_off(
    TunnerSf2Synth* synth,
    int32_t preset_index,
    int32_t midi_key
);

extern TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_note_off_all(
    TunnerSf2Synth* synth
);

extern TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_reset(
    TunnerSf2Synth* synth
);

extern TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_pool_publish_stats(
    TunnerSf2Synth* synth
);

extern TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_mix_declick_interleaved(
    TunnerSf2Synth* synth,
    float* stereo_out,
    uint32_t frame_count
);

extern TUNNER_SF2_ENGINE_INTERNAL void _tunner_sf2_mix_declick_planar(
    TunnerSf2Synth* synth,
    float* out_left,
    float* out_right,
    uint32_t frame_count
);

static inline int tunner_sf2_is_attached(const TunnerSf2Synth* synth) {
    return atomic_load_explicit(&synth->is_attached, memory_order_acquire) != 0;
}

static inline void tunner_sf2_publish_active_voices(TunnerSf2Synth* synth) {
    _tunner_sf2_pool_publish_stats(synth);
}

static inline void tunner_sf2_on_engine_detach(void* user_data) {
    TunnerSf2Synth* synth = (TunnerSf2Synth*)user_data;
    if (synth == NULL) {
        return;
    }
    synth->attached_engine = NULL;
    synth->attached_track_index = 0u;
    atomic_store_explicit(&synth->is_attached, 0, memory_order_release);
}

static inline int32_t tunner_sf2_enqueue_command(
    TunnerSf2Synth* synth,
    uint32_t type,
    int32_t preset_index,
    int32_t midi_key,
    uint32_t value_u32,
    float value_f32
) {
    if (synth == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }

    const uint32_t write_idx =
        atomic_load_explicit(&synth->cmd_queue.write_idx, memory_order_relaxed);
    const uint32_t read_idx =
        atomic_load_explicit(&synth->cmd_queue.read_idx, memory_order_acquire);

    if ((write_idx - read_idx) >= TUNNER_SF2_NOTE_QUEUE_CAPACITY) {
        atomic_fetch_add_explicit(
            &synth->dropped_note_events,
            1u,
            memory_order_relaxed
        );
        return TUNNER_SF2_ERR_QUEUE_FULL;
    }

    TunnerSf2Command* slot =
        &synth->cmd_queue.slots[write_idx & TUNNER_SF2_NOTE_QUEUE_MASK];
    slot->type = type;
    slot->preset_index = preset_index;
    slot->midi_key = midi_key;
    slot->value_u32 = value_u32;
    slot->value_f32 = value_f32;

    atomic_store_explicit(
        &synth->cmd_queue.write_idx,
        write_idx + 1u,
        memory_order_release
    );
    return TUNNER_SF2_OK;
}

static inline void tunner_sf2_apply_command(
    TunnerSf2Synth* synth,
    const TunnerSf2Command* cmd
) {
    switch (cmd->type) {
        case TUNNER_SF2_CMD_NOTE_ON:
            if (cmd->value_f32 > 0.0f) {
                (void)_tunner_sf2_pool_note_on(
                    synth,
                    cmd->preset_index,
                    cmd->midi_key,
                    cmd->value_f32
                );
            } else {
                _tunner_sf2_pool_note_off(synth, cmd->preset_index, cmd->midi_key);
            }
            break;
        case TUNNER_SF2_CMD_NOTE_OFF:
            _tunner_sf2_pool_note_off(synth, cmd->preset_index, cmd->midi_key);
            break;
        case TUNNER_SF2_CMD_NOTE_OFF_ALL:
            _tunner_sf2_pool_note_off_all(synth);
            break;
        case TUNNER_SF2_CMD_RESET:
            _tunner_sf2_pool_reset(synth);
            break;
        case TUNNER_SF2_CMD_SET_SAMPLE_RATE:
            if (cmd->value_u32 > 0u) {
                synth->rt_sample_rate = cmd->value_u32;
                atomic_store_explicit(
                    &synth->sample_rate, cmd->value_u32, memory_order_release
                );
                tsf_set_output(
                    synth->engine,
                    TSF_STEREO_INTERLEAVED,
                    (int)synth->rt_sample_rate,
                    synth->rt_global_gain_db
                );
            }
            break;
        case TUNNER_SF2_CMD_SET_GLOBAL_GAIN_DB:
            synth->rt_global_gain_db = cmd->value_f32;
            tsf_set_output(
                synth->engine,
                TSF_STEREO_INTERLEAVED,
                (int)synth->rt_sample_rate,
                synth->rt_global_gain_db
            );
            break;
        default:
            break;
    }
}

static inline void tunner_sf2_drain_command_queue(TunnerSf2Synth* synth) {
    if (synth == NULL || synth->engine == NULL) {
        return;
    }

    uint32_t read_idx =
        atomic_load_explicit(&synth->cmd_queue.read_idx, memory_order_relaxed);
    const uint32_t write_idx =
        atomic_load_explicit(&synth->cmd_queue.write_idx, memory_order_acquire);

    while (read_idx != write_idx) {
        const TunnerSf2Command cmd =
            synth->cmd_queue.slots[read_idx & TUNNER_SF2_NOTE_QUEUE_MASK];
        tunner_sf2_apply_command(synth, &cmd);
        read_idx++;
    }

    atomic_store_explicit(
        &synth->cmd_queue.read_idx,
        read_idx,
        memory_order_release
    );
    tunner_sf2_publish_active_voices(synth);
}

#endif /* TUNNER_SF2_SYNTH_INTERNAL_H */
