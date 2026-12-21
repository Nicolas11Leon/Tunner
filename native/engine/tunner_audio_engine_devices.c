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

TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_latency_info(
    const TunnerAudioEngine* engine,
    TunnerEngineLatencyInfo* out_info
) {
    if (engine == NULL || out_info == NULL) return -1;
    const unsigned before = atomic_load_explicit(
        &engine->latency_info_seq, memory_order_acquire
    );
    if ((before & 1u) != 0u) return -1;
    out_info->configured_sample_rate = atomic_load_explicit(
        &engine->latency_configured_sample_rate, memory_order_relaxed
    );
    out_info->configured_block_frames = atomic_load_explicit(
        &engine->latency_configured_block_frames, memory_order_relaxed
    );
    out_info->playback_sample_rate = atomic_load_explicit(
        &engine->latency_playback_sample_rate, memory_order_relaxed
    );
    out_info->playback_period_frames = atomic_load_explicit(
        &engine->latency_playback_period_frames, memory_order_relaxed
    );
    out_info->playback_available = atomic_load_explicit(
        &engine->latency_playback_available, memory_order_relaxed
    );
    const unsigned after = atomic_load_explicit(
        &engine->latency_info_seq, memory_order_acquire
    );
    return before == after && (after & 1u) == 0u ? 0 : -1;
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

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_is_limiter_multiband_enabled(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return 0u;
    }
    return engine->limiter.multiband_enabled;
}

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_limiter_guard_corrections(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return 0u;
    }
    return engine->limiter.guard_correction_count;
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
    atomic_store_explicit(&track->source_type, source_type, memory_order_release);
    atomic_store_explicit(
        &track->active,
        (source_type != TUNNER_SOURCE_NONE) ? 1u : 0u,
        memory_order_release
    );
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

static int32_t tunner_engine_decode_stereo(
    ma_decoder* decoder,
    float** out_left,
    float** out_right,
    uint32_t* out_frame_count,
    uint32_t* out_sample_rate
) {
    ma_uint64 total_frames = 0;
    ma_decoder_get_length_in_pcm_frames(decoder, &total_frames);
    if (total_frames == 0 || total_frames > 100000000) {
        total_frames = 48000 * 60;
    }

    uint32_t capacity = (uint32_t)total_frames;
    float* left = (float*)malloc(capacity * sizeof(float));
    float* right = (float*)malloc(capacity * sizeof(float));
    const uint32_t chunk_size = 4096;
    float* chunk_interleaved = (float*)malloc(chunk_size * 2 * sizeof(float));
    if (left == NULL || right == NULL || chunk_interleaved == NULL) {
        free(left);
        free(right);
        free(chunk_interleaved);
        return -2;
    }

    uint32_t frames_read_total = 0;
    while (1) {
        ma_uint64 frames_read = 0;
        ma_result result = ma_decoder_read_pcm_frames(
            decoder, chunk_interleaved, chunk_size, &frames_read
        );
        if (frames_read == 0 || result != MA_SUCCESS) {
            break;
        }

        if (frames_read_total + frames_read > capacity) {
            if (capacity >= 100000000u) {
                break;
            }
            uint32_t new_capacity = capacity > 50000000u
                ? 100000000u : capacity * 2u;
            float* new_left = (float*)realloc(
                left, new_capacity * sizeof(float)
            );
            if (new_left == NULL) {
                break;
            }
            left = new_left;
            float* new_right = (float*)realloc(
                right, new_capacity * sizeof(float)
            );
            if (new_right == NULL) {
                break;
            }
            right = new_right;
            capacity = new_capacity;
        }

        for (uint32_t i = 0; i < (uint32_t)frames_read; i++) {
            left[frames_read_total + i] = chunk_interleaved[i * 2];
            right[frames_read_total + i] = chunk_interleaved[i * 2 + 1];
        }
        frames_read_total += (uint32_t)frames_read;
    }

    free(chunk_interleaved);
    *out_left = left;
    *out_right = right;
    *out_frame_count = frames_read_total;
    *out_sample_rate = 48000;
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_decode_memory(
    const void* data,
    size_t data_size,
    float** out_left,
    float** out_right,
    uint32_t* out_frame_count,
    uint32_t* out_sample_rate
) {
    if (!TUNNER_HAS_MINIAUDIO || data == NULL || data_size == 0 ||
        out_left == NULL || out_right == NULL || out_frame_count == NULL ||
        out_sample_rate == NULL) {
        return -1;
    }

    ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 2, 48000);
    ma_decoder decoder;
    ma_result result = ma_decoder_init_memory(data, data_size, &config, &decoder);
    if (result != MA_SUCCESS) {
        return (int32_t)result;
    }

    int32_t decode_result = tunner_engine_decode_stereo(
        &decoder, out_left, out_right, out_frame_count, out_sample_rate
    );
    ma_decoder_uninit(&decoder);
    return decode_result;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_decode_file(
    const char* file_path,
    float** out_left,
    float** out_right,
    uint32_t* out_frame_count,
    uint32_t* out_sample_rate
) {
    if (!TUNNER_HAS_MINIAUDIO || file_path == NULL || out_left == NULL ||
        out_right == NULL || out_frame_count == NULL || out_sample_rate == NULL) {
        return -1;
    }

    ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 2, 48000);
    ma_decoder decoder;
    ma_result result = ma_decoder_init_file(file_path, &config, &decoder);
    if (result != MA_SUCCESS) {
        return (int32_t)result;
    }

    int32_t decode_result = tunner_engine_decode_stereo(
        &decoder, out_left, out_right, out_frame_count, out_sample_rate
    );
    ma_decoder_uninit(&decoder);
    return decode_result;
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
    _tunner_latency_info_publish(
        engine, engine->sample_rate, engine->block_size, 0u, 0u, 0u
    );
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        _tunner_sidechain_update_coefficients(&engine->tracks[t], engine->sample_rate);
        engine->tracks[t].sidechain_envelope = 0.0f;
    }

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
    const int is_default_request =
        (device_id == NULL || device_id[0] == '\0' ||
         strcmp(device_id, "default") == 0);
    if (!is_default_request) {
        snprintf(engine->selected_output_device_id, sizeof(engine->selected_output_device_id), "%s", device_id);
    } else {
        engine->selected_output_device_id[0] = '\0';
    }
    if (engine->device_initialized) {
        const int was_duplex = engine->duplex_requested;
        tunner_engine_stop_duplex(engine);
        if (was_duplex) {
            tunner_engine_start_duplex(engine);
        } else {
            tunner_engine_start_playback(engine);
        }
    }
#endif
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_capture_device_count(void) {
#if TUNNER_HAS_MINIAUDIO
    _tunner_ensure_context();
    if (!g_tunner_ma_context_initialized) return 0;
    ma_device_info* pPlaybackDeviceInfos;
    ma_uint32 playbackDeviceCount;
    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    if (ma_context_get_devices(
            &g_tunner_ma_context,
            &pPlaybackDeviceInfos,
            &playbackDeviceCount,
            &pCaptureDeviceInfos,
            &captureDeviceCount) == MA_SUCCESS) {
        return (int32_t)captureDeviceCount;
    }
#endif
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_capture_device_info(
    uint32_t index,
    char* out_name,
    uint32_t max_name_len,
    char* out_id,
    uint32_t max_id_len
) {
#if TUNNER_HAS_MINIAUDIO
    _tunner_ensure_context();
    if (!g_tunner_ma_context_initialized) return -1;
    ma_device_info* pPlaybackDeviceInfos;
    ma_uint32 playbackDeviceCount;
    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    if (ma_context_get_devices(
            &g_tunner_ma_context,
            &pPlaybackDeviceInfos,
            &playbackDeviceCount,
            &pCaptureDeviceInfos,
            &captureDeviceCount) == MA_SUCCESS) {
        if (index < captureDeviceCount) {
            ma_device_info* info = &pCaptureDeviceInfos[index];
            if (out_name && max_name_len > 0) {
                snprintf(out_name, max_name_len, "%s", info->name);
            }
            if (out_id && max_id_len > 0) {
                snprintf(out_id, max_id_len, "%s", info->name);
            }
            return 0;
        }
    }
#else
    (void)index;
    (void)out_name;
    (void)max_name_len;
    (void)out_id;
    (void)max_id_len;
#endif
    return -1;
}

#if TUNNER_HAS_MINIAUDIO
static ma_device_id* _tunner_resolve_capture_device_by_id(
    const char* device_id,
    ma_device_id* device_id_out
) {
    if (device_id == NULL || device_id[0] == '\0' || device_id_out == NULL) {
        return NULL;
    }
    _tunner_ensure_context();
    if (!g_tunner_ma_context_initialized) {
        return NULL;
    }
    ma_device_info* pPlaybackDeviceInfos;
    ma_uint32 playbackDeviceCount;
    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    if (ma_context_get_devices(
            &g_tunner_ma_context,
            &pPlaybackDeviceInfos,
            &playbackDeviceCount,
            &pCaptureDeviceInfos,
            &captureDeviceCount) == MA_SUCCESS) {
        for (ma_uint32 i = 0; i < captureDeviceCount; i++) {
            if (strcmp(pCaptureDeviceInfos[i].name, device_id) == 0) {
                *device_id_out = pCaptureDeviceInfos[i].id;
                return device_id_out;
            }
        }
    }
    return NULL;
}

TUNNER_ENGINE_INTERNAL ma_device_id* _tunner_resolve_capture_device(
    TunnerAudioEngine* engine,
    ma_device_id* device_id_out
) {
    if (engine == NULL || engine->selected_input_device_id[0] == '\0') {
        return NULL;
    }
    return _tunner_resolve_capture_device_by_id(
        engine->selected_input_device_id,
        device_id_out
    );
}
#endif

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_selected_input_device(
    const TunnerAudioEngine* engine,
    char* out_id,
    uint32_t max_len
) {
    if (engine == NULL || out_id == NULL || max_len == 0u) {
        return -1;
    }
#if TUNNER_HAS_MINIAUDIO
    if (engine->selected_input_device_id[0] == '\0') {
        snprintf(out_id, max_len, "%s", "default");
    } else {
        snprintf(out_id, max_len, "%s", engine->selected_input_device_id);
    }
#else
    snprintf(out_id, max_len, "%s", "default");
#endif
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_select_input_device(
    TunnerAudioEngine* engine,
    const char* device_id
) {
    if (engine == NULL) return -1;
#if TUNNER_HAS_MINIAUDIO
    const int is_default_request =
        (device_id == NULL || device_id[0] == '\0' ||
         strcmp(device_id, "default") == 0);
    if (!is_default_request) {
        ma_device_id resolved;
        if (_tunner_resolve_capture_device_by_id(device_id, &resolved) == NULL) {
            return -2;
        }
    }

    char previous_id[sizeof(engine->selected_input_device_id)];
    snprintf(
        previous_id,
        sizeof(previous_id),
        "%s",
        engine->selected_input_device_id
    );

    if (is_default_request) {
        engine->selected_input_device_id[0] = '\0';
    } else {
        snprintf(
            engine->selected_input_device_id,
            sizeof(engine->selected_input_device_id),
            "%s",
            device_id
        );
    }

    if (engine->device_initialized && engine->duplex_requested) {
        tunner_engine_stop_duplex(engine);
        int32_t rc = tunner_engine_start_duplex(engine);
        if (rc != 0 || (!is_default_request && !engine->device_has_capture)) {
            snprintf(
                engine->selected_input_device_id,
                sizeof(engine->selected_input_device_id),
                "%s",
                previous_id
            );
            tunner_engine_stop_duplex(engine);
            tunner_engine_start_duplex(engine);
            return rc != 0 ? rc : -3;
        }
    }
#else
    (void)device_id;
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
