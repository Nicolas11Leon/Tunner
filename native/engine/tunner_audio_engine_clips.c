#include "tunner_audio_engine_internal.h"

TUNNER_ENGINE_INTERNAL void _tunner_reclaim_finished_clips(TunnerAudioEngine* engine) {
    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        TunnerPcmClipSlot* slot = &engine->clip_slots[s];
        uint32_t st = atomic_load_explicit(&slot->state, memory_order_acquire);
        if (st == TUNNER_CLIP_FINISHED) {
            if (slot->left != NULL) {
                free(slot->left);
                slot->left = NULL;
            }
            if (slot->right != NULL) {
                free(slot->right);
                slot->right = NULL;
            }
            slot->frame_count = 0u;
            slot->playhead_pos = 0.0;
            atomic_store_explicit(&slot->paused, 0u, memory_order_relaxed);
            atomic_store_explicit(&slot->seek_pending, 0u, memory_order_relaxed);
            atomic_store_explicit(&slot->state, TUNNER_CLIP_FREE, memory_order_release);
        }
    }
}

TUNNER_ENGINE_INTERNAL void _tunner_request_stop_slot(TunnerPcmClipSlot* slot) {
    uint32_t cur = atomic_load_explicit(&slot->state, memory_order_acquire);
    while (cur == TUNNER_CLIP_READY || cur == TUNNER_CLIP_PLAYING) {
        if (atomic_compare_exchange_weak_explicit(
                &slot->state,
                &cur,
                TUNNER_CLIP_STOPPING,
                memory_order_acq_rel,
                memory_order_acquire)) {
            break;
        }
    }
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_trigger_note(
    TunnerAudioEngine* engine,
    float frequency_hz,
    uint32_t duration_ms,
    float gain
) {
    if (engine == NULL) {
        return -1;
    }
    return tunner_engine_enqueue_scalar(
        engine,
        TUNNER_CMD_TRIGGER_NOTE,
        duration_ms,
        0u,
        0u,
        frequency_hz,
        gain
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_poly_notes(
    TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return -1;
    }
    return tunner_engine_enqueue_scalar(
        engine,
        TUNNER_CMD_STOP_POLY_NOTES,
        0u,
        0u,
        0u,
        0.0f,
        0.0f
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_play_pcm_clip(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t category,
    const float* left,
    const float* right,
    uint32_t frame_count,
    uint32_t source_sample_rate,
    uint32_t loop,
    float gain,
    float playback_rate
) {
    if (engine == NULL ||
        track_index >= TUNNER_ENGINE_MAX_TRACKS ||
        left == NULL ||
        frame_count == 0u ||
        source_sample_rate == 0u) {
        return -1;
    }

    _tunner_reclaim_finished_clips(engine);

    if (category == TUNNER_CLIP_CAT_DRONE || category == TUNNER_CLIP_CAT_TIMELINE) {
        for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
            TunnerPcmClipSlot* existing = &engine->clip_slots[s];
            uint32_t st = atomic_load_explicit(&existing->state, memory_order_acquire);
            if ((st == TUNNER_CLIP_READY || st == TUNNER_CLIP_PLAYING) &&
                existing->category == category) {
                _tunner_request_stop_slot(existing);
            }
        }
    }

    int free_idx = -1;
    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        uint32_t st = atomic_load_explicit(&engine->clip_slots[s].state, memory_order_acquire);
        if (st == TUNNER_CLIP_FREE) {
            free_idx = (int)s;
            break;
        }
    }
    if (free_idx < 0) {
        return -2;
    }

    float* buf_l = (float*)malloc((size_t)frame_count * sizeof(float));
    float* buf_r = (float*)malloc((size_t)frame_count * sizeof(float));
    if (buf_l == NULL || buf_r == NULL) {
        free(buf_l);
        free(buf_r);
        return -3;
    }
    memcpy(buf_l, left, (size_t)frame_count * sizeof(float));
    if (right != NULL) {
        memcpy(buf_r, right, (size_t)frame_count * sizeof(float));
    } else {
        memcpy(buf_r, left, (size_t)frame_count * sizeof(float));
    }

    TunnerTrack* track = &engine->tracks[track_index];
    uint32_t cur_source = atomic_load_explicit(&track->source_type, memory_order_acquire);
    if (cur_source != TUNNER_SOURCE_PCM_CLIPS &&
        cur_source != TUNNER_SOURCE_DRONE_CLIP &&
        cur_source != TUNNER_SOURCE_TIMELINE_CLIP) {
        uint32_t next_source = TUNNER_SOURCE_PCM_CLIPS;
        if (category == TUNNER_CLIP_CAT_DRONE) {
            next_source = TUNNER_SOURCE_DRONE_CLIP;
        } else if (category == TUNNER_CLIP_CAT_TIMELINE) {
            next_source = TUNNER_SOURCE_TIMELINE_CLIP;
        }
        atomic_store_explicit(&track->source_type, next_source, memory_order_release);
        atomic_store_explicit(&track->active, 1u, memory_order_release);
    }

    uint32_t sr = (engine->sample_rate > 0u) ? engine->sample_rate : 48000u;
    float fade_samples = 0.002f * (float)sr;
    if (fade_samples < 1.0f) fade_samples = 1.0f;

    TunnerPcmClipSlot* slot = &engine->clip_slots[free_idx];
    slot->left = buf_l;
    slot->right = buf_r;
    slot->frame_count = frame_count;
    slot->source_sample_rate = source_sample_rate;
    slot->loop = loop ? 1u : 0u;
    slot->category = category;
    slot->track_index = track_index;
    slot->playhead_pos = 0.0;
    slot->fade_env = 0.0f;
    slot->fade_step = 1.0f / fade_samples;
    _tunner_ramp_init(&slot->gain_ramp, _tunner_clamp_f(gain, 0.0f, 2.0f));
    atomic_store_explicit(&slot->paused, 0u, memory_order_relaxed);
    atomic_store_explicit(&slot->seek_pending, 0u, memory_order_relaxed);
    atomic_store_explicit(&slot->seek_frame, 0u, memory_order_relaxed);
    atomic_store_explicit(
        &slot->gain_bits,
        _tunner_float_to_bits(_tunner_clamp_f(gain, 0.0f, 2.0f)),
        memory_order_relaxed
    );
    atomic_store_explicit(
        &slot->rate_bits,
        _tunner_float_to_bits(_tunner_clamp_f(playback_rate, 0.25f, 4.0f)),
        memory_order_relaxed
    );
    atomic_store_explicit(&slot->state, TUNNER_CLIP_READY, memory_order_release);
    return free_idx;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_clip_slot(
    TunnerAudioEngine* engine,
    uint32_t slot_id
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return -1;
    }
    _tunner_request_stop_slot(&engine->clip_slots[slot_id]);
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_clips_by_category(
    TunnerAudioEngine* engine,
    uint32_t category
) {
    if (engine == NULL) {
        return -1;
    }
    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        TunnerPcmClipSlot* slot = &engine->clip_slots[s];
        uint32_t st = atomic_load_explicit(&slot->state, memory_order_acquire);
        if ((st == TUNNER_CLIP_READY || st == TUNNER_CLIP_PLAYING) &&
            slot->category == category) {
            _tunner_request_stop_slot(slot);
        }
    }
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_master_pcm(
    TunnerAudioEngine* engine,
    float* out_left,
    float* out_right,
    uint32_t max_frames
) {
    if (engine == NULL || out_left == NULL || out_right == NULL) {
        return -1;
    }
    TunnerMasterPcmRing* ring = &engine->master_capture_ring;
    uint32_t r = atomic_load_explicit(&ring->read_idx, memory_order_relaxed);
    uint32_t w = atomic_load_explicit(&ring->write_idx, memory_order_acquire);
    uint32_t avail = w - r;
    uint32_t to_read = (max_frames < avail) ? max_frames : avail;

    for (uint32_t i = 0u; i < to_read; i++) {
        uint32_t idx = (r + i) & TUNNER_MASTER_RING_MASK;
        out_left[i] = ring->left[idx];
        out_right[i] = ring->right[idx];
    }
    atomic_store_explicit(&ring->read_idx, r + to_read, memory_order_release);
    return (int32_t)to_read;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_all_clips(
    TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return -1;
    }
    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        _tunner_request_stop_slot(&engine->clip_slots[s]);
    }
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_pause_clip_slot(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    uint32_t paused
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return -1;
    }
    atomic_store_explicit(
        &engine->clip_slots[slot_id].paused,
        paused ? 1u : 0u,
        memory_order_release
    );
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_clip_gain(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    float gain
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return -1;
    }
    atomic_store_explicit(
        &engine->clip_slots[slot_id].gain_bits,
        _tunner_float_to_bits(_tunner_clamp_f(gain, 0.0f, 2.0f)),
        memory_order_relaxed
    );
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_clip_playback_rate(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    float rate
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return -1;
    }
    atomic_store_explicit(
        &engine->clip_slots[slot_id].rate_bits,
        _tunner_float_to_bits(_tunner_clamp_f(rate, 0.25f, 4.0f)),
        memory_order_relaxed
    );
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_seek_clip_slot(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    uint32_t frame_pos
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return -1;
    }
    TunnerPcmClipSlot* slot = &engine->clip_slots[slot_id];
    atomic_store_explicit(&slot->seek_frame, frame_pos, memory_order_release);
    atomic_store_explicit(&slot->seek_pending, 1u, memory_order_release);
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_is_clip_slot_active(
    const TunnerAudioEngine* engine,
    uint32_t slot_id
) {
    if (engine == NULL || slot_id >= TUNNER_ENGINE_MAX_CLIP_SLOTS) {
        return 0;
    }
    uint32_t st = atomic_load_explicit(&engine->clip_slots[slot_id].state, memory_order_acquire);
    return (st == TUNNER_CLIP_READY || st == TUNNER_CLIP_PLAYING || st == TUNNER_CLIP_STOPPING) ? 1 : 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_active_clip_count(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return 0;
    }
    int32_t count = 0;
    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        uint32_t st = atomic_load_explicit(&engine->clip_slots[s].state, memory_order_acquire);
        if (st == TUNNER_CLIP_READY || st == TUNNER_CLIP_PLAYING) {
            count++;
        }
    }
    return count;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_active_synth_voice_count(
    const TunnerAudioEngine* engine
) {
    if (engine == NULL) {
        return 0;
    }
    int32_t count = 0;
    for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
        if (engine->poly_voices[v].active) {
            count++;
        }
    }
    return count;
}
/* ============================================================================
 * Ruta Real-Time (CERO asignaciones dinamicas y CERO bloqueos desde aqui)
 * ========================================================================== */

TUNNER_ENGINE_INTERNAL void _tunner_render_internal(
    TunnerAudioEngine* engine,
    const float* capture_in,
    const float* cap_left,
    const float* cap_right,
    float* stereo_out,
    float* out_left,
    float* out_right,
    uint32_t frame_count
) {
    if (engine == NULL || frame_count == 0u) {
        return;
    }

    float track_peaks[TUNNER_ENGINE_MAX_TRACKS];
    float bus_peaks[TUNNER_ENGINE_MAX_BUSES];
    memset(track_peaks, 0, sizeof(track_peaks));
    memset(bus_peaks, 0, sizeof(bus_peaks));

    float master_peak_l = 0.0f;
    float master_peak_r = 0.0f;
    double sum_sq_l = 0.0;
    double sum_sq_r = 0.0;
    engine->limiter.min_block_gain = 1.0f;

    uint32_t offset = 0u;
    while (offset < frame_count) {
        uint32_t remaining = frame_count - offset;
        uint32_t chunk = (remaining > TUNNER_ENGINE_MAX_BLOCK_FRAMES)
                             ? TUNNER_ENGINE_MAX_BLOCK_FRAMES
                             : remaining;
        const float* cap_ptr = (capture_in != NULL) ? (capture_in + offset * 2u) : NULL;
        const float* cap_l_ptr = (cap_left != NULL) ? (cap_left + offset) : NULL;
        const float* cap_r_ptr = (cap_right != NULL) ? (cap_right + offset) : NULL;
        float* out_ptr = (stereo_out != NULL) ? (stereo_out + offset * 2u) : NULL;
        float* out_l_ptr = (out_left != NULL) ? (out_left + offset) : NULL;
        float* out_r_ptr = (out_right != NULL) ? (out_right + offset) : NULL;

        _tunner_process_chunk(
            engine,
            cap_ptr,
            cap_l_ptr,
            cap_r_ptr,
            out_ptr,
            out_l_ptr,
            out_r_ptr,
            chunk,
            track_peaks,
            bus_peaks,
            &master_peak_l,
            &master_peak_r,
            &sum_sq_l,
            &sum_sq_r
        );
        offset += chunk;
    }

    float rms_l = sqrtf((float)(sum_sq_l / (double)frame_count));
    float rms_r = sqrtf((float)(sum_sq_r / (double)frame_count));
    float gr_db = (engine->limiter.enabled && engine->limiter.min_block_gain < 0.999999f)
                      ? _tunner_linear_to_db(engine->limiter.min_block_gain)
                      : 0.0f;

    uint64_t seq = atomic_load_explicit(&engine->meters_seq, memory_order_relaxed);
    atomic_store_explicit(&engine->meters_seq, seq + 1u, memory_order_release);
    engine->meters.sequence = seq + 1u;

    engine->meters.processed_frames += (uint64_t)frame_count;
    engine->meters.callback_count += 1u;
    engine->meters.command_queue_dropped =
        atomic_load_explicit(&engine->dropped_commands, memory_order_relaxed);
    engine->meters.capture_overruns =
        atomic_load_explicit(&engine->capture_overruns, memory_order_relaxed);
    engine->meters.master_peak_l = master_peak_l;
    engine->meters.master_peak_r = master_peak_r;
    engine->meters.master_rms_l = rms_l;
    engine->meters.master_rms_r = rms_r;
    engine->meters.master_peak_db_l = _tunner_linear_to_db(master_peak_l);
    engine->meters.master_peak_db_r = _tunner_linear_to_db(master_peak_r);
    engine->meters.limiter_gain_reduction_db = gr_db;

    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        engine->meters.track_peak[t] = track_peaks[t];
    }
    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        engine->meters.bus_peak[b] = bus_peaks[b];
    }

    engine->meters.sequence = seq + 2u;
    atomic_store_explicit(&engine->meters_seq, seq + 2u, memory_order_release);
}

void tunner_engine_render_block(
    TunnerAudioEngine* engine,
    const float* capture_in,
    float* stereo_out,
    uint32_t frame_count
) {
    _tunner_render_internal(
        engine,
        capture_in,
        NULL,
        NULL,
        stereo_out,
        NULL,
        NULL,
        frame_count
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_render_block_planar(
    TunnerAudioEngine* engine,
    const float* cap_left,
    const float* cap_right,
    float* out_left,
    float* out_right,
    uint32_t frame_count
) {
    if (engine == NULL || out_left == NULL || out_right == NULL || frame_count == 0u) {
        return -1;
    }
    /* El hilo del dispositivo ya pinta este grafo: dos hilos a la vez corrompen
     * filtros, rampas y limitador. Mismo codigo que la exportacion offline. */
    if (tunner_engine_is_running(engine)) {
        return -4;
    }
    _tunner_render_internal(
        engine,
        NULL,
        cap_left,
        cap_right,
        NULL,
        out_left,
        out_right,
        frame_count
    );
    return 0;
}
