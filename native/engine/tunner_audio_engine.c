#if !defined(_WIN32) && !defined(_WIN64) && !defined(__APPLE__) && !defined(_POSIX_C_SOURCE)
    #define _POSIX_C_SOURCE 199309L
#endif

#define TUNNER_MINIAUDIO_IMPL
#include "tunner_audio_engine_internal.h"

#include <errno.h>
#if defined(_WIN32) || defined(_WIN64)
    #ifndef WIN32_LEAN_AND_MEAN
        #define WIN32_LEAN_AND_MEAN
    #endif
    #include <windows.h>
#else
    #include <time.h>
#endif

#define TUNNER_RT_QUIESCE_SLEEP_US 100u
#define TUNNER_RT_QUIESCE_MAX_WAIT_ITERS 20000u

static void _tunner_quiesce_sleep(void) {
#if defined(_WIN32) || defined(_WIN64)
    Sleep(1);
#else
    struct timespec delay;
    delay.tv_sec = 0;
    delay.tv_nsec = (long)TUNNER_RT_QUIESCE_SLEEP_US * 1000L;
    while (nanosleep(&delay, &delay) != 0 && errno == EINTR) {
    }
#endif
}

static int32_t _tunner_track_quiesce_begin(TunnerTrack* track) {
    atomic_fetch_add_explicit(&track->rt_quiesce_count, 1u, memory_order_seq_cst);
    uint32_t iters = 0u;
    while (atomic_load_explicit(&track->rt_in_flight, memory_order_seq_cst) != 0u) {
        if (iters >= TUNNER_RT_QUIESCE_MAX_WAIT_ITERS) {
            atomic_fetch_sub_explicit(&track->rt_quiesce_count, 1u, memory_order_release);
            return -3;
        }
        _tunner_quiesce_sleep();
        iters++;
    }
    return 0;
}

static void _tunner_track_quiesce_end(TunnerTrack* track) {
    atomic_fetch_sub_explicit(&track->rt_quiesce_count, 1u, memory_order_release);
}
TUNNER_ENGINE_EXPORT TunnerAudioEngine* tunner_engine_create(
    uint32_t sample_rate,
    uint32_t block_size
) {
    TunnerAudioEngine* engine =
        (TunnerAudioEngine*)calloc(1, sizeof(TunnerAudioEngine));
    if (engine == NULL) {
        return NULL;
    }

    engine->sample_rate = (sample_rate > 0u) ? sample_rate : 48000u;
    engine->block_size = (block_size > 0u && block_size <= TUNNER_ENGINE_MAX_BLOCK_FRAMES)
                             ? block_size
                             : 128u;
    engine->clip_resampler = tunner_clip_resampler_create();

    atomic_init(&engine->is_running, 0);
    atomic_init(&engine->dropped_commands, 0u);
    atomic_init(&engine->capture_overruns, 0u);
    atomic_init(&engine->meters_seq, 0u);
    atomic_init(&engine->latency_info_seq, 0u);
    atomic_init(&engine->latency_configured_sample_rate, engine->sample_rate);
    atomic_init(&engine->latency_configured_block_frames, engine->block_size);
    atomic_init(&engine->latency_playback_sample_rate, 0u);
    atomic_init(&engine->latency_playback_period_frames, 0u);
    atomic_init(&engine->latency_playback_available, 0u);
    atomic_init(&engine->cmd_queue.write_idx, 0u);
    atomic_init(&engine->cmd_queue.read_idx, 0u);
    atomic_init(&engine->capture_ring.write_idx, 0u);
    atomic_init(&engine->capture_ring.read_idx, 0u);
    atomic_init(&engine->aec_enabled, 0);
    atomic_init(&engine->aec_reset_requested, 0);
    _tunner_engine_aec_init(&engine->aec_state);
    atomic_init(&engine->master_capture_enabled, 0);
    atomic_init(&engine->split_cue_config, 0u);
    atomic_init(&engine->master_capture_ring.write_idx, 0u);
    atomic_init(&engine->master_capture_ring.read_idx, 0u);

    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        TunnerTrack* track = &engine->tracks[t];
        atomic_init(&track->pcm_ring.write_idx, 0u);
        atomic_init(&track->pcm_ring.read_idx, 0u);
        atomic_init(&track->file_stream_state, 0u);
        atomic_init(&track->file_stream_ready, 0u);
        atomic_init(&track->file_stream_requested_generation, 0u);
        atomic_init(&track->file_stream_published_generation, 0u);
        atomic_init(&track->file_stream_flush_write_idx, 0u);
        atomic_init(&track->file_stream_paused, 0u);
        track->file_stream_consumed_generation = 0u;
        atomic_init(&track->file_stream_seek_frame, 0u);
        atomic_init(&track->file_stream_loop_enabled, 0u);
        atomic_init(&track->loop_region_enabled, 0u);
        atomic_init(&track->loop_region_start, 0u);
        atomic_init(&track->loop_region_end, 0u);
        atomic_init(&track->pull_enabled, 0u);
        atomic_init(&track->pull_in_flight, 0u);
        track->pull_cb = NULL;
        track->pull_user_data = NULL;
        track->pull_on_detach = NULL;
        atomic_init(&track->active, (t == 0u) ? 1u : 0u);
        atomic_init(&track->source_type, TUNNER_SOURCE_NONE);
        track->route_bus = 0;
        track->mute = 0u;
        track->solo = 0u;
        atomic_init(&track->loop_enabled, 0u); /* loop: false por defecto */
        atomic_init(&track->rt_quiesce_count, 0u);
        atomic_init(&track->rt_in_flight, 0u);
        track->key_lock = 1u;
        track->tempo_ratio = 1.0f;
        track->pitch_semitones = 0.0f;
        track->sidechain_enabled = 0u;
        track->sidechain_key_track = UINT32_MAX;
        track->sidechain_threshold_db = TUNNER_ENGINE_SIDECHAIN_DEFAULT_THRESHOLD_DB;
        track->sidechain_threshold_linear = powf(
            10.0f,
            TUNNER_ENGINE_SIDECHAIN_DEFAULT_THRESHOLD_DB * 0.05f
        );
        track->sidechain_ratio_exponent = 1.0f -
            1.0f / TUNNER_ENGINE_SIDECHAIN_DEFAULT_RATIO;
        track->sidechain_attack_ms = TUNNER_ENGINE_SIDECHAIN_DEFAULT_ATTACK_MS;
        track->sidechain_release_ms = TUNNER_ENGINE_SIDECHAIN_DEFAULT_RELEASE_MS;
        track->sidechain_envelope = 0.0f;
        _tunner_sidechain_update_coefficients(track, engine->sample_rate);
        _tunner_ramp_init(&track->gain_ramp, 1.0f);
        _tunner_ramp_init(&track->audible_ramp, 1.0f);
        _tunner_track_pan_init(&track->pan_ramp, 0.0f);
        for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
            _tunner_ramp_init(&track->send_ramp[b], 0.0f);
            _tunner_ramp_init(&track->route_ramp[b], b == 0u ? 1.0f : 0.0f);
        }
        tunner_dj_eq_init(&track->eq, engine->sample_rate);
        tunner_bipolar_filter_init(&track->filter, engine->sample_rate);
        tunner_binaural_panner_init(&track->binaural_panner);
        if (_tunner_track_has_dj_fx(t)) {
            track->delay = (TunnerStereoDelay*)calloc(1, sizeof(TunnerStereoDelay));
            if (track->delay != NULL) tunner_stereo_delay_init(track->delay);
            track->beat_fx = tunner_dj_beat_fx_create(engine->sample_rate);
            track->sinc = tunner_sinc_create();
            track->wsola = tunner_wsola_create(engine->sample_rate);
        }
        track->sine_freq_hz = 440.0f;
        track->sine_amp = 0.0f;
        track->sine_phase = 0.0;
        atomic_init(&track->pcm_ring.write_idx, 0u);
        atomic_init(&track->pcm_ring.read_idx, 0u);
    }

    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        TunnerBus* bus = &engine->buses[b];
        bus->active = (b == 0u) ? 1u : 0u;
        bus->mute = 0u;
        bus->solo = 0u;
        _tunner_ramp_init(&bus->gain_ramp, 1.0f);
        _tunner_ramp_init(&bus->audible_ramp, 1.0f);
        _tunner_bus_pan_init(&bus->pan_ramp, 0.0f);
        bus->reverb = tunner_freeverb_create(engine->sample_rate);
    }

    engine->master_mute = 0u;
    engine->master_mono = 0u;
    tunner_dj_eq_init(&engine->master_eq, engine->sample_rate);
    _tunner_master_dynamics_init(&engine->master_comp, engine->sample_rate);
    _tunner_ramp_init(&engine->master_gain_ramp, 1.0f);
    _tunner_ramp_init(&engine->master_audible_ramp, 1.0f);
    _tunner_limiter_init(&engine->limiter, engine->sample_rate);
    tunner_sequencer_init(&engine->sequencer, engine->sample_rate);
    engine->sequencer_gain_state.metronome_gain_target = 1.0f;
    engine->sequencer_gain_state.score_gain_target = 1.0f;
    engine->sequencer_gain_state.ramp_ms = TUNNER_DEZIPPER_MS;
    engine->dezipper_ms = TUNNER_DEZIPPER_MS;
    engine->meters.master_peak_db_l = -120.0f;
    engine->meters.master_peak_db_r = -120.0f;

    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        TunnerPcmClipSlot* slot = &engine->clip_slots[s];
        atomic_init(&slot->state, TUNNER_CLIP_FREE);
        atomic_init(&slot->paused, 0u);
        atomic_init(&slot->seek_pending, 0u);
        atomic_init(&slot->seek_frame, 0u);
        atomic_init(&slot->gain_bits, _tunner_float_to_bits(1.0f));
        atomic_init(&slot->rate_bits, _tunner_float_to_bits(1.0f));
    }

    return engine;
}

TUNNER_ENGINE_EXPORT void tunner_engine_destroy(TunnerAudioEngine* engine) {
    if (engine == NULL) {
        return;
    }
    tunner_engine_stop_duplex(engine);
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        TunnerTrack* track = &engine->tracks[t];
        (void)_tunner_engine_set_track_pull_callback_ex(engine, t, NULL, NULL, NULL);
        (void)_tunner_engine_stop_file_stream(engine, t);
        free(track->delay);
        tunner_dj_beat_fx_destroy(track->beat_fx);
        tunner_sinc_destroy(track->sinc);
        tunner_wsola_destroy(track->wsola);
        free(track->deck_buf_l);
        free(track->deck_buf_r);
    }
    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        tunner_freeverb_destroy(engine->buses[b].reverb);
    }
    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        TunnerPcmClipSlot* slot = &engine->clip_slots[s];
        if (slot->left != NULL) { free(slot->left); slot->left = NULL; }
        if (slot->right != NULL) { free(slot->right); slot->right = NULL; }
    }
    tunner_clip_resampler_destroy(engine->clip_resampler);
    free(engine);
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_has_miniaudio(void) {
    return TUNNER_HAS_MINIAUDIO;
}

#if TUNNER_HAS_MINIAUDIO
TUNNER_ENGINE_INTERNAL ma_context g_tunner_ma_context;
TUNNER_ENGINE_INTERNAL int g_tunner_ma_context_initialized = 0;

TUNNER_ENGINE_INTERNAL void _tunner_ensure_context(void) {
    if (!g_tunner_ma_context_initialized) {
        if (ma_context_init(NULL, 0, NULL, &g_tunner_ma_context) == MA_SUCCESS) {
            g_tunner_ma_context_initialized = 1;
        }
    }
}
#endif

#if TUNNER_HAS_MINIAUDIO
static ma_device_id* _tunner_resolve_playback_device(
    TunnerAudioEngine* engine,
    ma_device_id* device_id_out
) {
    if (engine->selected_output_device_id[0] != '\0') {
        _tunner_ensure_context();
        if (g_tunner_ma_context_initialized) {
            ma_device_info* pPlaybackDeviceInfos;
            ma_uint32 playbackDeviceCount;
            ma_device_info* pCaptureDeviceInfos;
            ma_uint32 captureDeviceCount;
            if (ma_context_get_devices(&g_tunner_ma_context, &pPlaybackDeviceInfos, &playbackDeviceCount, &pCaptureDeviceInfos, &captureDeviceCount) == MA_SUCCESS) {
                for (ma_uint32 i = 0; i < playbackDeviceCount; i++) {
                    if (strcmp(pPlaybackDeviceInfos[i].name, engine->selected_output_device_id) == 0) {
                        *device_id_out = pPlaybackDeviceInfos[i].id;
                        return device_id_out;
                    }
                }
            }
        }
    }
    return NULL;
}
#endif

TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_playback(TunnerAudioEngine* engine) {
    if (engine == NULL) return -1;
#if TUNNER_HAS_MINIAUDIO
    if (engine->device_initialized) return 0;
    ma_device_id playback_device_id_obj;
    ma_device_id* pPlaybackDeviceID = _tunner_resolve_playback_device(
        engine, &playback_device_id_obj
    );
    if (engine->selected_output_device_id[0] != '\0' &&
        strcmp(engine->selected_output_device_id, "default") != 0 &&
        pPlaybackDeviceID == NULL) {
        return -2;
    }
    ma_device_config config = ma_device_config_init(ma_device_type_playback);
    config.playback.format = ma_format_f32;
    config.playback.channels = 2;
    config.playback.pDeviceID = pPlaybackDeviceID;
    config.sampleRate = engine->sample_rate;
    config.periodSizeInFrames = engine->block_size;
    config.dataCallback = _tunner_ma_duplex_callback;
    config.pUserData = engine;

    ma_result res = ma_device_init(NULL, &config, &engine->device);
    if (res != MA_SUCCESS) return (int32_t)res;
    engine->device_initialized = 1;
    engine->device_has_capture = 0;
    engine->duplex_requested = 0;
    res = ma_device_start(&engine->device);
    if (res != MA_SUCCESS) {
        ma_device_uninit(&engine->device);
        engine->device_initialized = 0;
        return (int32_t)res;
    }
    const uint32_t playback_rate = engine->device.playback.internalSampleRate;
    const uint32_t playback_period = engine->device.playback.internalPeriodSizeInFrames;
    _tunner_latency_info_publish(
        engine, engine->sample_rate, engine->block_size,
        playback_rate, playback_period,
        playback_rate > 0u && playback_period > 0u ? 1u : 0u
    );
    atomic_store_explicit(&engine->is_running, 1, memory_order_release);
    return 0;
#else
    return -100;
#endif
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_duplex(TunnerAudioEngine* engine) {
    if (engine == NULL) {
        return -1;
    }
#if TUNNER_HAS_MINIAUDIO
    if (engine->device_initialized) {
        return 0;
    }
    engine->duplex_requested = 1;
    ma_device_id playback_device_id_obj;
    ma_device_id* pPlaybackDeviceID = _tunner_resolve_playback_device(
        engine, &playback_device_id_obj
    );
    ma_device_id capture_device_id_obj;
    ma_device_id* pCaptureDeviceID = _tunner_resolve_capture_device(
        engine, &capture_device_id_obj
    );

    ma_device_config config = ma_device_config_init(ma_device_type_duplex);
    config.playback.format = ma_format_f32;
    config.playback.channels = 2;
    config.playback.pDeviceID = pPlaybackDeviceID;
    config.capture.format = ma_format_f32;
    config.capture.channels = 2;
    config.capture.pDeviceID = pCaptureDeviceID;
    config.sampleRate = engine->sample_rate;
    config.periodSizeInFrames = engine->block_size;
    config.dataCallback = _tunner_ma_duplex_callback;
    config.pUserData = engine;

    ma_result res = ma_device_init(NULL, &config, &engine->device);
    if (res == MA_SUCCESS) {
        engine->device_initialized = 1;
        engine->device_has_capture = 1;
        res = ma_device_start(&engine->device);
        if (res == MA_SUCCESS) {
            const uint32_t playback_rate = engine->device.playback.internalSampleRate;
            const uint32_t playback_period =
                engine->device.playback.internalPeriodSizeInFrames;
            _tunner_latency_info_publish(
                engine, engine->sample_rate, engine->block_size,
                playback_rate, playback_period,
                playback_rate > 0u && playback_period > 0u ? 1u : 0u
            );
            atomic_store_explicit(&engine->is_running, 1, memory_order_release);
            return 0;
        }
        ma_device_uninit(&engine->device);
        engine->device_initialized = 0;
        engine->device_has_capture = 0;
    }

    /* Fallback a playback-only si captura+playback simultaneo falla (ej. microfono ocupado) */
    ma_device_config pb_config = ma_device_config_init(ma_device_type_playback);
    pb_config.playback.format = ma_format_f32;
    pb_config.playback.channels = 2;
    pb_config.playback.pDeviceID = pPlaybackDeviceID;
    pb_config.sampleRate = engine->sample_rate;
    pb_config.periodSizeInFrames = engine->block_size;
    pb_config.dataCallback = _tunner_ma_duplex_callback;
    pb_config.pUserData = engine;

    res = ma_device_init(NULL, &pb_config, &engine->device);
    if (res != MA_SUCCESS) {
        return (int32_t)res;
    }
    engine->device_initialized = 1;
    engine->device_has_capture = 0;
    res = ma_device_start(&engine->device);
    if (res != MA_SUCCESS) {
        ma_device_uninit(&engine->device);
        engine->device_initialized = 0;
        return (int32_t)res;
    }
    const uint32_t playback_rate = engine->device.playback.internalSampleRate;
    const uint32_t playback_period = engine->device.playback.internalPeriodSizeInFrames;
    _tunner_latency_info_publish(
        engine, engine->sample_rate, engine->block_size,
        playback_rate, playback_period,
        playback_rate > 0u && playback_period > 0u ? 1u : 0u
    );
    atomic_store_explicit(&engine->is_running, 1, memory_order_release);
    return 0;
#else
    return -100;
#endif
}

TUNNER_ENGINE_EXPORT void tunner_engine_stop_duplex(TunnerAudioEngine* engine) {
    if (engine == NULL) {
        return;
    }
#if TUNNER_HAS_MINIAUDIO
    if (engine->device_initialized) {
        ma_device_uninit(&engine->device);
        engine->device_initialized = 0;
    }
    engine->device_has_capture = 0;
    engine->duplex_requested = 0;
#endif
    _tunner_latency_info_publish(
        engine, engine->sample_rate, engine->block_size, 0u, 0u, 0u
    );
    atomic_store_explicit(&engine->is_running, 0, memory_order_release);
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_is_running(const TunnerAudioEngine* engine) {
    if (engine == NULL) {
        return 0;
    }
    return atomic_load_explicit(&engine->is_running, memory_order_acquire) ? 1 : 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_enqueue_command(
    TunnerAudioEngine* engine,
    const TunnerEngineCommand* cmd
) {
    if (engine == NULL || cmd == NULL) {
        return -1;
    }
    if (_tunner_command_lacks_fx(engine, cmd)) {
        return TUNNER_ENGINE_ERR_TRACK_WITHOUT_FX;
    }
    TunnerCommandQueue* q = &engine->cmd_queue;
    uint32_t w = atomic_load_explicit(&q->write_idx, memory_order_relaxed);
    uint32_t r = atomic_load_explicit(&q->read_idx, memory_order_acquire);
    if ((uint32_t)(w - r) >= TUNNER_ENGINE_CMD_QUEUE_CAPACITY) {
        atomic_fetch_add_explicit(&engine->dropped_commands, 1u, memory_order_relaxed);
        return -2;
    }
    q->slots[w & TUNNER_CMD_QUEUE_MASK] = *cmd;
    atomic_store_explicit(&q->write_idx, w + 1u, memory_order_release);
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_enqueue_scalar(
    TunnerAudioEngine* engine,
    uint32_t type,
    uint32_t target_id,
    uint32_t aux_id,
    uint32_t value_u1,
    float value_f1,
    float value_f2
) {
    TunnerEngineCommand cmd;
    cmd.type = type;
    cmd.target_id = target_id;
    cmd.aux_id = aux_id;
    cmd.value_u1 = value_u1;
    cmd.value_f1 = value_f1;
    cmd.value_f2 = value_f2;
    return tunner_engine_enqueue_command(engine, &cmd);
}

TUNNER_ENGINE_INTERNAL int32_t _tunner_engine_set_track_pull_callback_ex(
    TunnerAudioEngine* engine, uint32_t track_index,
    TunnerTrackPullCallback callback, void* user_data,
    TunnerTrackPullDetachCallback on_detach
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) return -1;
    TunnerTrack* track = &engine->tracks[track_index];
    if (_tunner_track_quiesce_begin(track) != 0) return -3;

    atomic_store_explicit(&track->pull_enabled, 0u, memory_order_seq_cst);
    while (atomic_load_explicit(&track->pull_in_flight, memory_order_seq_cst) != 0u) {
        _tunner_quiesce_sleep();
    }

    TunnerTrackPullDetachCallback old_on_detach = track->pull_on_detach;
    void* old_user_data = track->pull_user_data;
    track->pull_cb = callback;
    track->pull_user_data = user_data;
    track->pull_on_detach = on_detach;
    if (callback != NULL) {
        atomic_store_explicit(&track->active, 1u, memory_order_relaxed);
        atomic_store_explicit(&track->source_type, TUNNER_SOURCE_CALLBACK, memory_order_relaxed);
        atomic_store_explicit(&track->pull_enabled, 1u, memory_order_release);
    }
    _tunner_track_quiesce_end(track);

    if (old_on_detach != NULL && (old_on_detach != on_detach || old_user_data != user_data)) {
        old_on_detach(old_user_data);
    }
    return 0;
}

TUNNER_ENGINE_INTERNAL int32_t _tunner_engine_detach_track_pull_callback_if_match(
    TunnerAudioEngine* engine, uint32_t track_index,
    TunnerTrackPullCallback expected_callback, void* expected_user_data
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) return -1;
    TunnerTrack* track = &engine->tracks[track_index];
    if (track->pull_cb != expected_callback || track->pull_user_data != expected_user_data) {
        return 0;
    }
    return _tunner_engine_set_track_pull_callback_ex(engine, track_index, NULL, NULL, NULL);
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_pull_callback(
    TunnerAudioEngine* engine, uint32_t track_index,
    TunnerTrackPullCallback callback, void* user_data
) {
    return _tunner_engine_set_track_pull_callback_ex(engine, track_index, callback, user_data, NULL);
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_write_track_pcm(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    const float* left,
    const float* right,
    uint32_t frame_count
) {
    if (engine == NULL ||
        track_index >= TUNNER_ENGINE_MAX_TRACKS ||
        left == NULL ||
        right == NULL) {
        return -1;
    }
    TunnerTrack* track = &engine->tracks[track_index];
    atomic_store_explicit(&track->active, 1u, memory_order_release);
    atomic_store_explicit(&track->source_type, TUNNER_SOURCE_PCM_RING, memory_order_release);

    TunnerPcmRing* ring = &track->pcm_ring;
    uint32_t w = atomic_load_explicit(&ring->write_idx, memory_order_relaxed);
    uint32_t r = atomic_load_explicit(&ring->read_idx, memory_order_acquire);
    uint32_t free_slots = TUNNER_ENGINE_PCM_RING_FRAMES - (w - r);
    uint32_t to_write = (frame_count <= free_slots) ? frame_count : free_slots;

    for (uint32_t i = 0u; i < to_write; i++) {
        uint32_t idx = (w + i) & TUNNER_PCM_RING_MASK;
        ring->left[idx] = left[i];
        ring->right[idx] = right[i];
    }
    atomic_store_explicit(&ring->write_idx, w + to_write, memory_order_release);
    return (int32_t)to_write;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_capture_pcm(
    TunnerAudioEngine* engine,
    float* out_left,
    float* out_right,
    uint32_t max_frames
) {
    if (engine == NULL || out_left == NULL || out_right == NULL) {
        return -1;
    }
    TunnerPcmRing* cap = &engine->capture_ring;
    uint32_t r = atomic_load_explicit(&cap->read_idx, memory_order_relaxed);
    uint32_t w = atomic_load_explicit(&cap->write_idx, memory_order_acquire);
    uint32_t avail = w - r;
    uint32_t to_read = (max_frames < avail) ? max_frames : avail;

    for (uint32_t i = 0u; i < to_read; i++) {
        uint32_t idx = (r + i) & TUNNER_PCM_RING_MASK;
        out_left[i] = cap->left[idx];
        out_right[i] = cap->right[idx];
    }
    atomic_store_explicit(&cap->read_idx, r + to_read, memory_order_release);
    return (int32_t)to_read;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_track_loop(
    const TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) {
        return -1;
    }
    return atomic_load_explicit(&engine->tracks[track_index].loop_enabled, memory_order_acquire) ? 1 : 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_load_track_buffer(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    const float* left,
    const float* right,
    uint32_t frame_count,
    uint32_t loop_enabled
) {
    if (engine == NULL ||
        track_index >= TUNNER_ENGINE_MAX_TRACKS ||
        left == NULL ||
        frame_count == 0u) {
        return -1;
    }
    TunnerTrack* track = &engine->tracks[track_index];
    float* new_l = (float*)calloc(frame_count, sizeof(float));
    float* new_r = (float*)calloc(frame_count, sizeof(float));
    if (new_l == NULL || new_r == NULL) {
        free(new_l);
        free(new_r);
        return -2;
    }
    memcpy(new_l, left, frame_count * sizeof(float));
    if (right != NULL) {
        memcpy(new_r, right, frame_count * sizeof(float));
    } else {
        memcpy(new_r, left, frame_count * sizeof(float));
    }
    if (_tunner_track_quiesce_begin(track) != 0) {
        free(new_l);
        free(new_r);
        return -3;
    }
    float* old_l = track->deck_buf_l;
    float* old_r = track->deck_buf_r;
    track->deck_buf_l = new_l;
    track->deck_buf_r = new_r;
    track->deck_buf_frames = frame_count;
    track->deck_play_pos = 0u;
    atomic_store_explicit(&track->loop_enabled, loop_enabled ? 1u : 0u, memory_order_relaxed);
    atomic_store_explicit(&track->active, 1u, memory_order_relaxed);
    atomic_store_explicit(&track->source_type, TUNNER_SOURCE_DECK_BUFFER, memory_order_relaxed);
    _tunner_time_pitch_reset(track);
    _tunner_track_quiesce_end(track);
    free(old_l);
    free(old_r);
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_seek_track(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t frame_pos
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) {
        return -1;
    }
    TunnerTrack* track = &engine->tracks[track_index];
    if (_tunner_track_quiesce_begin(track) != 0) {
        return -3;
    }
    if (track->deck_buf_frames == 0u) {
        track->deck_play_pos = 0u;
    } else {
        track->deck_play_pos =
            (frame_pos < track->deck_buf_frames) ? frame_pos : track->deck_buf_frames;
    }
    _tunner_time_pitch_reset(track);
    _tunner_track_quiesce_end(track);
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_master_capture_enabled(
    TunnerAudioEngine* engine,
    int32_t enabled
) {
    if (engine == NULL) {
        return -1;
    }
    if (enabled != 0) {
        atomic_store_explicit(&engine->master_capture_enabled, 0, memory_order_release);
        atomic_store_explicit(&engine->master_capture_ring.read_idx, 0u, memory_order_release);
        atomic_store_explicit(&engine->master_capture_ring.write_idx, 0u, memory_order_release);
        atomic_store_explicit(&engine->master_capture_enabled, 1, memory_order_release);
    } else {
        atomic_store_explicit(&engine->master_capture_enabled, 0, memory_order_release);
    }
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_split_cue(
    TunnerAudioEngine* engine, uint32_t enabled, uint32_t track_mask
) {
    const uint32_t valid_mask = (1u << TUNNER_ENGINE_MAX_TRACKS) - 1u;
    if (engine == NULL || (track_mask & ~valid_mask) != 0u) return -1;
    atomic_store_explicit(&engine->split_cue_config,
        (enabled ? 0x80000000u : 0u) | track_mask, memory_order_release);
    return 0;
}

/* Publish frame bounds for the deck buffer or file worker. The caller seeks
 * after changing a streaming region to discard previously buffered audio. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_loop_region(
    TunnerAudioEngine* engine, uint32_t track_index,
    uint64_t start_frame, uint64_t end_frame, uint32_t enabled
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS ||
        (enabled && end_frame <= start_frame)) return -1;
    TunnerTrack* track = &engine->tracks[track_index];
    atomic_store_explicit(&track->loop_region_enabled, 0u, memory_order_release);
    atomic_store_explicit(&track->loop_region_start, start_frame, memory_order_relaxed);
    atomic_store_explicit(&track->loop_region_end, end_frame, memory_order_relaxed);
    atomic_store_explicit(&track->loop_region_enabled, enabled ? 1u : 0u, memory_order_release);
    return 0;
}
