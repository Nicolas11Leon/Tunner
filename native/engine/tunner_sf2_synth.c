#include "tunner_sf2_synth.h"

#include <math.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#define TSF_IMPLEMENTATION
#if defined(__clang__)
    #pragma clang diagnostic push
    #pragma clang diagnostic ignored "-Wnull-pointer-subtraction"
#endif
#include "third_party/tsf.h"
#if defined(__clang__)
    #pragma clang diagnostic pop
#endif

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
    atomic_uint_least64_t dropped_note_events;
    TunnerAudioEngine* attached_engine;
    uint32_t attached_track_index;
    atomic_int is_attached;
    TunnerSf2CommandQueue cmd_queue;
    float scratch_interleaved[TUNNER_SF2_SCRATCH_FRAMES * 2u];
};

static inline int tunner_sf2_is_attached(const TunnerSf2Synth* synth) {
    return atomic_load_explicit(&synth->is_attached, memory_order_acquire) != 0;
}

static inline void tunner_sf2_publish_active_voices(TunnerSf2Synth* synth) {
    atomic_store_explicit(
        &synth->active_voices,
        (int32_t)tsf_active_voice_count(synth->engine),
        memory_order_release
    );
}

static void tunner_sf2_on_engine_detach(void* user_data) {
    TunnerSf2Synth* synth = (TunnerSf2Synth*)user_data;
    if (synth == NULL) {
        return;
    }
    synth->attached_engine = NULL;
    synth->attached_track_index = 0u;
    atomic_store_explicit(&synth->is_attached, 0, memory_order_release);
}

static void tunner_sf2_copy_cstr(
    const char* src,
    char* dst,
    uint32_t dst_capacity,
    size_t max_src_len
) {
    if (dst == NULL || dst_capacity == 0u) {
        return;
    }
    if (src == NULL) {
        dst[0] = '\0';
        return;
    }
    size_t len = 0u;
    while (len < max_src_len && len + 1u < (size_t)dst_capacity && src[len] != '\0') {
        dst[len] = src[len];
        len++;
    }
    dst[len] = '\0';
}

static TunnerSf2Synth* tunner_sf2_init_instance(
    tsf* raw_tsf,
    uint32_t sample_rate,
    int32_t max_voices
) {
    if (raw_tsf == NULL) {
        return NULL;
    }

    const uint32_t resolved_sr = sample_rate > 0u ? sample_rate : 44100u;
    const int32_t resolved_voices =
        max_voices > 0 ? max_voices : TUNNER_SF2_DEFAULT_MAX_VOICES;

    if (tsf_set_max_voices(raw_tsf, (int)resolved_voices) == 0) {
        tsf_close(raw_tsf);
        return NULL;
    }

    TunnerSf2Synth* synth = (TunnerSf2Synth*)calloc(1u, sizeof(TunnerSf2Synth));
    if (synth == NULL) {
        tsf_close(raw_tsf);
        return NULL;
    }

    synth->engine = raw_tsf;
    atomic_init(&synth->sample_rate, resolved_sr);
    synth->rt_sample_rate = resolved_sr;
    synth->max_voices = resolved_voices;
    synth->rt_global_gain_db = 0.0f;
    atomic_init(&synth->active_voices, 0);
    atomic_init(&synth->dropped_note_events, 0u);
    synth->attached_engine = NULL;
    synth->attached_track_index = 0u;
    atomic_init(&synth->is_attached, 0);
    atomic_init(&synth->cmd_queue.write_idx, 0u);
    atomic_init(&synth->cmd_queue.read_idx, 0u);

    tsf_set_output(
        synth->engine,
        TSF_STEREO_INTERLEAVED,
        (int)resolved_sr,
        0.0f
    );
    return synth;
}

static int32_t tunner_sf2_enqueue_command(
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

static void tunner_sf2_apply_command(TunnerSf2Synth* synth, const TunnerSf2Command* cmd) {
    switch (cmd->type) {
        case TUNNER_SF2_CMD_NOTE_ON:
            if (cmd->value_f32 > 0.0f) {
                (void)tsf_note_on(
                    synth->engine,
                    (int)cmd->preset_index,
                    (int)cmd->midi_key,
                    cmd->value_f32
                );
            } else {
                tsf_note_off(synth->engine, (int)cmd->preset_index, (int)cmd->midi_key);
            }
            break;
        case TUNNER_SF2_CMD_NOTE_OFF:
            tsf_note_off(synth->engine, (int)cmd->preset_index, (int)cmd->midi_key);
            break;
        case TUNNER_SF2_CMD_NOTE_OFF_ALL:
            tsf_note_off_all(synth->engine);
            break;
        case TUNNER_SF2_CMD_RESET:
            tsf_reset(synth->engine);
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

static void tunner_sf2_drain_command_queue(TunnerSf2Synth* synth) {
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

static void tunner_sf2_pull_callback(
    void* user_data,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    uint32_t sample_rate
) {
    if (out_left == NULL || out_right == NULL || frame_count == 0u) {
        return;
    }
    TunnerSf2Synth* synth = (TunnerSf2Synth*)user_data;
    if (synth == NULL || synth->engine == NULL) {
        memset(out_left, 0, frame_count * sizeof(float));
        memset(out_right, 0, frame_count * sizeof(float));
        return;
    }
    if (sample_rate > 0u && sample_rate != synth->rt_sample_rate) {
        synth->rt_sample_rate = sample_rate;
        atomic_store_explicit(&synth->sample_rate, sample_rate, memory_order_release);
        tsf_set_output(
            synth->engine,
            TSF_STEREO_INTERLEAVED,
            (int)sample_rate,
            synth->rt_global_gain_db
        );
    }
    (void)tunner_sf2_render_planar(synth, out_left, out_right, frame_count, 0);
}

TUNNER_ENGINE_EXPORT TunnerSf2Synth* tunner_sf2_create_from_file(
    const char* sf2_path,
    uint32_t sample_rate,
    int32_t max_voices
) {
    if (sf2_path == NULL || sf2_path[0] == '\0') {
        return NULL;
    }
    tsf* raw = tsf_load_filename(sf2_path);
    return tunner_sf2_init_instance(raw, sample_rate, max_voices);
}

TUNNER_ENGINE_EXPORT TunnerSf2Synth* tunner_sf2_create_from_memory(
    const uint8_t* data,
    uint32_t size_bytes,
    uint32_t sample_rate,
    int32_t max_voices
) {
    if (data == NULL || size_bytes == 0u || size_bytes > (uint32_t)INT32_MAX) {
        return NULL;
    }
    tsf* raw = tsf_load_memory(data, (int)size_bytes);
    return tunner_sf2_init_instance(raw, sample_rate, max_voices);
}

TUNNER_ENGINE_EXPORT void tunner_sf2_destroy(TunnerSf2Synth* synth) {
    if (synth == NULL) {
        return;
    }
    if (tunner_sf2_is_attached(synth) && synth->attached_engine != NULL) {
        (void)_tunner_engine_detach_track_pull_callback_if_match(
            synth->attached_engine,
            synth->attached_track_index,
            tunner_sf2_pull_callback,
            synth
        );
        tunner_sf2_on_engine_detach(synth);
    }
    if (synth->engine != NULL) {
        tsf_close(synth->engine);
        synth->engine = NULL;
    }
    free(synth);
}

TUNNER_ENGINE_EXPORT uint32_t tunner_sf2_get_sample_rate(const TunnerSf2Synth* synth) {
    if (synth == NULL) {
        return 0u;
    }
    return atomic_load_explicit(&synth->sample_rate, memory_order_acquire);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_set_sample_rate(
    TunnerSf2Synth* synth,
    uint32_t sample_rate
) {
    if (synth == NULL || synth->engine == NULL || sample_rate == 0u) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    atomic_store_explicit(&synth->sample_rate, sample_rate, memory_order_release);
    if (tunner_sf2_is_attached(synth)) {
        return tunner_sf2_enqueue_command(
            synth,
            TUNNER_SF2_CMD_SET_SAMPLE_RATE,
            0,
            0,
            sample_rate,
            0.0f
        );
    }
    synth->rt_sample_rate = sample_rate;
    tsf_set_output(
        synth->engine,
        TSF_STEREO_INTERLEAVED,
        (int)sample_rate,
        synth->rt_global_gain_db
    );
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_count(const TunnerSf2Synth* synth) {
    if (synth == NULL || synth->engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return (int32_t)tsf_get_presetcount(synth->engine);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_index(
    const TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number
) {
    if (synth == NULL || synth->engine == NULL || bank < 0 || preset_number < 0) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const int idx = tsf_get_presetindex(synth->engine, (int)bank, (int)preset_number);
    if (idx < 0) {
        return TUNNER_SF2_ERR_PRESET_NOT_FOUND;
    }
    return (int32_t)idx;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_info(
    const TunnerSf2Synth* synth,
    int32_t preset_index,
    int32_t* out_bank,
    int32_t* out_preset_number,
    char* out_name,
    uint32_t out_name_capacity
) {
    if (synth == NULL || synth->engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const int count = tsf_get_presetcount(synth->engine);
    if (preset_index < 0 || preset_index >= count) {
        return TUNNER_SF2_ERR_PRESET_NOT_FOUND;
    }
    const struct tsf_preset* p = &synth->engine->presets[preset_index];
    if (out_bank != NULL) {
        *out_bank = (int32_t)p->bank;
    }
    if (out_preset_number != NULL) {
        *out_preset_number = (int32_t)p->preset;
    }
    if (out_name != NULL && out_name_capacity > 0u) {
        tunner_sf2_copy_cstr(
            p->presetName,
            out_name,
            out_name_capacity,
            sizeof(p->presetName)
        );
    }
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_name(
    const TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    char* out_name,
    uint32_t out_name_capacity
) {
    if (synth == NULL || synth->engine == NULL || out_name == NULL || out_name_capacity == 0u) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const int32_t idx = tunner_sf2_get_preset_index(synth, bank, preset_number);
    if (idx < 0) {
        out_name[0] = '\0';
        return idx;
    }
    return tunner_sf2_get_preset_info(
        synth,
        idx,
        NULL,
        NULL,
        out_name,
        out_name_capacity
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_note_on(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key,
    float velocity
) {
    if (synth == NULL ||
        synth->engine == NULL ||
        midi_key < 0 ||
        midi_key > 127 ||
        !isfinite(velocity) ||
        velocity < 0.0f ||
        velocity > 1.0f) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }

    const int32_t preset_index = tunner_sf2_get_preset_index(synth, bank, preset_number);
    if (preset_index < 0) {
        return preset_index;
    }

    if (tunner_sf2_is_attached(synth)) {
        return tunner_sf2_enqueue_command(
            synth,
            velocity > 0.0f ? TUNNER_SF2_CMD_NOTE_ON : TUNNER_SF2_CMD_NOTE_OFF,
            preset_index,
            midi_key,
            0u,
            velocity
        );
    }

    if (velocity == 0.0f) {
        tsf_note_off(synth->engine, (int)preset_index, (int)midi_key);
        tunner_sf2_publish_active_voices(synth);
        return TUNNER_SF2_OK;
    }

    const int ok = tsf_note_on(
        synth->engine,
        (int)preset_index,
        (int)midi_key,
        velocity
    );
    tunner_sf2_publish_active_voices(synth);
    return ok != 0 ? TUNNER_SF2_OK : TUNNER_SF2_ERR_VOICE_ALLOC;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_note_off(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key
) {
    if (synth == NULL ||
        synth->engine == NULL ||
        midi_key < 0 ||
        midi_key > 127) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const int32_t preset_index = tunner_sf2_get_preset_index(synth, bank, preset_number);
    if (preset_index < 0) {
        return preset_index;
    }
    if (tunner_sf2_is_attached(synth)) {
        return tunner_sf2_enqueue_command(
            synth,
            TUNNER_SF2_CMD_NOTE_OFF,
            preset_index,
            midi_key,
            0u,
            0.0f
        );
    }
    tsf_note_off(synth->engine, (int)preset_index, (int)midi_key);
    tunner_sf2_publish_active_voices(synth);
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT void tunner_sf2_note_off_all(TunnerSf2Synth* synth) {
    if (synth == NULL || synth->engine == NULL) {
        return;
    }
    if (tunner_sf2_is_attached(synth)) {
        (void)tunner_sf2_enqueue_command(
            synth,
            TUNNER_SF2_CMD_NOTE_OFF_ALL,
            0,
            0,
            0u,
            0.0f
        );
        return;
    }
    tsf_note_off_all(synth->engine);
    tunner_sf2_publish_active_voices(synth);
}

TUNNER_ENGINE_EXPORT void tunner_sf2_reset(TunnerSf2Synth* synth) {
    if (synth == NULL || synth->engine == NULL) {
        return;
    }
    if (tunner_sf2_is_attached(synth)) {
        (void)tunner_sf2_enqueue_command(
            synth,
            TUNNER_SF2_CMD_RESET,
            0,
            0,
            0u,
            0.0f
        );
        return;
    }
    tsf_reset(synth->engine);
    tunner_sf2_publish_active_voices(synth);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_active_voice_count(const TunnerSf2Synth* synth) {
    if (synth == NULL || synth->engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (tunner_sf2_is_attached(synth)) {
        return atomic_load_explicit(&synth->active_voices, memory_order_acquire);
    }
    return (int32_t)tsf_active_voice_count(synth->engine);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_set_global_gain_db(
    TunnerSf2Synth* synth,
    float global_gain_db
) {
    if (synth == NULL || synth->engine == NULL || !isfinite(global_gain_db)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (tunner_sf2_is_attached(synth)) {
        return tunner_sf2_enqueue_command(
            synth,
            TUNNER_SF2_CMD_SET_GLOBAL_GAIN_DB,
            0,
            0,
            0u,
            global_gain_db
        );
    }
    synth->rt_global_gain_db = global_gain_db;
    tsf_set_output(
        synth->engine,
        TSF_STEREO_INTERLEAVED,
        (int)synth->rt_sample_rate,
        global_gain_db
    );
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_render_interleaved(
    TunnerSf2Synth* synth,
    float* stereo_out,
    uint32_t frame_count,
    int32_t mix_into_existing
) {
    if (synth == NULL || synth->engine == NULL || stereo_out == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (frame_count == 0u) {
        return TUNNER_SF2_OK;
    }

    tunner_sf2_drain_command_queue(synth);
    tsf_render_float(
        synth->engine,
        stereo_out,
        (int)frame_count,
        mix_into_existing != 0 ? 1 : 0
    );
    tunner_sf2_publish_active_voices(synth);
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_render_planar(
    TunnerSf2Synth* synth,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    int32_t mix_into_existing
) {
    if (synth == NULL ||
        synth->engine == NULL ||
        out_left == NULL ||
        out_right == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (frame_count == 0u) {
        return TUNNER_SF2_OK;
    }

    tunner_sf2_drain_command_queue(synth);

    uint32_t offset = 0u;
    while (offset < frame_count) {
        const uint32_t remaining = frame_count - offset;
        const uint32_t chunk = remaining > TUNNER_SF2_SCRATCH_FRAMES
            ? TUNNER_SF2_SCRATCH_FRAMES
            : remaining;

        tsf_render_float(
            synth->engine,
            synth->scratch_interleaved,
            (int)chunk,
            0
        );

        if (mix_into_existing != 0) {
            for (uint32_t i = 0u; i < chunk; i++) {
                out_left[offset + i] += synth->scratch_interleaved[i * 2u];
                out_right[offset + i] += synth->scratch_interleaved[i * 2u + 1u];
            }
        } else {
            for (uint32_t i = 0u; i < chunk; i++) {
                out_left[offset + i] = synth->scratch_interleaved[i * 2u];
                out_right[offset + i] = synth->scratch_interleaved[i * 2u + 1u];
            }
        }

        offset += chunk;
    }

    tunner_sf2_publish_active_voices(synth);
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_enqueue_note_on(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key,
    float velocity
) {
    if (synth == NULL ||
        synth->engine == NULL ||
        midi_key < 0 ||
        midi_key > 127 ||
        !isfinite(velocity) ||
        velocity < 0.0f ||
        velocity > 1.0f) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }

    const int32_t preset_index = tunner_sf2_get_preset_index(synth, bank, preset_number);
    if (preset_index < 0) {
        return preset_index;
    }

    return tunner_sf2_enqueue_command(
        synth,
        velocity > 0.0f ? TUNNER_SF2_CMD_NOTE_ON : TUNNER_SF2_CMD_NOTE_OFF,
        preset_index,
        midi_key,
        0u,
        velocity
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_enqueue_note_off(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key
) {
    if (synth == NULL ||
        synth->engine == NULL ||
        midi_key < 0 ||
        midi_key > 127) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }

    const int32_t preset_index = tunner_sf2_get_preset_index(synth, bank, preset_number);
    if (preset_index < 0) {
        return preset_index;
    }

    return tunner_sf2_enqueue_command(
        synth,
        TUNNER_SF2_CMD_NOTE_OFF,
        preset_index,
        midi_key,
        0u,
        0.0f
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_attach_to_engine_track(
    TunnerSf2Synth* synth,
    TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (synth == NULL || engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (tunner_sf2_is_attached(synth) && synth->attached_engine != NULL) {
        (void)_tunner_engine_detach_track_pull_callback_if_match(
            synth->attached_engine,
            synth->attached_track_index,
            tunner_sf2_pull_callback,
            synth
        );
        tunner_sf2_on_engine_detach(synth);
    }
    synth->attached_engine = engine;
    synth->attached_track_index = track_index;
    atomic_store_explicit(&synth->is_attached, 1, memory_order_release);
    const int32_t rc = _tunner_engine_set_track_pull_callback_ex(
        engine,
        track_index,
        tunner_sf2_pull_callback,
        synth,
        tunner_sf2_on_engine_detach
    );
    if (rc != 0) {
        tunner_sf2_on_engine_detach(synth);
    }
    return rc;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_detach_from_engine_track(
    TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return tunner_engine_set_track_pull_callback(
        engine,
        track_index,
        NULL,
        NULL
    );
}

TUNNER_ENGINE_EXPORT uint64_t tunner_sf2_get_dropped_note_events(
    const TunnerSf2Synth* synth
) {
    if (synth == NULL) {
        return 0u;
    }
    return atomic_load_explicit(&synth->dropped_note_events, memory_order_relaxed);
}
