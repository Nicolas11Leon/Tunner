#ifndef TUNNER_AUDIO_ENGINE_INTERNAL_H
#define TUNNER_AUDIO_ENGINE_INTERNAL_H

#if defined(__APPLE__)
    #define MA_NO_RUNTIME_LINKING
#endif

#include "tunner_audio_engine.h"
#include "tunner_audio_engine_aec.h"
#include "tunner_binaural_panner.h"
#include "tunner_audio_engine_resampler.h"
#include "tunner_audio_engine_time_pitch.h"
#include "tunner_sequencer_internal.h"

#include <math.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#if defined(__has_include)
    #if __has_include("third_party/miniaudio.h")
        #define TUNNER_HAS_MINIAUDIO 1
        #if defined(TUNNER_MINIAUDIO_IMPL)
            #define MINIAUDIO_IMPLEMENTATION
        #endif
        #if defined(__GNUC__) || defined(__clang__)
            #pragma GCC diagnostic push
            #pragma GCC diagnostic ignored "-Wunused-but-set-variable"
            #pragma GCC diagnostic ignored "-Wunused-result"
        #endif
        #include "third_party/miniaudio.h"
        #if defined(__GNUC__) || defined(__clang__)
            #pragma GCC diagnostic pop
        #endif
    #else
        #define TUNNER_HAS_MINIAUDIO 0
    #endif
#else
    #define TUNNER_HAS_MINIAUDIO 0
#endif

#define TUNNER_PI_F 3.14159265358979323846f
#define TUNNER_TWO_PI_F 6.28318530717958647692f
#define TUNNER_CMD_QUEUE_MASK (TUNNER_ENGINE_CMD_QUEUE_CAPACITY - 1u)
#define TUNNER_PCM_RING_MASK (TUNNER_ENGINE_PCM_RING_FRAMES - 1u)
#define TUNNER_MASTER_RING_MASK (TUNNER_ENGINE_MASTER_RING_FRAMES - 1u)
#define TUNNER_MAX_GAIN_DB 24.0f
#define TUNNER_MIN_DENOM 1e-12f
/* Pistas con delay, Beat FX, remuestreador y estirador: las cuatro primeras y
 * las de los platos A y B de la consola DJ (ADR 0365). */
#define TUNNER_ENGINE_LEADING_FX_TRACKS 4u
#define TUNNER_ENGINE_DECK_A_TRACK 7u
#define TUNNER_ENGINE_DECK_B_TRACK 8u

static inline int _tunner_track_has_dj_fx(uint32_t track_index) {
    return track_index < TUNNER_ENGINE_LEADING_FX_TRACKS ||
           track_index == TUNNER_ENGINE_DECK_A_TRACK ||
           track_index == TUNNER_ENGINE_DECK_B_TRACK;
}
/* 5 ms = 240 frames at 48 kHz; see DSP-04 specification. */
#define TUNNER_DEZIPPER_MS 5.0f

typedef struct TunnerRamp {
    float current;
    float target;
    float step;
    uint32_t remaining;
} TunnerRamp;

typedef struct TunnerPanRamp {
    TunnerRamp angle_ramp;
    float cached_l;
    float cached_r;
} TunnerPanRamp;

typedef struct TunnerBusPanRamp {
    TunnerRamp pan_ramp;
    float cached_l;
    float cached_r;
} TunnerBusPanRamp;

typedef struct TunnerPcmRing {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    float left[TUNNER_ENGINE_PCM_RING_FRAMES];
    float right[TUNNER_ENGINE_PCM_RING_FRAMES];
} TunnerPcmRing;

typedef struct TunnerFileStream TunnerFileStream;

typedef struct TunnerMasterPcmRing {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    float left[TUNNER_ENGINE_MASTER_RING_FRAMES];
    float right[TUNNER_ENGINE_MASTER_RING_FRAMES];
} TunnerMasterPcmRing;

typedef struct TunnerTrack {
    atomic_uint_least32_t active;
    atomic_uint_least32_t source_type;
    int32_t route_bus;
    uint32_t mute;
    uint32_t paused;
    uint32_t solo;
    atomic_uint_least32_t loop_enabled;
    atomic_uint_least32_t rt_quiesce_count;
    atomic_uint_least32_t rt_in_flight;
    uint32_t key_lock;
    float tempo_ratio;
    float pitch_semitones;
    TunnerRamp gain_ramp;
    TunnerRamp audible_ramp;
    TunnerRamp route_ramp[TUNNER_ENGINE_MAX_BUSES];
    TunnerPanRamp pan_ramp;
    TunnerRamp send_ramp[TUNNER_ENGINE_MAX_BUSES];
    TunnerDjDeckEq eq;
    TunnerBipolarFilter filter;
    TunnerBinauralPanner binaural_panner;
    TunnerStereoDelay* delay;
    TunnerDjBeatFx* beat_fx;
    TunnerSincResampler* sinc;
    TunnerWsolaStretcher* wsola;
    TunnerTimePitch time_pitch;
    float* deck_buf_l;
    float* deck_buf_r;
    uint32_t deck_buf_frames;
    uint32_t deck_play_pos;
    float sine_freq_hz;
    float sine_amp;
    double sine_phase;
    TunnerTrackPullCallback pull_cb;
    void* pull_user_data;
    void (*pull_on_detach)(void* user_data);
    atomic_uint pull_enabled;
    atomic_uint pull_in_flight;
    TunnerPcmRing pcm_ring;
    TunnerFileStream* file_stream;
    atomic_uint file_stream_state;
    atomic_uint file_stream_ready;
    atomic_uint file_stream_requested_generation;
    atomic_uint file_stream_published_generation;
    atomic_uint_least32_t file_stream_flush_write_idx;
    atomic_uint file_stream_paused;
    uint32_t file_stream_consumed_generation;
    atomic_uint_fast64_t file_stream_seek_frame;
    atomic_uint file_stream_loop_enabled;
    atomic_uint loop_region_enabled;
    atomic_uint_fast64_t loop_region_start;
    atomic_uint_fast64_t loop_region_end;
    uint32_t sidechain_enabled;
    uint32_t sidechain_key_track;
    float sidechain_threshold_db;
    float sidechain_threshold_linear;
    float sidechain_ratio_exponent;
    float sidechain_attack_ms;
    float sidechain_release_ms;
    float sidechain_attack_coeff;
    float sidechain_release_coeff;
    float sidechain_envelope;
    float block_left[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
    float block_right[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
} TunnerTrack;

typedef struct TunnerBus {
    uint32_t active;
    uint32_t mute;
    uint32_t solo;
    TunnerRamp gain_ramp;
    TunnerRamp audible_ramp;
    TunnerBusPanRamp pan_ramp;
    TunnerFreeverb* reverb;
    float buf_l[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
    float buf_r[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
} TunnerBus;

#define TUNNER_LIMITER_BANDS 3u
#define TUNNER_LIMITER_CROSSOVER_LOW_HZ (250.0)
#define TUNNER_LIMITER_CROSSOVER_HIGH_HZ (2500.0)

typedef struct TunnerBiquadD {
    double b0;
    double b1;
    double b2;
    double a1;
    double a2;
    double z1_l;
    double z2_l;
    double z1_r;
    double z2_r;
} TunnerBiquadD;

typedef struct TunnerLimiterCrossover {
    TunnerBiquadD lp1_a;
    TunnerBiquadD lp1_b;
    TunnerBiquadD hp1_a;
    TunnerBiquadD hp1_b;
    TunnerBiquadD lp2_a;
    TunnerBiquadD lp2_b;
    TunnerBiquadD hp2_a;
    TunnerBiquadD hp2_b;
    TunnerBiquadD ap2_low;
} TunnerLimiterCrossover;

typedef struct TunnerLimiterBand {
    uint32_t write_pos;
    float envelope_gain;
    float window_max;
    float left_buf[TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD];
    float right_buf[TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD];
    float peak_buf[TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD];
} TunnerLimiterBand;

typedef struct TunnerMasterLimiter {
    uint32_t enabled;
    uint32_t multiband_enabled;
    uint32_t lookahead_samples;
    uint32_t write_pos;
    uint32_t sample_rate;
    uint32_t guard_correction_count;
    float threshold_db;
    float ceiling_linear;
    float release_ms;
    float attack_coeff;
    float release_coeff;
    float envelope_gain;
    float window_max;
    float min_block_gain;
    float left_buf[TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD];
    float right_buf[TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD];
    float peak_buf[TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD];
    TunnerLimiterCrossover crossover;
    TunnerLimiterBand bands[TUNNER_LIMITER_BANDS];
} TunnerMasterLimiter;

typedef struct TunnerCommandQueue {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    TunnerEngineCommand slots[TUNNER_ENGINE_CMD_QUEUE_CAPACITY];
} TunnerCommandQueue;

typedef struct TunnerPolyNoteVoice {
    uint8_t active;
    uint8_t stage; /* 0=idle, 1=attack, 2=decay, 3=sustain, 4=release */
    uint32_t remaining_sustain_samples;
    uint64_t age_samples;
    double phase;
    double phase_inc;
    float env;
    float attack_step;
    float decay_step;
    float sustain_level;
    float release_step;
    float gain;
} TunnerPolyNoteVoice;

typedef enum TunnerClipState {
    TUNNER_CLIP_FREE = 0,
    TUNNER_CLIP_READY = 1,
    TUNNER_CLIP_PLAYING = 2,
    TUNNER_CLIP_STOPPING = 3,
    TUNNER_CLIP_FINISHED = 4
} TunnerClipState;

typedef struct TunnerPcmClipSlot {
    atomic_uint_least32_t state;
    atomic_uint_least32_t paused;
    atomic_uint_least32_t seek_pending;
    atomic_uint_least32_t seek_frame;
    atomic_uint_least32_t gain_bits;
    atomic_uint_least32_t rate_bits;
    uint32_t track_index;
    uint32_t category;
    uint32_t loop;
    uint32_t frame_count;
    uint32_t source_sample_rate;
    double playhead_pos;
    float fade_env;
    float fade_step;
    TunnerRamp gain_ramp;
    float* left;
    float* right;
} TunnerPcmClipSlot;



typedef struct TunnerMasterDynamics {
    uint32_t bypassed;
    float threshold_db;
    float ratio;
    float attack_ms;
    float release_ms;
    float alpha_attack;
    float alpha_release;
    float envelope;
    float current_gr_db;
    uint32_t sample_rate;
} TunnerMasterDynamics;

struct TunnerAudioEngine {
    uint32_t sample_rate;
    uint32_t block_size;
    atomic_int is_running;
    atomic_uint_least64_t dropped_commands;
    atomic_uint_least64_t capture_overruns;
    atomic_uint_least64_t meters_seq;
    atomic_uint latency_info_seq;
    atomic_uint latency_configured_sample_rate;
    atomic_uint latency_configured_block_frames;
    atomic_uint latency_playback_sample_rate;
    atomic_uint latency_playback_period_frames;
    atomic_uint latency_playback_available;

    TunnerCommandQueue cmd_queue;
    TunnerTrack tracks[TUNNER_ENGINE_MAX_TRACKS];
    TunnerBus buses[TUNNER_ENGINE_MAX_BUSES];
    TunnerPcmRing capture_ring;
    atomic_int aec_enabled;
    atomic_int aec_reset_requested;
    TunnerEngineAecState aec_state;
    atomic_int master_capture_enabled;
    TunnerMasterPcmRing master_capture_ring;
    TunnerPolyNoteVoice poly_voices[TUNNER_ENGINE_MAX_POLY_VOICES];
    TunnerPcmClipSlot clip_slots[TUNNER_ENGINE_MAX_CLIP_SLOTS];
    TunnerClipResampler* clip_resampler;

    /* Bit 31 enables Split-Cue; lower bits select pre-fader tracks. */
    atomic_uint split_cue_config;
    uint32_t split_cue_was_enabled;
    float split_cue_block[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
    float split_cue_delay[TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD];

    uint32_t master_mute;
    uint32_t master_mono;
    TunnerRamp master_gain_ramp;
    TunnerRamp master_audible_ramp;
    TunnerMasterLimiter limiter;
    TunnerDjDeckEq master_eq;
    TunnerMasterDynamics master_comp;

    float scratch_track_l[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
    float scratch_track_r[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
    float scratch_raw_l[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u];
    float scratch_raw_r[TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u];
    float scratch_master_l[TUNNER_ENGINE_MAX_BLOCK_FRAMES];
    float scratch_master_r[TUNNER_ENGINE_MAX_BLOCK_FRAMES];

    TunnerEngineMeters meters;
    TunnerSequencer sequencer;
    TunnerSeqGainState sequencer_gain_state;
    float dezipper_ms;

#if TUNNER_HAS_MINIAUDIO
    ma_device device;
    int device_initialized;
    int device_has_capture;
    int duplex_requested;
    char selected_output_device_id[256];
    char selected_input_device_id[256];
    char selected_cue_output_device_id[256];
#endif
};

static inline void _tunner_latency_info_publish(
    TunnerAudioEngine* engine,
    uint32_t configured_sample_rate,
    uint32_t configured_block_frames,
    uint32_t playback_sample_rate,
    uint32_t playback_period_frames,
    uint32_t playback_available
) {
    atomic_fetch_add_explicit(&engine->latency_info_seq, 1u, memory_order_acq_rel);
    atomic_store_explicit(
        &engine->latency_configured_sample_rate, configured_sample_rate,
        memory_order_relaxed
    );
    atomic_store_explicit(
        &engine->latency_configured_block_frames, configured_block_frames,
        memory_order_relaxed
    );
    atomic_store_explicit(
        &engine->latency_playback_sample_rate, playback_sample_rate,
        memory_order_relaxed
    );
    atomic_store_explicit(
        &engine->latency_playback_period_frames, playback_period_frames,
        memory_order_relaxed
    );
    atomic_store_explicit(
        &engine->latency_playback_available, playback_available,
        memory_order_relaxed
    );
    atomic_fetch_add_explicit(&engine->latency_info_seq, 1u, memory_order_release);
}

static inline void _tunner_sidechain_update_coefficients(
    TunnerTrack* track,
    uint32_t sample_rate
) {
    if (sample_rate == 0u) return;
    track->sidechain_attack_coeff = expf(
        -1.0f / (track->sidechain_attack_ms * 0.001f * (float)sample_rate)
    );
    track->sidechain_release_coeff = expf(
        -1.0f / (track->sidechain_release_ms * 0.001f * (float)sample_rate)
    );
}

static inline float _tunner_sidechain_gain_next(
    TunnerTrack* target,
    float key_left,
    float key_right
) {
    if (!target->sidechain_enabled && target->sidechain_envelope <= 1e-6f) {
        return 1.0f;
    }

    float detector = target->sidechain_enabled
        ? fmaxf(fabsf(key_left), fabsf(key_right))
        : 0.0f;
    float coefficient = detector > target->sidechain_envelope
        ? target->sidechain_attack_coeff
        : target->sidechain_release_coeff;
    target->sidechain_envelope = coefficient * target->sidechain_envelope +
        (1.0f - coefficient) * detector;

    if (!target->sidechain_enabled && target->sidechain_envelope <= 1e-6f) {
        target->sidechain_envelope = 0.0f;
        target->sidechain_key_track = UINT32_MAX;
        return 1.0f;
    }
    if (target->sidechain_envelope <= target->sidechain_threshold_linear ||
        target->sidechain_ratio_exponent <= 0.0f) {
        return 1.0f;
    }
    return powf(
        target->sidechain_threshold_linear / target->sidechain_envelope,
        target->sidechain_ratio_exponent
    );
}

static inline float _tunner_clamp_f(float v, float lo, float hi) {
    if (!isfinite(v)) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static inline float _tunner_db_to_linear(float db) {
    if (!isfinite(db) || db <= TUNNER_ENGINE_SILENCE_DB) {
        return 0.0f;
    }
    if (db > TUNNER_MAX_GAIN_DB) {
        db = TUNNER_MAX_GAIN_DB;
    }
    return powf(10.0f, db * 0.05f);
}

static inline float _tunner_linear_to_db(float linear) {
    if (!isfinite(linear) || linear <= 1e-6f) {
        return -120.0f;
    }
    return 20.0f * log10f(linear);
}

static inline void _tunner_master_dynamics_process_sample(TunnerMasterDynamics* comp, float* l, float* r) {
    if (comp->bypassed) {
        comp->current_gr_db = 0.0f;
        return;
    }
    float peak = fmaxf(fabsf(*l), fabsf(*r));
    if (peak > comp->envelope) {
        comp->envelope = comp->alpha_attack * comp->envelope + (1.0f - comp->alpha_attack) * peak;
    } else {
        comp->envelope = comp->alpha_release * comp->envelope + (1.0f - comp->alpha_release) * peak;
    }

    float env_db = _tunner_linear_to_db(comp->envelope);
    if (env_db > comp->threshold_db && comp->ratio > 1.0f) {
        float overshoot = env_db - comp->threshold_db;
        float compressed = overshoot / comp->ratio;
        comp->current_gr_db = compressed - overshoot;
    } else {
        comp->current_gr_db = 0.0f;
    }

    float comp_gain = _tunner_db_to_linear(comp->current_gr_db);
    *l *= comp_gain;
    *r *= comp_gain;
}

static inline float _tunner_ramp_next(TunnerRamp* r) {
    if (r->remaining > 0u) {
        r->current += r->step;
        r->remaining--;
        if (r->remaining == 0u) {
            r->current = r->target;
        }
    }
    return r->current;
}

static inline void _tunner_track_pan_next(
    TunnerPanRamp* p,
    float* out_l,
    float* out_r
) {
    if (p->angle_ramp.remaining > 0u) {
        float theta = _tunner_ramp_next(&p->angle_ramp);
        p->cached_l = cosf(theta);
        p->cached_r = sinf(theta);
    }
    *out_l = p->cached_l;
    *out_r = p->cached_r;
}

static inline void _tunner_bus_pan_eval(float pan, float* out_l, float* out_r) {
    float p = _tunner_clamp_f(pan, -1.0f, 1.0f);
    if (p < 0.0f) {
        *out_l = 1.0f;
        *out_r = cosf((-p) * (TUNNER_PI_F * 0.5f));
    } else if (p > 0.0f) {
        *out_l = cosf(p * (TUNNER_PI_F * 0.5f));
        *out_r = 1.0f;
    } else {
        *out_l = 1.0f;
        *out_r = 1.0f;
    }
}

static inline void _tunner_bus_pan_next(
    TunnerBusPanRamp* p,
    float* out_l,
    float* out_r
) {
    if (p->pan_ramp.remaining > 0u) {
        float pan = _tunner_ramp_next(&p->pan_ramp);
        _tunner_bus_pan_eval(pan, &p->cached_l, &p->cached_r);
    }
    *out_l = p->cached_l;
    *out_r = p->cached_r;
}

TUNNER_ENGINE_INTERNAL uint32_t _tunner_float_to_bits(float v);
TUNNER_ENGINE_INTERNAL float _tunner_bits_to_float(uint32_t bits);
TUNNER_ENGINE_INTERNAL void _tunner_poly_trigger_note(
    TunnerAudioEngine* engine,
    float frequency_hz,
    uint32_t duration_ms,
    float gain
);
TUNNER_ENGINE_INTERNAL void _tunner_poly_stop_all(TunnerAudioEngine* engine);
TUNNER_ENGINE_INTERNAL void _tunner_pull_poly_synth(
    TunnerAudioEngine* engine,
    float* out_l,
    float* out_r,
    uint32_t frames
);
TUNNER_ENGINE_INTERNAL void _tunner_pull_pcm_clips(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    float* out_l,
    float* out_r,
    uint32_t frames
);


TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_init(TunnerMasterDynamics* comp, uint32_t sample_rate);
TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_set_threshold(TunnerMasterDynamics* comp, float db);
TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_set_ratio(TunnerMasterDynamics* comp, float ratio);
TUNNER_ENGINE_INTERNAL void _tunner_master_dynamics_set_bypass(TunnerMasterDynamics* comp, uint32_t bypassed);

TUNNER_ENGINE_INTERNAL void _tunner_ramp_init(TunnerRamp* r, float value);
TUNNER_ENGINE_INTERNAL void _tunner_ramp_set(
    TunnerRamp* r,
    float target,
    float ramp_ms,
    uint32_t sample_rate
);

TUNNER_ENGINE_INTERNAL void _tunner_track_pan_init(TunnerPanRamp* p, float pan);
TUNNER_ENGINE_INTERNAL void _tunner_track_pan_set(
    TunnerPanRamp* p,
    float pan,
    float ramp_ms,
    uint32_t sample_rate
);


TUNNER_ENGINE_INTERNAL void _tunner_bus_pan_init(TunnerBusPanRamp* p, float pan);
TUNNER_ENGINE_INTERNAL void _tunner_bus_pan_set(
    TunnerBusPanRamp* p,
    float pan,
    float ramp_ms,
    uint32_t sample_rate
);

TUNNER_ENGINE_INTERNAL void _tunner_limiter_configure(
    TunnerMasterLimiter* lim,
    uint32_t enabled,
    float threshold_db,
    float release_ms,
    uint32_t sample_rate
);
TUNNER_ENGINE_INTERNAL void _tunner_limiter_init(TunnerMasterLimiter* lim, uint32_t sample_rate);
TUNNER_ENGINE_INTERNAL void _tunner_limiter_set_multiband(
    TunnerMasterLimiter* lim,
    uint32_t enabled,
    uint32_t sample_rate
);
TUNNER_ENGINE_INTERNAL void _tunner_apply_command(
    TunnerAudioEngine* engine,
    const TunnerEngineCommand* cmd
);
TUNNER_ENGINE_INTERNAL int _tunner_command_lacks_fx(
    const TunnerAudioEngine* engine,
    const TunnerEngineCommand* cmd
);
TUNNER_ENGINE_INTERNAL void _tunner_drain_commands(TunnerAudioEngine* engine);
TUNNER_ENGINE_INTERNAL int _tunner_pcm_ring_sync_generation(TunnerTrack* track);
TUNNER_ENGINE_INTERNAL void _tunner_pull_track_source(
    TunnerAudioEngine* engine,
    TunnerTrack* track,
    const float* capture_in,
    const float* cap_l,
    const float* cap_r,
    float* out_l,
    float* out_r,
    uint32_t frames
);
TUNNER_ENGINE_INTERNAL void _tunner_process_chunk(
    TunnerAudioEngine* engine,
    const float* capture_in,
    const float* cap_l,
    const float* cap_r,
    float* stereo_out,
    float* out_l_planar,
    float* out_r_planar,
    uint32_t frames,
    float* track_peaks,
    float* bus_peaks,
    float* master_peak_l,
    float* master_peak_r,
    double* sum_sq_l,
    double* sum_sq_r
);
TUNNER_ENGINE_INTERNAL void _tunner_ensure_context(void);
TUNNER_ENGINE_INTERNAL void _tunner_reclaim_finished_clips(TunnerAudioEngine* engine);
TUNNER_ENGINE_INTERNAL void _tunner_request_stop_slot(TunnerPcmClipSlot* slot);
TUNNER_ENGINE_INTERNAL int32_t _tunner_engine_stop_file_stream(TunnerAudioEngine* engine, uint32_t track_index);
typedef void (*TunnerTrackPullDetachCallback)(void* user_data);
TUNNER_ENGINE_INTERNAL int32_t _tunner_engine_set_track_pull_callback_ex(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback callback,
    void* user_data,
    TunnerTrackPullDetachCallback on_detach
);
TUNNER_ENGINE_INTERNAL int32_t _tunner_engine_detach_track_pull_callback_if_match(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback expected_callback,
    void* expected_user_data
);
TUNNER_ENGINE_INTERNAL void _tunner_render_internal(
    TunnerAudioEngine* engine,
    const float* capture_in,
    const float* cap_left,
    const float* cap_right,
    float* stereo_out,
    float* out_left,
    float* out_right,
    uint32_t frame_count
);
#if TUNNER_HAS_MINIAUDIO
TUNNER_ENGINE_INTERNAL ma_device_id* _tunner_resolve_capture_device(
    TunnerAudioEngine* engine,
    ma_device_id* device_id_out
);
TUNNER_ENGINE_INTERNAL void _tunner_ma_duplex_callback(
    ma_device* pDevice,
    void* pOutput,
    const void* pInput,
    ma_uint32 frameCount
);
extern TUNNER_ENGINE_INTERNAL ma_context g_tunner_ma_context;
extern TUNNER_ENGINE_INTERNAL int g_tunner_ma_context_initialized;
#endif

#endif
