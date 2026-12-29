#include "tunner_audio_engine_internal.h"

TUNNER_ENGINE_INTERNAL void _tunner_apply_command(
    TunnerAudioEngine* engine,
    const TunnerEngineCommand* cmd
) {
    uint32_t sr = engine->sample_rate;
    switch (cmd->type) {
        case TUNNER_CMD_SET_DEZIPPER_MS:
            if (isfinite(cmd->value_f1) && cmd->value_f1 >= 1.0f && cmd->value_f1 <= 100.0f) {
                engine->dezipper_ms = cmd->value_f1;
                engine->sequencer_gain_state.ramp_ms = cmd->value_f1;
            }
            break;
        case TUNNER_CMD_SET_TRACK_GAIN_DB:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                _tunner_ramp_set(
                    &t->gain_ramp,
                    _tunner_db_to_linear(cmd->value_f1),
                    (!isfinite(cmd->value_f2) || cmd->value_f2 < engine->dezipper_ms) ? engine->dezipper_ms : cmd->value_f2,
                    sr
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_PAN:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                _tunner_track_pan_set(&t->pan_ramp, cmd->value_f1, cmd->value_f2, sr);
            }
            break;
        case TUNNER_CMD_SET_TRACK_BINAURAL_PANNER:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                tunner_binaural_panner_set(
                    &t->binaural_panner,
                    cmd->value_u1,
                    cmd->value_f1,
                    cmd->value_f2,
                    engine->sample_rate
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_SIDECHAIN_ROUTE:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS && cmd->value_u1 <= 1u) {
                TunnerTrack* target = &engine->tracks[cmd->target_id];
                if (cmd->value_u1 == 0u) {
                    target->sidechain_enabled = 0u;
                } else if (cmd->aux_id < TUNNER_ENGINE_MAX_TRACKS &&
                    cmd->aux_id != cmd->target_id) {
                    atomic_store_explicit(&target->active, 1u, memory_order_relaxed);
                    target->sidechain_key_track = cmd->aux_id;
                    target->sidechain_enabled = 1u;
                }
            }
            break;
        case TUNNER_CMD_SET_TRACK_SIDECHAIN_DYNAMICS:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS &&
                isfinite(cmd->value_f1) && isfinite(cmd->value_f2) &&
                cmd->value_f1 >= TUNNER_ENGINE_SIDECHAIN_MIN_THRESHOLD_DB &&
                cmd->value_f1 <= TUNNER_ENGINE_SIDECHAIN_MAX_THRESHOLD_DB &&
                cmd->value_f2 >= TUNNER_ENGINE_SIDECHAIN_MIN_RATIO &&
                cmd->value_f2 <= TUNNER_ENGINE_SIDECHAIN_MAX_RATIO) {
                TunnerTrack* target = &engine->tracks[cmd->target_id];
                target->sidechain_threshold_db = cmd->value_f1;
                target->sidechain_threshold_linear = powf(10.0f, cmd->value_f1 * 0.05f);
                target->sidechain_ratio_exponent = 1.0f - 1.0f / cmd->value_f2;
            }
            break;
        case TUNNER_CMD_SET_TRACK_SIDECHAIN_TIMES:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS &&
                isfinite(cmd->value_f1) && isfinite(cmd->value_f2) &&
                cmd->value_f1 >= TUNNER_ENGINE_SIDECHAIN_MIN_ATTACK_MS &&
                cmd->value_f1 <= TUNNER_ENGINE_SIDECHAIN_MAX_ATTACK_MS &&
                cmd->value_f2 >= TUNNER_ENGINE_SIDECHAIN_MIN_RELEASE_MS &&
                cmd->value_f2 <= TUNNER_ENGINE_SIDECHAIN_MAX_RELEASE_MS) {
                TunnerTrack* target = &engine->tracks[cmd->target_id];
                target->sidechain_attack_ms = cmd->value_f1;
                target->sidechain_release_ms = cmd->value_f2;
                _tunner_sidechain_update_coefficients(target, sr);
            }
            break;
        case TUNNER_CMD_SET_TRACK_MUTE:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                engine->tracks[cmd->target_id].mute = cmd->value_u1 ? 1u : 0u;
            }
            break;
        case TUNNER_CMD_SET_TRACK_PAUSED:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                uint32_t paused = cmd->value_u1 ? 1u : 0u;
                t->paused = paused;
                atomic_store_explicit(&t->file_stream_paused, paused, memory_order_release);
                if (t->source_type == TUNNER_SOURCE_PCM_RING &&
                    atomic_load_explicit(&t->file_stream_ready, memory_order_acquire) != 0u) {
                    uint32_t cur_state = atomic_load_explicit(
                        &t->file_stream_state, memory_order_acquire
                    );
                    if (paused && cur_state == TUNNER_FILE_STREAM_RUNNING) {
                        (void)atomic_compare_exchange_strong_explicit(
                            &t->file_stream_state,
                            &cur_state,
                            TUNNER_FILE_STREAM_PAUSED,
                            memory_order_acq_rel,
                            memory_order_acquire
                        );
                    } else if (!paused && cur_state == TUNNER_FILE_STREAM_PAUSED) {
                        (void)atomic_compare_exchange_strong_explicit(
                            &t->file_stream_state,
                            &cur_state,
                            TUNNER_FILE_STREAM_RUNNING,
                            memory_order_acq_rel,
                            memory_order_acquire
                        );
                    }
                }
            }
            break;
        case TUNNER_CMD_SET_TRACK_SOLO:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                engine->tracks[cmd->target_id].solo = cmd->value_u1 ? 1u : 0u;
            }
            break;
        case TUNNER_CMD_SET_TRACK_ROUTE_BUS:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                int32_t bus_idx = (int32_t)cmd->aux_id;
                if (cmd->value_u1 == 0xFFFFFFFFu) {
                    bus_idx = -1;
                } else if (bus_idx >= TUNNER_ENGINE_MAX_BUSES) {
                    bus_idx = TUNNER_ENGINE_MAX_BUSES - 1;
                }
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                t->route_bus = bus_idx;
                if (bus_idx >= 0) engine->buses[bus_idx].active = 1u;
                for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
                    float target = (bus_idx == (int32_t)b) ? 1.0f : 0.0f;
                    if (target != t->route_ramp[b].target) {
                        _tunner_ramp_set(&t->route_ramp[b], target, engine->dezipper_ms, sr);
                    }
                }
            }
            break;
        case TUNNER_CMD_SET_TRACK_SEND_DB:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS &&
                cmd->aux_id < TUNNER_ENGINE_MAX_BUSES) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                _tunner_ramp_set(
                    &t->send_ramp[cmd->aux_id],
                    _tunner_db_to_linear(cmd->value_f1),
                    (!isfinite(cmd->value_f2) || cmd->value_f2 < engine->dezipper_ms) ? engine->dezipper_ms : cmd->value_f2,
                    sr
                );
                engine->buses[cmd->aux_id].active = 1u;
            }
            break;
        case TUNNER_CMD_SET_TRACK_SOURCE_SINE:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                t->sine_freq_hz = _tunner_clamp_f(cmd->value_f1, 1.0f, 20000.0f);
                t->sine_amp = _tunner_clamp_f(cmd->value_f2, 0.0f, 4.0f);
                atomic_store_explicit(
                    &t->source_type,
                    cmd->value_u1 ? TUNNER_SOURCE_SINE : TUNNER_SOURCE_NONE,
                    memory_order_relaxed
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_SOURCE:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS &&
                cmd->value_u1 <= TUNNER_SOURCE_TIMELINE_CLIP) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                if (cmd->value_u1 == TUNNER_SOURCE_PCM_RING) {
                    /* The file producer waits for ready before touching these indices. */
                    atomic_store_explicit(&t->pcm_ring.read_idx, 0u, memory_order_relaxed);
                    atomic_store_explicit(&t->pcm_ring.write_idx, 0u, memory_order_relaxed);
                    atomic_store_explicit(
                        &t->file_stream_flush_write_idx, 0u, memory_order_relaxed
                    );
                    t->file_stream_consumed_generation = 0u;
                    atomic_store_explicit(
                        &t->file_stream_paused, t->paused ? 1u : 0u, memory_order_release
                    );
                    if (t->paused != 0u) {
                        uint32_t expected = TUNNER_FILE_STREAM_RUNNING;
                        (void)atomic_compare_exchange_strong_explicit(
                            &t->file_stream_state,
                            &expected,
                            TUNNER_FILE_STREAM_PAUSED,
                            memory_order_acq_rel,
                            memory_order_acquire
                        );
                    }
                    atomic_store_explicit(&t->file_stream_ready, 1u, memory_order_release);
                } else if (cmd->value_u1 == TUNNER_SOURCE_NONE) {
                    atomic_store_explicit(&t->file_stream_ready, 0u, memory_order_release);
                    if (atomic_load_explicit(&t->file_stream_state, memory_order_acquire) ==
                        TUNNER_FILE_STREAM_STOPPED) {
                        atomic_store_explicit(&t->pcm_ring.read_idx, 0u, memory_order_relaxed);
                        atomic_store_explicit(&t->pcm_ring.write_idx, 0u, memory_order_relaxed);
                        atomic_store_explicit(
                            &t->file_stream_flush_write_idx, 0u, memory_order_relaxed
                        );
                        t->file_stream_consumed_generation = 0u;
                    }
                }
                _tunner_time_pitch_reset(t);
                atomic_store_explicit(&t->source_type, cmd->value_u1, memory_order_relaxed);
                atomic_store_explicit(
                    &t->active,
                    (cmd->value_u1 != TUNNER_SOURCE_NONE) ? 1u : 0u,
                    memory_order_relaxed
                );
            }
            break;
        case TUNNER_CMD_SET_BUS_GAIN_DB:
            if (cmd->target_id < TUNNER_ENGINE_MAX_BUSES) {
                TunnerBus* b = &engine->buses[cmd->target_id];
                b->active = 1u;
                _tunner_ramp_set(
                    &b->gain_ramp,
                    _tunner_db_to_linear(cmd->value_f1),
                    (!isfinite(cmd->value_f2) || cmd->value_f2 < engine->dezipper_ms) ? engine->dezipper_ms : cmd->value_f2,
                    sr
                );
            }
            break;
        case TUNNER_CMD_SET_BUS_PAN:
            if (cmd->target_id < TUNNER_ENGINE_MAX_BUSES) {
                TunnerBus* b = &engine->buses[cmd->target_id];
                b->active = 1u;
                _tunner_bus_pan_set(&b->pan_ramp, cmd->value_f1, cmd->value_f2, sr);
            }
            break;
        case TUNNER_CMD_SET_BUS_MUTE:
            if (cmd->target_id < TUNNER_ENGINE_MAX_BUSES) {
                engine->buses[cmd->target_id].mute = cmd->value_u1 ? 1u : 0u;
            }
            break;
        case TUNNER_CMD_SET_BUS_SOLO:
            if (cmd->target_id < TUNNER_ENGINE_MAX_BUSES) {
                engine->buses[cmd->target_id].solo = cmd->value_u1 ? 1u : 0u;
            }
            break;
        case TUNNER_CMD_SET_MASTER_GAIN_DB:
            _tunner_ramp_set(
                &engine->master_gain_ramp,
                _tunner_db_to_linear(cmd->value_f1),
                (!isfinite(cmd->value_f2) || cmd->value_f2 < engine->dezipper_ms) ? engine->dezipper_ms : cmd->value_f2,
                sr
            );
            break;
        case TUNNER_CMD_SET_MASTER_MUTE:
            engine->master_mute = cmd->value_u1 ? 1u : 0u;
            break;
        case TUNNER_CMD_SET_MASTER_LIMITER:
            _tunner_limiter_configure(
                &engine->limiter,
                cmd->value_u1,
                cmd->value_f1,
                cmd->value_f2,
                sr
            );
            break;
        case TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND:
            _tunner_limiter_set_multiband(
                &engine->limiter,
                cmd->value_u1,
                sr
            );
            break;
        case TUNNER_CMD_SET_MASTER_EQ_BAND:
            tunner_dj_eq_set_band(
                &engine->master_eq,
                cmd->aux_id,
                cmd->value_f1,
                cmd->value_u1,
                cmd->value_f2
            );
            break;
        case TUNNER_CMD_SET_MASTER_EQ_BYPASS:
            tunner_dj_eq_set_bypass(
                &engine->master_eq,
                cmd->value_u1,
                cmd->value_f1
            );
            break;
        case TUNNER_CMD_SET_MASTER_COMP_THRESHOLD:
            _tunner_master_dynamics_set_threshold(&engine->master_comp, cmd->value_f1);
            break;
        case TUNNER_CMD_SET_MASTER_COMP_RATIO:
            _tunner_master_dynamics_set_ratio(&engine->master_comp, cmd->value_f1);
            break;
        case TUNNER_CMD_SET_MASTER_COMP_BYPASS:
            _tunner_master_dynamics_set_bypass(&engine->master_comp, cmd->value_u1);
            break;
        case TUNNER_CMD_SET_MASTER_MONO:
            engine->master_mono = cmd->value_u1 ? 1u : 0u;
            break;
        case TUNNER_CMD_SET_TRACK_EQ_BAND:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                tunner_dj_eq_set_band(
                    &t->eq,
                    cmd->aux_id,
                    cmd->value_f1,
                    cmd->value_u1,
                    cmd->value_f2
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_EQ_BYPASS:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                tunner_dj_eq_set_bypass(
                    &engine->tracks[cmd->target_id].eq,
                    cmd->value_u1,
                    cmd->value_f1
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_FILTER:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                tunner_bipolar_filter_set(
                    &t->filter,
                    cmd->value_f1,
                    cmd->value_u1,
                    cmd->value_f2
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_DELAY:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS &&
                engine->tracks[cmd->target_id].delay != NULL) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                tunner_stereo_delay_set(
                    t->delay,
                    cmd->value_u1,
                    cmd->aux_id,
                    cmd->value_f1,
                    cmd->value_f2,
                    TUNNER_FX_DEFAULT_BYPASS_RAMP_MS,
                    sr
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_BEAT_FX:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS &&
                engine->tracks[cmd->target_id].beat_fx != NULL) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                atomic_store_explicit(&t->active, 1u, memory_order_relaxed);
                tunner_dj_beat_fx_set(
                    t->beat_fx,
                    cmd->aux_id,
                    cmd->value_u1,
                    cmd->value_f1,
                    cmd->value_f2,
                    TUNNER_FX_DEFAULT_BYPASS_RAMP_MS
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_BEAT_FX_TIMING:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS &&
                engine->tracks[cmd->target_id].beat_fx != NULL) {
                tunner_dj_beat_fx_set_timing(
                    engine->tracks[cmd->target_id].beat_fx,
                    cmd->value_f1,
                    cmd->value_f2
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_TIME_PITCH:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                t->key_lock = cmd->value_u1 ? 1u : 0u;
                t->tempo_ratio = _tunner_clamp_f(cmd->value_f1, 0.5f, 2.0f);
                t->pitch_semitones = _tunner_clamp_f(cmd->value_f2, -12.0f, 12.0f);
            }
            break;
        case TUNNER_CMD_SET_TRACK_LOOP:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                atomic_store_explicit(
                    &engine->tracks[cmd->target_id].loop_enabled,
                    cmd->value_u1 ? 1u : 0u,
                    memory_order_release
                );
            }
            break;
        case TUNNER_CMD_SET_BUS_REVERB:
            if (cmd->target_id < TUNNER_ENGINE_MAX_BUSES &&
                engine->buses[cmd->target_id].reverb != NULL) {
                TunnerBus* b = &engine->buses[cmd->target_id];
                b->active = 1u;
                tunner_freeverb_set_params(
                    b->reverb,
                    cmd->value_f1,
                    cmd->value_f2,
                    b->reverb->wet,
                    b->reverb->dry,
                    b->reverb->width,
                    cmd->value_u1 ? 0u : 1u,
                    TUNNER_FX_DEFAULT_BYPASS_RAMP_MS
                );
            }
            break;
        case TUNNER_CMD_SET_BUS_REVERB_MIX:
            if (cmd->target_id < TUNNER_ENGINE_MAX_BUSES &&
                engine->buses[cmd->target_id].reverb != NULL) {
                TunnerBus* b = &engine->buses[cmd->target_id];
                b->active = 1u;
                tunner_freeverb_set_params(
                    b->reverb,
                    b->reverb->room_size,
                    b->reverb->damping,
                    cmd->value_f1,
                    b->reverb->dry,
                    cmd->value_f2,
                    cmd->value_u1 ? 1u : 0u,
                    TUNNER_FX_DEFAULT_BYPASS_RAMP_MS
                );
            }
            break;
        case TUNNER_CMD_TRIGGER_NOTE:
            _tunner_poly_trigger_note(
                engine,
                cmd->value_f1,
                cmd->target_id,
                cmd->value_f2
            );
            break;
        case TUNNER_CMD_STOP_POLY_NOTES:
            _tunner_poly_stop_all(engine);
            break;
        case TUNNER_CMD_NOP:
        default:
            break;
    }
}

/* Los punteros de efectos no cambian despues de crear el motor: se pueden
 * mirar desde el hilo que encola. */
TUNNER_ENGINE_INTERNAL int _tunner_command_lacks_fx(
    const TunnerAudioEngine* engine,
    const TunnerEngineCommand* cmd
) {
    if (cmd->target_id >= TUNNER_ENGINE_MAX_TRACKS) return 0;
    const TunnerTrack* track = &engine->tracks[cmd->target_id];
    switch (cmd->type) {
        case TUNNER_CMD_SET_TRACK_DELAY:
            return track->delay == NULL;
        case TUNNER_CMD_SET_TRACK_BEAT_FX:
        case TUNNER_CMD_SET_TRACK_BEAT_FX_TIMING:
            return track->beat_fx == NULL;
        case TUNNER_CMD_SET_TRACK_TIME_PITCH:
            return track->sinc == NULL || track->wsola == NULL;
        default:
            return 0;
    }
}

TUNNER_ENGINE_INTERNAL void _tunner_drain_commands(TunnerAudioEngine* engine) {
    TunnerCommandQueue* q = &engine->cmd_queue;
    uint32_t r = atomic_load_explicit(&q->read_idx, memory_order_relaxed);
    uint32_t w = atomic_load_explicit(&q->write_idx, memory_order_acquire);
    while (r != w) {
        _tunner_apply_command(engine, &q->slots[r & TUNNER_CMD_QUEUE_MASK]);
        r++;
    }
    atomic_store_explicit(&q->read_idx, r, memory_order_release);
}

/* Advance read_idx to the producer-published flush watermark when a seek
 * generation completes. Returns 1 if the ring is synchronized with the latest
 * requested generation and safe to read, or 0 if a seek is still in flight.
 * Single-writer invariant: only the RT consumer updates ring->read_idx. */
TUNNER_ENGINE_INTERNAL int _tunner_pcm_ring_sync_generation(TunnerTrack* track) {
    TunnerPcmRing* ring = &track->pcm_ring;
    uint32_t req = atomic_load_explicit(
        &track->file_stream_requested_generation, memory_order_acquire
    );
    uint32_t pub = atomic_load_explicit(
        &track->file_stream_published_generation, memory_order_acquire
    );
    if (req != pub) {
        return 0;
    }
    if (pub != track->file_stream_consumed_generation) {
        uint32_t flush_w = atomic_load_explicit(
            &track->file_stream_flush_write_idx, memory_order_acquire
        );
        uint32_t req_after = atomic_load_explicit(
            &track->file_stream_requested_generation, memory_order_acquire
        );
        uint32_t pub_after = atomic_load_explicit(
            &track->file_stream_published_generation, memory_order_acquire
        );
        if (req_after != pub || pub_after != pub) {
            return 0;
        }
        uint32_t r = atomic_load_explicit(&ring->read_idx, memory_order_relaxed);
        uint32_t delta = flush_w - r;
        if (delta <= TUNNER_ENGINE_PCM_RING_FRAMES) {
            atomic_store_explicit(&ring->read_idx, flush_w, memory_order_release);
        }
        track->file_stream_consumed_generation = pub;
    }
    return 1;
}

TUNNER_ENGINE_INTERNAL void _tunner_pull_track_source(
    TunnerAudioEngine* engine,
    TunnerTrack* track,
    const float* capture_in,
    const float* cap_l,
    const float* cap_r,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    switch (atomic_load_explicit(&track->source_type, memory_order_relaxed)) {
        case TUNNER_SOURCE_SINE: {
            double phase = track->sine_phase;
            double inc = (double)TUNNER_TWO_PI_F * (double)track->sine_freq_hz /
                         (double)engine->sample_rate;
            float amp = track->sine_amp;
            for (uint32_t i = 0u; i < frames; i++) {
                float s = amp * sinf((float)phase);
                out_l[i] = s;
                out_r[i] = s;
                phase += inc;
                if (phase >= (double)TUNNER_TWO_PI_F) {
                    phase -= (double)TUNNER_TWO_PI_F;
                }
            }
            track->sine_phase = phase;
            break;
        }
        case TUNNER_SOURCE_PCM_RING: {
            TunnerPcmRing* ring = &track->pcm_ring;
            if (!_tunner_pcm_ring_sync_generation(track)) {
                memset(out_l, 0, frames * sizeof(float));
                memset(out_r, 0, frames * sizeof(float));
                break;
            }
            uint32_t r = atomic_load_explicit(&ring->read_idx, memory_order_relaxed);
            uint32_t w = atomic_load_explicit(&ring->write_idx, memory_order_acquire);
            uint32_t req_after = atomic_load_explicit(
                &track->file_stream_requested_generation, memory_order_acquire
            );
            if (req_after != track->file_stream_consumed_generation) {
                memset(out_l, 0, frames * sizeof(float));
                memset(out_r, 0, frames * sizeof(float));
                break;
            }
            uint32_t avail = w - r;
            if (avail > TUNNER_ENGINE_PCM_RING_FRAMES) {
                avail = 0u;
            }
            uint32_t to_read = (frames < avail) ? frames : avail;
            for (uint32_t i = 0u; i < to_read; i++) {
                uint32_t idx = (r + i) & TUNNER_PCM_RING_MASK;
                out_l[i] = ring->left[idx];
                out_r[i] = ring->right[idx];
            }
            for (uint32_t i = to_read; i < frames; i++) {
                out_l[i] = 0.0f;
                out_r[i] = 0.0f;
            }
            atomic_store_explicit(&ring->read_idx, r + to_read, memory_order_release);
            break;
        }
        case TUNNER_SOURCE_CAPTURE_INPUT: {
            if (capture_in != NULL) {
                for (uint32_t i = 0u; i < frames; i++) {
                    out_l[i] = capture_in[i * 2u];
                    out_r[i] = capture_in[i * 2u + 1u];
                }
            } else if (cap_l != NULL && cap_r != NULL) {
                memcpy(out_l, cap_l, frames * sizeof(float));
                memcpy(out_r, cap_r, frames * sizeof(float));
            } else {
                memset(out_l, 0, frames * sizeof(float));
                memset(out_r, 0, frames * sizeof(float));
            }
            break;
        }
        case TUNNER_SOURCE_CALLBACK: {
            atomic_store_explicit(&track->pull_in_flight, 1u, memory_order_seq_cst);
            if (atomic_load_explicit(&track->pull_enabled, memory_order_seq_cst) != 0u &&
                track->pull_cb != NULL) {
                track->pull_cb(
                    track->pull_user_data,
                    out_l,
                    out_r,
                    frames,
                    engine->sample_rate
                );
            } else {
                memset(out_l, 0, frames * sizeof(float));
                memset(out_r, 0, frames * sizeof(float));
            }
            atomic_store_explicit(&track->pull_in_flight, 0u, memory_order_release);
            break;
        }
        case TUNNER_SOURCE_METRONOME: {
            uint32_t safe_frames = frames <= TUNNER_SEQ_MAX_BLOCK_FRAMES
                ? frames
                : TUNNER_SEQ_MAX_BLOCK_FRAMES;
            memcpy(out_l, engine->sequencer.metronome_buf_l, safe_frames * sizeof(float));
            memcpy(out_r, engine->sequencer.metronome_buf_r, safe_frames * sizeof(float));
            if (safe_frames < frames) {
                memset(out_l + safe_frames, 0, (frames - safe_frames) * sizeof(float));
                memset(out_r + safe_frames, 0, (frames - safe_frames) * sizeof(float));
            }
            break;
        }
        case TUNNER_SOURCE_SEQUENCER: {
            uint32_t safe_frames = frames <= TUNNER_SEQ_MAX_BLOCK_FRAMES
                ? frames
                : TUNNER_SEQ_MAX_BLOCK_FRAMES;
            memcpy(out_l, engine->sequencer.score_buf_l, safe_frames * sizeof(float));
            memcpy(out_r, engine->sequencer.score_buf_r, safe_frames * sizeof(float));
            if (safe_frames < frames) {
                memset(out_l + safe_frames, 0, (frames - safe_frames) * sizeof(float));
                memset(out_r + safe_frames, 0, (frames - safe_frames) * sizeof(float));
            }
            break;
        }
        case TUNNER_SOURCE_DECK_BUFFER: {
            if (!track->paused &&
                track->deck_buf_l != NULL &&
                track->deck_buf_r != NULL &&
                track->deck_buf_frames > 0u) {
                uint32_t total = track->deck_buf_frames;
                uint32_t pos = track->deck_play_pos;
                const uint32_t region = atomic_load_explicit(&track->loop_region_enabled, memory_order_acquire);
                const uint64_t start = atomic_load_explicit(&track->loop_region_start, memory_order_relaxed);
                const uint64_t end = atomic_load_explicit(&track->loop_region_end, memory_order_relaxed);
                const int valid_region = region && start < end && end <= total;
                for (uint32_t i = 0u; i < frames; i++) {
                    if (valid_region && pos >= end) pos = (uint32_t)start;
                    if (pos < total) {
                        out_l[i] = track->deck_buf_l[pos];
                        out_r[i] = track->deck_buf_r[pos];
                        pos++;
                        if (pos >= total &&
                            atomic_load_explicit(&track->loop_enabled, memory_order_relaxed)) {
                            pos = 0u;
                        }
                    } else {
                        out_l[i] = 0.0f;
                        out_r[i] = 0.0f;
                    }
                }
                track->deck_play_pos = pos;
            } else {
                memset(out_l, 0, frames * sizeof(float));
                memset(out_r, 0, frames * sizeof(float));
            }
            break;
        }
        case TUNNER_SOURCE_SYNTH_POLY: {
            _tunner_pull_poly_synth(engine, out_l, out_r, frames);
            break;
        }
        case TUNNER_SOURCE_PCM_CLIPS:
        case TUNNER_SOURCE_DRONE_CLIP:
        case TUNNER_SOURCE_TIMELINE_CLIP: {
            uint32_t track_idx = (uint32_t)(track - engine->tracks);
            _tunner_pull_pcm_clips(engine, track_idx, out_l, out_r, frames);
            break;
        }
        case TUNNER_SOURCE_NONE:
        default:
            memset(out_l, 0, frames * sizeof(float));
            memset(out_r, 0, frames * sizeof(float));
            break;
    }
}
