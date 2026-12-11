#include "tunner_audio_engine_internal.h"
#include <stdio.h>

TUNNER_ENGINE_EXPORT const TunnerEngineMeters* tunner_engine_get_meters_ptr(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return NULL;
    }
    return &engine->meters;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_meters(
    const TunnerAudioEngine* engine,
    TunnerEngineMeters* out_meters
) {
    if (engine == NULL || out_meters == NULL) {
        return -1;
    }
    uint64_t s1 = 0u;
    uint64_t s2 = 0u;
    int retries = 0;
    do {
        s1 = atomic_load_explicit(&engine->meters_seq, memory_order_acquire);
        if ((s1 & 1u) != 0u) {
            retries++;
            continue;
        }
        memcpy(out_meters, &engine->meters, sizeof(TunnerEngineMeters));
        s2 = atomic_load_explicit(&engine->meters_seq, memory_order_acquire);
        retries++;
    } while ((s1 != s2 || (s1 & 1u) != 0u) && retries < 8);

    out_meters->command_queue_dropped =
        atomic_load_explicit(&engine->dropped_commands, memory_order_relaxed);
    out_meters->capture_overruns =
        atomic_load_explicit(&engine->capture_overruns, memory_order_relaxed);
    return 0;
}

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_command_queue_capacity(void) {
    return TUNNER_ENGINE_CMD_QUEUE_CAPACITY;
}

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_lookahead_samples(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return 0u;
    }
    return engine->limiter.lookahead_samples;
}

TUNNER_ENGINE_EXPORT TunnerSequencer* tunner_engine_get_sequencer(
    TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return NULL;
    }
    return &engine->sequencer;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_source_type(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t source_type
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS ||
        source_type > TUNNER_SOURCE_TIMELINE_CLIP) {
        return -1;
    }
    TunnerTrack* track = &engine->tracks[track_index];
    track->source_type = source_type;
    track->active = (source_type != TUNNER_SOURCE_NONE) ? 1u : 0u;
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_paused(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t paused
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) {
        return -1;
    }
    return tunner_engine_enqueue_scalar(
        engine,
        TUNNER_CMD_SET_TRACK_PAUSED,
        track_index,
        0,
        paused ? 1u : 0u,
        0.0f,
        0.0f
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_decode_memory(
    const void* data,
    size_t data_size,
    float** out_left,
    float** out_right,
    uint32_t* out_frame_count,
    uint32_t* out_sample_rate
) {
    if (!TUNNER_HAS_MINIAUDIO || data == NULL || data_size == 0 || out_left == NULL || out_right == NULL || out_frame_count == NULL || out_sample_rate == NULL) {
        return -1;
    }

    ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 2, 48000);
    ma_decoder decoder;
    ma_result result = ma_decoder_init_memory(data, data_size, &config, &decoder);
    if (result != MA_SUCCESS) {
        return (int32_t)result;
    }

    ma_uint64 total_frames = 0;
    ma_decoder_get_length_in_pcm_frames(&decoder, &total_frames);
    if (total_frames == 0 || total_frames > 100000000) {
        total_frames = 48000 * 60;
    }

    uint32_t capacity = (uint32_t)total_frames;
    float* left = (float*)malloc(capacity * sizeof(float));
    float* right = (float*)malloc(capacity * sizeof(float));
    if (!left || !right) {
        if (left) free(left);
        if (right) free(right);
        ma_decoder_uninit(&decoder);
        return -2;
    }

    uint32_t frames_read_total = 0;
    const uint32_t chunk_size = 4096;
    float* chunk_interleaved = (float*)malloc(chunk_size * 2 * sizeof(float));
    if (!chunk_interleaved) {
        free(left);
        free(right);
        ma_decoder_uninit(&decoder);
        return -2;
    }

    while (1) {
        ma_uint64 frames_read = 0;
        ma_result r = ma_decoder_read_pcm_frames(&decoder, chunk_interleaved, chunk_size, &frames_read);
        if (frames_read == 0 || r != MA_SUCCESS) {
            break;
        }

        if (frames_read_total + frames_read > capacity) {
            uint32_t new_cap = capacity * 2;
            float* new_left = (float*)realloc(left, new_cap * sizeof(float));
            float* new_right = (float*)realloc(right, new_cap * sizeof(float));
            if (!new_left || !new_right) {
                break;
            }
            left = new_left;
            right = new_right;
            capacity = new_cap;
        }

        for (uint32_t i = 0; i < (uint32_t)frames_read; i++) {
            left[frames_read_total + i] = chunk_interleaved[i * 2];
            right[frames_read_total + i] = chunk_interleaved[i * 2 + 1];
        }
        frames_read_total += (uint32_t)frames_read;

        if (r != MA_SUCCESS) {
            break;
        }
    }

    free(chunk_interleaved);
    ma_decoder_uninit(&decoder);

    *out_left = left;
    *out_right = right;
    *out_frame_count = frames_read_total;
    *out_sample_rate = 48000;

    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_decode_file(
    const char* file_path,
    float** out_left,
    float** out_right,
    uint32_t* out_frame_count,
    uint32_t* out_sample_rate
) {
    if (!TUNNER_HAS_MINIAUDIO || file_path == NULL || out_left == NULL || out_right == NULL || out_frame_count == NULL || out_sample_rate == NULL) {
        return -1;
    }

    ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 2, 48000);
    ma_decoder decoder;
    ma_result result = ma_decoder_init_file(file_path, &config, &decoder);
    if (result != MA_SUCCESS) {
        return (int32_t)result;
    }

    ma_uint64 total_frames = 0;
    ma_decoder_get_length_in_pcm_frames(&decoder, &total_frames);
    if (total_frames == 0 || total_frames > 100000000) {
        total_frames = 48000 * 60;
    }

    uint32_t capacity = (uint32_t)total_frames;
    float* left = (float*)malloc(capacity * sizeof(float));
    float* right = (float*)malloc(capacity * sizeof(float));
    if (!left || !right) {
        if (left) free(left);
        if (right) free(right);
        ma_decoder_uninit(&decoder);
        return -2;
    }

    uint32_t frames_read_total = 0;
    const uint32_t chunk_size = 4096;
    float* chunk_interleaved = (float*)malloc(chunk_size * 2 * sizeof(float));
    if (!chunk_interleaved) {
        free(left);
        free(right);
        ma_decoder_uninit(&decoder);
        return -2;
    }

    while (1) {
        ma_uint64 frames_read = 0;
        ma_result r = ma_decoder_read_pcm_frames(&decoder, chunk_interleaved, chunk_size, &frames_read);
        if (frames_read == 0 || r != MA_SUCCESS) {
            break;
        }

        if (frames_read_total + frames_read > capacity) {
            uint32_t new_cap = capacity * 2;
            float* new_left = (float*)realloc(left, new_cap * sizeof(float));
            float* new_right = (float*)realloc(right, new_cap * sizeof(float));
            if (!new_left || !new_right) {
                break;
            }
            left = new_left;
            right = new_right;
            capacity = new_cap;
        }

        for (uint32_t i = 0; i < (uint32_t)frames_read; i++) {
            left[frames_read_total + i] = chunk_interleaved[i * 2];
            right[frames_read_total + i] = chunk_interleaved[i * 2 + 1];
        }
        frames_read_total += (uint32_t)frames_read;

        if (r != MA_SUCCESS) {
            break;
        }
    }

    free(chunk_interleaved);
    ma_decoder_uninit(&decoder);

    *out_left = left;
    *out_right = right;
    *out_frame_count = frames_read_total;
    *out_sample_rate = 48000;

    return 0;
}

TUNNER_ENGINE_EXPORT void tunner_engine_free_buffer(float* ptr) {
    if (ptr != NULL) {
        free(ptr);
    }
}

TUNNER_ENGINE_EXPORT double tunner_engine_get_clip_playhead(
    const TunnerAudioEngine* engine,
    uint32_t slot_id
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return 0.0;
    }
    return engine->clip_slots[slot_id].playhead_pos;
}

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_clip_state(
    const TunnerAudioEngine* engine,
    uint32_t slot_id
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return 0;
    }
    return atomic_load_explicit(&engine->clip_slots[slot_id].state, memory_order_acquire);
}


TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_playback_device_count(void) {
#if TUNNER_HAS_MINIAUDIO
    _tunner_ensure_context();
    if (!g_tunner_ma_context_initialized) return 0;
    ma_device_info* pPlaybackDeviceInfos;
    ma_uint32 playbackDeviceCount;
    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    if (ma_context_get_devices(&g_tunner_ma_context, &pPlaybackDeviceInfos, &playbackDeviceCount, &pCaptureDeviceInfos, &captureDeviceCount) == MA_SUCCESS) {
        return (int32_t)playbackDeviceCount;
    }
#endif
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_playback_device_info(uint32_t index, char* out_name, uint32_t max_name_len, char* out_id, uint32_t max_id_len) {
#if TUNNER_HAS_MINIAUDIO
    _tunner_ensure_context();
    if (!g_tunner_ma_context_initialized) return -1;
    ma_device_info* pPlaybackDeviceInfos;
    ma_uint32 playbackDeviceCount;
    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    if (ma_context_get_devices(&g_tunner_ma_context, &pPlaybackDeviceInfos, &playbackDeviceCount, &pCaptureDeviceInfos, &captureDeviceCount) == MA_SUCCESS) {
        if (index < playbackDeviceCount) {
            ma_device_info* info = &pPlaybackDeviceInfos[index];
            if (out_name && max_name_len > 0) {
                snprintf(out_name, max_name_len, "%s", info->name);
            }
            if (out_id && max_id_len > 0) {
                snprintf(out_id, max_id_len, "%s", info->name);
            }
            return 0;
        }
    }
#endif
    return -1;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_reconfigure(TunnerAudioEngine* engine, uint32_t sample_rate, uint32_t block_size) {
    if (engine == NULL) return -1;
    int was_running = 0;
#if TUNNER_HAS_MINIAUDIO
    was_running = engine->device_initialized;
    if (was_running) {
        tunner_engine_stop_duplex(engine);
    }
#endif
    engine->sample_rate = sample_rate > 0 ? sample_rate : 48000;
    engine->block_size = (block_size >= 64 && block_size <= 4096) ? block_size : 256;

#if TUNNER_HAS_MINIAUDIO
    if (was_running) {
        return tunner_engine_start_duplex(engine);
    }
#endif
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_select_output_device(TunnerAudioEngine* engine, const char* device_id) {
    if (engine == NULL) return -1;
#if TUNNER_HAS_MINIAUDIO
    if (device_id != NULL) {
        snprintf(engine->selected_output_device_id, sizeof(engine->selected_output_device_id), "%s", device_id);
    } else {
        engine->selected_output_device_id[0] = '\0';
    }
    if (engine->device_initialized) {
        int was_running = engine->device_initialized;
        tunner_engine_stop_duplex(engine);
        if (was_running) {
            tunner_engine_start_duplex(engine);
        }
    }
#endif
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_select_cue_output_device(TunnerAudioEngine* engine, const char* device_id) {
    if (engine == NULL) return -1;
#if TUNNER_HAS_MINIAUDIO
    if (device_id != NULL) {
        snprintf(engine->selected_cue_output_device_id, sizeof(engine->selected_cue_output_device_id), "%s", device_id);
    } else {
        engine->selected_cue_output_device_id[0] = '\0';
    }
#endif
    return 0;
}
