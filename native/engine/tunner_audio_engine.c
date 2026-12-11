#if defined(__APPLE__)
    #define MA_NO_RUNTIME_LINKING
#endif

#include "tunner_audio_engine.h"

#include <math.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#if defined(__has_include)
    #if __has_include("third_party/miniaudio.h")
        #define TUNNER_HAS_MINIAUDIO 1
        #define MINIAUDIO_IMPLEMENTATION
        #include "third_party/miniaudio.h"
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
#define TUNNER_ENGINE_DJ_FX_TRACKS 4u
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

typedef struct TunnerMasterPcmRing {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    float left[TUNNER_ENGINE_MASTER_RING_FRAMES];
    float right[TUNNER_ENGINE_MASTER_RING_FRAMES];
} TunnerMasterPcmRing;

typedef struct TunnerTrack {
    uint32_t active;
    uint32_t source_type;
    int32_t route_bus;
    uint32_t mute;
    uint32_t paused;
    uint32_t solo;
    uint32_t loop_enabled;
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
    TunnerStereoDelay* delay;
    TunnerSincResampler* sinc;
    TunnerWsolaStretcher* wsola;
    float* deck_buf_l;
    float* deck_buf_r;
    uint32_t deck_buf_frames;
    uint32_t deck_play_pos;
    float sine_freq_hz;
    float sine_amp;
    double sine_phase;
    TunnerTrackPullCallback pull_cb;
    void* pull_user_data;
    TunnerPcmRing pcm_ring;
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

typedef struct TunnerMasterLimiter {
    uint32_t enabled;
    uint32_t lookahead_samples;
    uint32_t write_pos;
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

    TunnerCommandQueue cmd_queue;
    TunnerTrack tracks[TUNNER_ENGINE_MAX_TRACKS];
    TunnerBus buses[TUNNER_ENGINE_MAX_BUSES];
    TunnerPcmRing capture_ring;
    atomic_int master_capture_enabled;
    TunnerMasterPcmRing master_capture_ring;
    TunnerPolyNoteVoice poly_voices[TUNNER_ENGINE_MAX_POLY_VOICES];
    TunnerPcmClipSlot clip_slots[TUNNER_ENGINE_MAX_CLIP_SLOTS];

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

#if TUNNER_HAS_MINIAUDIO
    ma_device device;
    int device_initialized;
    char selected_output_device_id[256];
    char selected_cue_output_device_id[256];
#endif
};

static inline float _tunner_clamp_f(float v, float lo, float hi) {
    if (!isfinite(v)) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static inline uint32_t _tunner_float_to_bits(float v) {
    uint32_t bits = 0u;
    memcpy(&bits, &v, sizeof(uint32_t));
    return bits;
}

static inline float _tunner_bits_to_float(uint32_t bits) {
    float v = 0.0f;
    memcpy(&v, &bits, sizeof(float));
    return v;
}

static void _tunner_poly_trigger_note(
    TunnerAudioEngine* engine,
    float frequency_hz,
    uint32_t duration_ms,
    float gain
) {
    if (!isfinite(frequency_hz) || frequency_hz <= 20.0f || frequency_hz >= 20000.0f) {
        return;
    }
    float safe_gain = _tunner_clamp_f(gain, 0.0f, 1.0f);
    if (safe_gain <= 0.001f) {
        return;
    }

    int slot_idx = -1;
    for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
        if (!engine->poly_voices[v].active) {
            slot_idx = (int)v;
            break;
        }
    }
    if (slot_idx < 0) {
        /* Robo de voz: preferir voces en release o menor amplitud */
        float min_env = 1e9f;
        uint64_t max_age = 0ull;
        for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
            TunnerPolyNoteVoice* pv = &engine->poly_voices[v];
            if (pv->stage == 4u && pv->env < min_env) {
                min_env = pv->env;
                slot_idx = (int)v;
            }
        }
        if (slot_idx < 0) {
            slot_idx = 0;
            for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
                if (engine->poly_voices[v].age_samples >= max_age) {
                    max_age = engine->poly_voices[v].age_samples;
                    slot_idx = (int)v;
                }
            }
        }
    }

    uint32_t sr = (engine->sample_rate > 0u) ? engine->sample_rate : 48000u;
    uint32_t safe_dur_ms = (duration_ms < 20u) ? 20u : duration_ms;
    double dur_sec = (double)safe_dur_ms * 0.001;
    double atk_sec = (dur_sec * 0.15 < 0.015) ? (dur_sec * 0.15) : 0.015;
    double dec_sec = (dur_sec * 0.20 < 0.035) ? (dur_sec * 0.20) : 0.035;
    double rel_sec = (dur_sec * 0.20 < 0.025) ? (dur_sec * 0.20) : 0.025;
    if (atk_sec < 0.002) atk_sec = 0.002;
    if (rel_sec < 0.002) rel_sec = 0.002;

    uint32_t atk_samples = (uint32_t)lround(atk_sec * (double)sr);
    uint32_t dec_samples = (uint32_t)lround(dec_sec * (double)sr);
    uint32_t rel_samples = (uint32_t)lround(rel_sec * (double)sr);
    uint32_t total_samples = (uint32_t)lround(dur_sec * (double)sr);
    if (atk_samples < 1u) atk_samples = 1u;
    if (dec_samples < 1u) dec_samples = 1u;
    if (rel_samples < 1u) rel_samples = 1u;

    uint32_t hold_samples = 0u;
    if (total_samples > atk_samples + dec_samples + rel_samples) {
        hold_samples = total_samples - atk_samples - dec_samples - rel_samples;
    }

    TunnerPolyNoteVoice* pv = &engine->poly_voices[slot_idx];
    pv->active = 1u;
    pv->stage = 1u;
    pv->remaining_sustain_samples = hold_samples;
    pv->age_samples = 0ull;
    pv->phase = 0.0;
    pv->phase_inc = ((double)TUNNER_TWO_PI_F * (double)frequency_hz) / (double)sr;
    pv->env = 0.0f;
    pv->sustain_level = 0.85f;
    pv->attack_step = 1.0f / (float)atk_samples;
    pv->decay_step = (1.0f - pv->sustain_level) / (float)dec_samples;
    pv->release_step = pv->sustain_level / (float)rel_samples;
    pv->gain = safe_gain * 0.35f;
}

static void _tunner_poly_stop_all(TunnerAudioEngine* engine) {
    uint32_t sr = (engine->sample_rate > 0u) ? engine->sample_rate : 48000u;
    float panic_samples = 0.002f * (float)sr;
    if (panic_samples < 1.0f) panic_samples = 1.0f;
    for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
        TunnerPolyNoteVoice* pv = &engine->poly_voices[v];
        if (pv->active) {
            pv->stage = 4u;
            pv->release_step = (pv->env > 0.0f) ? (pv->env / panic_samples) : 1.0f;
        }
    }
}

static void _tunner_pull_poly_synth(
    TunnerAudioEngine* engine,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    memset(out_l, 0, frames * sizeof(float));
    memset(out_r, 0, frames * sizeof(float));

    for (uint32_t v = 0u; v < TUNNER_ENGINE_MAX_POLY_VOICES; v++) {
        TunnerPolyNoteVoice* pv = &engine->poly_voices[v];
        if (!pv->active) continue;

        for (uint32_t i = 0u; i < frames; i++) {
            if (!pv->active) break;

            switch (pv->stage) {
                case 1u:
                    pv->env += pv->attack_step;
                    if (pv->env >= 1.0f) {
                        pv->env = 1.0f;
                        pv->stage = 2u;
                    }
                    break;
                case 2u:
                    pv->env -= pv->decay_step;
                    if (pv->env <= pv->sustain_level) {
                        pv->env = pv->sustain_level;
                        pv->stage = (pv->remaining_sustain_samples > 0u) ? 3u : 4u;
                    }
                    break;
                case 3u:
                    if (pv->remaining_sustain_samples > 0u) {
                        pv->remaining_sustain_samples--;
                    } else {
                        pv->stage = 4u;
                    }
                    break;
                case 4u:
                default:
                    pv->env -= pv->release_step;
                    if (pv->env <= 0.0f) {
                        pv->env = 0.0f;
                        pv->active = 0u;
                        pv->stage = 0u;
                        continue;
                    }
                    break;
            }

            /* Sintesis armonica aditiva coincidente con PcmWavSynthesizer */
            double ph = pv->phase;
            float sig = (float)(0.72 * sin(ph) + 0.20 * sin(2.0 * ph) + 0.08 * sin(3.0 * ph));
            float sample = sig * pv->env * pv->gain;
            out_l[i] += sample;
            out_r[i] += sample;

            ph += pv->phase_inc;
            if (ph >= (double)TUNNER_TWO_PI_F) {
                ph -= (double)TUNNER_TWO_PI_F;
            }
            pv->phase = ph;
            pv->age_samples++;
        }
    }
}

static void _tunner_ramp_init(TunnerRamp* r, float value);
static void _tunner_ramp_set(TunnerRamp* r, float target, float ramp_ms, uint32_t sample_rate);
static inline float _tunner_ramp_next(TunnerRamp* r);

static void _tunner_pull_pcm_clips(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    memset(out_l, 0, frames * sizeof(float));
    memset(out_r, 0, frames * sizeof(float));

    uint32_t sr = (engine->sample_rate > 0u) ? engine->sample_rate : 48000u;

    for (uint32_t s = 0u; s < TUNNER_ENGINE_MAX_CLIP_SLOTS; s++) {
        TunnerPcmClipSlot* slot = &engine->clip_slots[s];
        uint32_t st = atomic_load_explicit(&slot->state, memory_order_acquire);
        if (st == TUNNER_CLIP_FREE || st == TUNNER_CLIP_FINISHED) {
            continue;
        }
        if (slot->track_index != track_index) {
            continue;
        }
        if (st == TUNNER_CLIP_READY) {
            uint32_t expected = TUNNER_CLIP_READY;
            if (atomic_compare_exchange_strong_explicit(
                    &slot->state,
                    &expected,
                    TUNNER_CLIP_PLAYING,
                    memory_order_acq_rel,
                    memory_order_acquire)) {
                st = TUNNER_CLIP_PLAYING;
            } else {
                st = expected;
            }
        }
        if (st == TUNNER_CLIP_FREE || st == TUNNER_CLIP_FINISHED) {
            continue;
        }
        if (slot->left == NULL || slot->frame_count == 0u) {
            atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
            continue;
        }

        if (atomic_exchange_explicit(&slot->seek_pending, 0u, memory_order_acq_rel) != 0u) {
            uint32_t target = atomic_load_explicit(&slot->seek_frame, memory_order_acquire);
            if (target >= slot->frame_count) {
                target = slot->frame_count - 1u;
            }
            slot->playhead_pos = (double)target;
        }

        if (atomic_load_explicit(&slot->paused, memory_order_acquire) != 0u) {
            if (st == TUNNER_CLIP_STOPPING) {
                atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
            }
            continue;
        }

        float gain = _tunner_clamp_f(
            _tunner_bits_to_float(atomic_load_explicit(&slot->gain_bits, memory_order_relaxed)),
            0.0f,
            2.0f
        );
        if (gain != slot->gain_ramp.target) {
            _tunner_ramp_set(&slot->gain_ramp, gain, TUNNER_DEZIPPER_MS, sr);
        }
        float rate = _tunner_clamp_f(
            _tunner_bits_to_float(atomic_load_explicit(&slot->rate_bits, memory_order_relaxed)),
            0.25f,
            4.0f
        );
        double src_sr = (slot->source_sample_rate > 0u) ? (double)slot->source_sample_rate : (double)sr;
        double step = (src_sr / (double)sr) * (double)rate;
        uint32_t n = slot->frame_count;
        const float* buf_l = slot->left;
        const float* buf_r = (slot->right != NULL) ? slot->right : slot->left;

        for (uint32_t i = 0u; i < frames; i++) {
            if (st == TUNNER_CLIP_STOPPING) {
                slot->fade_env -= slot->fade_step;
                if (slot->fade_env <= 0.0f) {
                    slot->fade_env = 0.0f;
                    atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
                    st = TUNNER_CLIP_FINISHED;
                    break;
                }
            } else if (slot->fade_env < 1.0f) {
                slot->fade_env += slot->fade_step;
                if (slot->fade_env > 1.0f) {
                    slot->fade_env = 1.0f;
                }
            }

            if (slot->playhead_pos >= (double)n) {
                if (slot->loop) {
                    slot->playhead_pos = fmod(slot->playhead_pos, (double)n);
                } else {
                    atomic_store_explicit(&slot->state, TUNNER_CLIP_FINISHED, memory_order_release);
                    st = TUNNER_CLIP_FINISHED;
                    break;
                }
            }

            uint32_t idx0 = (uint32_t)slot->playhead_pos;
            double frac = slot->playhead_pos - (double)idx0;
            uint32_t idx1 = idx0 + 1u;
            if (idx1 >= n) {
                idx1 = slot->loop ? 0u : (n - 1u);
            }

            float sl = (float)((1.0 - frac) * (double)buf_l[idx0] + frac * (double)buf_l[idx1]);
            float sr_s = (float)((1.0 - frac) * (double)buf_r[idx0] + frac * (double)buf_r[idx1]);
            float env_g = _tunner_ramp_next(&slot->gain_ramp) * slot->fade_env;

            out_l[i] += sl * env_g;
            out_r[i] += sr_s * env_g;

            slot->playhead_pos += step;
        }
    }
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



static inline void _tunner_master_dynamics_init(TunnerMasterDynamics* comp, uint32_t sample_rate) {
    comp->bypassed = 0u;
    comp->threshold_db = 0.0f;
    comp->ratio = 2.0f;
    comp->attack_ms = 10.0f;
    comp->release_ms = 100.0f;
    comp->sample_rate = sample_rate > 0 ? sample_rate : 44100u;
    comp->envelope = 0.0f;
    comp->current_gr_db = 0.0f;
    float attack_samples = fmaxf(1.0f, (comp->attack_ms * 0.001f * (float)comp->sample_rate));
    float release_samples = fmaxf(1.0f, (comp->release_ms * 0.001f * (float)comp->sample_rate));
    comp->alpha_attack = expf(-1.0f / attack_samples);
    comp->alpha_release = expf(-1.0f / release_samples);
}

static inline void _tunner_master_dynamics_set_threshold(TunnerMasterDynamics* comp, float db) {
    comp->threshold_db = _tunner_clamp_f(db, -30.0f, 0.0f);
}

static inline void _tunner_master_dynamics_set_ratio(TunnerMasterDynamics* comp, float ratio) {
    comp->ratio = _tunner_clamp_f(ratio, 1.0f, 20.0f);
}

static inline void _tunner_master_dynamics_set_bypass(TunnerMasterDynamics* comp, uint32_t bypassed) {
    comp->bypassed = bypassed ? 1u : 0u;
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

static void _tunner_ramp_init(TunnerRamp* r, float value) {
    r->current = value;
    r->target = value;
    r->step = 0.0f;
    r->remaining = 0u;
}

static void _tunner_ramp_set(
    TunnerRamp* r,
    float target,
    float ramp_ms,
    uint32_t sample_rate
) {
    if (!isfinite(target)) return;
    if (!isfinite(ramp_ms) || ramp_ms <= 0.0f || sample_rate == 0u) {
        r->current = target;
        r->target = target;
        r->step = 0.0f;
        r->remaining = 0u;
        return;
    }
    long rounded = lroundf(ramp_ms * 0.001f * (float)sample_rate);
    uint32_t samples = (rounded > 1L) ? (uint32_t)rounded : 1u;
    r->target = target;
    r->step = (target - r->current) / (float)samples;
    r->remaining = samples;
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

static void _tunner_track_pan_init(TunnerPanRamp* p, float pan) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    float theta = ((clamped + 1.0f) * 0.5f) * (TUNNER_PI_F * 0.5f);
    _tunner_ramp_init(&p->angle_ramp, theta);
    p->cached_l = cosf(theta);
    p->cached_r = sinf(theta);
}

static void _tunner_track_pan_set(
    TunnerPanRamp* p,
    float pan,
    float ramp_ms,
    uint32_t sample_rate
) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    float theta = ((clamped + 1.0f) * 0.5f) * (TUNNER_PI_F * 0.5f);
    _tunner_ramp_set(&p->angle_ramp, theta, ramp_ms, sample_rate);
    if (p->angle_ramp.remaining == 0u) {
        p->cached_l = cosf(theta);
        p->cached_r = sinf(theta);
    }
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

static void _tunner_bus_pan_eval(float pan, float* out_l, float* out_r) {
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

static void _tunner_bus_pan_init(TunnerBusPanRamp* p, float pan) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    _tunner_ramp_init(&p->pan_ramp, clamped);
    _tunner_bus_pan_eval(clamped, &p->cached_l, &p->cached_r);
}

static void _tunner_bus_pan_set(
    TunnerBusPanRamp* p,
    float pan,
    float ramp_ms,
    uint32_t sample_rate
) {
    float clamped = _tunner_clamp_f(pan, -1.0f, 1.0f);
    _tunner_ramp_set(&p->pan_ramp, clamped, ramp_ms, sample_rate);
    if (p->pan_ramp.remaining == 0u) {
        _tunner_bus_pan_eval(clamped, &p->cached_l, &p->cached_r);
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

static void _tunner_limiter_configure(
    TunnerMasterLimiter* lim,
    uint32_t enabled,
    float threshold_db,
    float release_ms,
    uint32_t sample_rate
) {
    lim->enabled = enabled ? 1u : 0u;
    lim->threshold_db = _tunner_clamp_f(threshold_db, -48.0f, 0.0f);
    lim->ceiling_linear = _tunner_db_to_linear(lim->threshold_db);
    lim->release_ms = _tunner_clamp_f(release_ms, 5.0f, 2000.0f);

    uint32_t sr = (sample_rate > 0u) ? sample_rate : 48000u;
    long la = lroundf(TUNNER_ENGINE_LIMITER_LOOKAHEAD_MS * 0.001f * (float)sr);
    if (la < 1L) la = 1L;
    if (la > (long)TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD) {
        la = (long)TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD;
    }
    lim->lookahead_samples = (uint32_t)la;
    /* 5 constantes de tiempo dentro de la ventana look-ahead -> 99.3% de asentamiento */
    lim->attack_coeff = 1.0f - expf(-5.0f / (float)lim->lookahead_samples);
    lim->release_coeff =
        1.0f - expf(-1.0f / (lim->release_ms * 0.001f * (float)sr));
}

static void _tunner_limiter_init(TunnerMasterLimiter* lim, uint32_t sample_rate) {
    memset(lim, 0, sizeof(*lim));
    lim->envelope_gain = 1.0f;
    lim->min_block_gain = 1.0f;
    _tunner_limiter_configure(
        lim,
        1u,
        TUNNER_ENGINE_DEFAULT_LIMITER_DB,
        TUNNER_ENGINE_DEFAULT_RELEASE_MS,
        sample_rate
    );
}

static void _tunner_apply_command(
    TunnerAudioEngine* engine,
    const TunnerEngineCommand* cmd
) {
    uint32_t sr = engine->sample_rate;
    switch (cmd->type) {
        case TUNNER_CMD_SET_TRACK_GAIN_DB:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                t->active = 1u;
                _tunner_ramp_set(
                    &t->gain_ramp,
                    _tunner_db_to_linear(cmd->value_f1),
                    (!isfinite(cmd->value_f2) || cmd->value_f2 < TUNNER_DEZIPPER_MS) ? TUNNER_DEZIPPER_MS : cmd->value_f2,
                    sr
                );
            }
            break;
        case TUNNER_CMD_SET_TRACK_PAN:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                t->active = 1u;
                _tunner_track_pan_set(&t->pan_ramp, cmd->value_f1, cmd->value_f2, sr);
            }
            break;
        case TUNNER_CMD_SET_TRACK_MUTE:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                engine->tracks[cmd->target_id].mute = cmd->value_u1 ? 1u : 0u;
            }
            break;
        case TUNNER_CMD_SET_TRACK_PAUSED:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                engine->tracks[cmd->target_id].paused = cmd->value_u1 ? 1u : 0u;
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
                        _tunner_ramp_set(&t->route_ramp[b], target, TUNNER_DEZIPPER_MS, sr);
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
                    (!isfinite(cmd->value_f2) || cmd->value_f2 < TUNNER_DEZIPPER_MS) ? TUNNER_DEZIPPER_MS : cmd->value_f2,
                    sr
                );
                engine->buses[cmd->aux_id].active = 1u;
            }
            break;
        case TUNNER_CMD_SET_TRACK_SOURCE_SINE:
            if (cmd->target_id < TUNNER_ENGINE_MAX_TRACKS) {
                TunnerTrack* t = &engine->tracks[cmd->target_id];
                t->active = 1u;
                t->sine_freq_hz = _tunner_clamp_f(cmd->value_f1, 1.0f, 20000.0f);
                t->sine_amp = _tunner_clamp_f(cmd->value_f2, 0.0f, 4.0f);
                t->source_type = cmd->value_u1 ? TUNNER_SOURCE_SINE : TUNNER_SOURCE_NONE;
            }
            break;
        case TUNNER_CMD_SET_BUS_GAIN_DB:
            if (cmd->target_id < TUNNER_ENGINE_MAX_BUSES) {
                TunnerBus* b = &engine->buses[cmd->target_id];
                b->active = 1u;
                _tunner_ramp_set(
                    &b->gain_ramp,
                    _tunner_db_to_linear(cmd->value_f1),
                    (!isfinite(cmd->value_f2) || cmd->value_f2 < TUNNER_DEZIPPER_MS) ? TUNNER_DEZIPPER_MS : cmd->value_f2,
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
                (!isfinite(cmd->value_f2) || cmd->value_f2 < TUNNER_DEZIPPER_MS) ? TUNNER_DEZIPPER_MS : cmd->value_f2,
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
                t->active = 1u;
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
                t->active = 1u;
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
                t->active = 1u;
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
                engine->tracks[cmd->target_id].loop_enabled = cmd->value_u1 ? 1u : 0u;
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

static void _tunner_drain_commands(TunnerAudioEngine* engine) {
    TunnerCommandQueue* q = &engine->cmd_queue;
    uint32_t r = atomic_load_explicit(&q->read_idx, memory_order_relaxed);
    uint32_t w = atomic_load_explicit(&q->write_idx, memory_order_acquire);
    while (r != w) {
        _tunner_apply_command(engine, &q->slots[r & TUNNER_CMD_QUEUE_MASK]);
        r++;
    }
    atomic_store_explicit(&q->read_idx, r, memory_order_release);
}

static void _tunner_pull_track_source(
    TunnerAudioEngine* engine,
    TunnerTrack* track,
    const float* capture_in,
    const float* cap_l,
    const float* cap_r,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    switch (track->source_type) {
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
            uint32_t r = atomic_load_explicit(&ring->read_idx, memory_order_relaxed);
            uint32_t w = atomic_load_explicit(&ring->write_idx, memory_order_acquire);
            uint32_t avail = w - r;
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
            if (track->pull_cb != NULL) {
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
                for (uint32_t i = 0u; i < frames; i++) {
                    if (pos < total) {
                        out_l[i] = track->deck_buf_l[pos];
                        out_r[i] = track->deck_buf_r[pos];
                        pos++;
                        if (pos >= total && track->loop_enabled) {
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

static void _tunner_process_chunk(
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
) {
    /* 1. Drenar comandos SPSC acumulados al inicio del bloque */
    _tunner_drain_commands(engine);

    /* 1b. Avanzar secuenciador y metronomo sample-accurate una vez por chunk */
    tunner_sequencer_process_block(&engine->sequencer, frames);

    /* 2. Captura full-duplex -> anillo SPSC sin bloqueos ni malloc */
    if (capture_in != NULL || (cap_l != NULL && cap_r != NULL)) {
        TunnerPcmRing* cap = &engine->capture_ring;
        uint32_t w = atomic_load_explicit(&cap->write_idx, memory_order_relaxed);
        uint32_t r = atomic_load_explicit(&cap->read_idx, memory_order_acquire);
        uint32_t free_slots = TUNNER_ENGINE_PCM_RING_FRAMES - (w - r);
        uint32_t to_write = (frames <= free_slots) ? frames : free_slots;
        for (uint32_t i = 0u; i < to_write; i++) {
            uint32_t idx = (w + i) & TUNNER_PCM_RING_MASK;
            if (capture_in != NULL) {
                cap->left[idx] = capture_in[i * 2u];
                cap->right[idx] = capture_in[i * 2u + 1u];
            } else {
                cap->left[idx] = cap_l[i];
                cap->right[idx] = cap_r[i];
            }
        }
        if (to_write < frames) {
            atomic_fetch_add_explicit(
                &engine->capture_overruns,
                (uint64_t)(frames - to_write),
                memory_order_relaxed
            );
        }
        atomic_store_explicit(&cap->write_idx, w + to_write, memory_order_release);
    }

    /* 3. Limpiar buffers de buses en float */
    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        memset(engine->buses[b].buf_l, 0, frames * sizeof(float));
        memset(engine->buses[b].buf_r, 0, frames * sizeof(float));
    }

    /* 4. Evaluar mascara de solo en pistas y hacer pull de fuentes -> pistas -> buses */
    int any_track_solo = 0;
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        if (engine->tracks[t].solo) {
            any_track_solo = 1;
            break;
        }
    }

    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        TunnerTrack* track = &engine->tracks[t];
        if (!track->active && track->source_type == TUNNER_SOURCE_NONE) {
            continue;
        }

        float* src_l = engine->scratch_track_l;
        float* src_r = engine->scratch_track_r;
        int needs_time_pitch =
            (fabsf(track->tempo_ratio - 1.0f) > 0.001f ||
             fabsf(track->pitch_semitones) > 0.01f) &&
            (track->source_type == TUNNER_SOURCE_DECK_BUFFER ||
             track->source_type == TUNNER_SOURCE_PCM_RING);

        if (track->paused) {
            memset(src_l, 0, frames * sizeof(float));
            memset(src_r, 0, frames * sizeof(float));
        } else if (needs_time_pitch && track->key_lock && track->wsola != NULL &&
            fabsf(track->tempo_ratio - 1.0f) > 0.001f) {
            uint32_t raw_req = (uint32_t)ceil((double)frames * (double)track->tempo_ratio) + 64u;
            if (raw_req > TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u) {
                raw_req = TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u;
            }
            _tunner_pull_track_source(
                engine,
                track,
                capture_in,
                cap_l,
                cap_r,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req
            );
            uint32_t got = tunner_wsola_process_stereo(
                track->wsola,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req,
                src_l,
                src_r,
                frames,
                (double)track->tempo_ratio
            );
            for (uint32_t i = got; i < frames; i++) {
                src_l[i] = 0.0f;
                src_r[i] = 0.0f;
            }
        } else if (needs_time_pitch && !track->key_lock && track->sinc != NULL) {
            double rate = (double)track->tempo_ratio *
                          pow(2.0, (double)track->pitch_semitones / 12.0);
            uint32_t raw_req = (uint32_t)ceil((double)frames * rate) + 32u;
            if (raw_req > TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u) {
                raw_req = TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u;
            }
            _tunner_pull_track_source(
                engine,
                track,
                capture_in,
                cap_l,
                cap_r,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req
            );
            uint32_t got = tunner_sinc_process_stereo(
                track->sinc,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw_req,
                src_l,
                src_r,
                frames,
                rate
            );
            for (uint32_t i = got; i < frames; i++) {
                src_l[i] = 0.0f;
                src_r[i] = 0.0f;
            }
        } else {
            _tunner_pull_track_source(
                engine,
                track,
                capture_in,
                cap_l,
                cap_r,
                src_l,
                src_r,
                frames
            );
        }

        /* Cadena de efectos por pista con estado persistente y bypass crossfade */
        tunner_dj_eq_process_stereo(&track->eq, src_l, src_r, frames);
        tunner_bipolar_filter_process_stereo(&track->filter, src_l, src_r, frames);
        if (track->delay != NULL && !track->paused) {
            tunner_stereo_delay_process_stereo(track->delay, src_l, src_r, frames);
        }

        float audible = (!track->mute && (!any_track_solo || track->solo)) ? 1.0f : 0.0f;
        if (audible != track->audible_ramp.target) {
            _tunner_ramp_set(&track->audible_ramp, audible, TUNNER_DEZIPPER_MS, engine->sample_rate);
        }
        float t_peak = 0.0f;

        for (uint32_t i = 0u; i < frames; i++) {
            float gain = _tunner_ramp_next(&track->gain_ramp) * _tunner_ramp_next(&track->audible_ramp);
            float pan_l = 0.0f;
            float pan_r = 0.0f;
            _tunner_track_pan_next(&track->pan_ramp, &pan_l, &pan_r);

            float sl = src_l[i] * gain * pan_l;
            float sr = src_r[i] * gain * pan_r;

            {
                float al = fabsf(sl);
                float ar = fabsf(sr);
                if (al > t_peak) t_peak = al;
                if (ar > t_peak) t_peak = ar;

                for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
                    float route_gain = _tunner_ramp_next(&track->route_ramp[b]);
                    engine->buses[b].buf_l[i] += sl * route_gain;
                    engine->buses[b].buf_r[i] += sr * route_gain;
                    if (track->send_ramp[b].current > 0.0f ||
                        track->send_ramp[b].remaining > 0u) {
                        float sg = _tunner_ramp_next(&track->send_ramp[b]);
                        engine->buses[b].buf_l[i] += sl * sg;
                        engine->buses[b].buf_r[i] += sr * sg;
                    }
                }
            }
        }

        if (t_peak > track_peaks[t]) {
            track_peaks[t] = t_peak;
        }
    }

    /* 5. Sumar Buses (en float puro sin clipping/tanh) -> Master */
    memset(engine->scratch_master_l, 0, frames * sizeof(float));
    memset(engine->scratch_master_r, 0, frames * sizeof(float));

    int any_bus_solo = 0;
    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        if (engine->buses[b].solo) {
            any_bus_solo = 1;
            break;
        }
    }

    for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
        TunnerBus* bus = &engine->buses[b];
        if (!bus->active) {
            continue;
        }
        if (bus->reverb != NULL) {
            tunner_freeverb_process_stereo(
                bus->reverb,
                bus->buf_l,
                bus->buf_r,
                bus->buf_l,
                bus->buf_r,
                frames
            );
        }
        float audible = (!bus->mute && (!any_bus_solo || bus->solo)) ? 1.0f : 0.0f;
        if (audible != bus->audible_ramp.target) {
            _tunner_ramp_set(&bus->audible_ramp, audible, TUNNER_DEZIPPER_MS, engine->sample_rate);
        }
        float b_peak = 0.0f;

        for (uint32_t i = 0u; i < frames; i++) {
            float bg = _tunner_ramp_next(&bus->gain_ramp) * _tunner_ramp_next(&bus->audible_ramp);
            float bpl = 1.0f;
            float bpr = 1.0f;
            _tunner_bus_pan_next(&bus->pan_ramp, &bpl, &bpr);

            {
                float bl = bus->buf_l[i] * bg * bpl;
                float br = bus->buf_r[i] * bg * bpr;
                float al = fabsf(bl);
                float ar = fabsf(br);
                if (al > b_peak) b_peak = al;
                if (ar > b_peak) b_peak = ar;

                engine->scratch_master_l[i] += bl;
                engine->scratch_master_r[i] += br;
            }
        }

        if (b_peak > bus_peaks[b]) {
            bus_peaks[b] = b_peak;
        }
    }

    /* 6. Etapa Master: Mono Collapse + Master EQ + Dinamica + Ganancia dB + Limitador Look-Ahead */
    if (engine->master_mono) {
        for (uint32_t i = 0u; i < frames; i++) {
            float mono = 0.5f * (engine->scratch_master_l[i] + engine->scratch_master_r[i]);
            engine->scratch_master_l[i] = mono;
            engine->scratch_master_r[i] = mono;
        }
    }
    tunner_dj_eq_process_stereo(&engine->master_eq, engine->scratch_master_l, engine->scratch_master_r, frames);

    TunnerMasterLimiter* lim = &engine->limiter;
    float ceiling = lim->ceiling_linear;
    uint32_t lookahead = lim->lookahead_samples;
    int master_cap_on = atomic_load_explicit(&engine->master_capture_enabled, memory_order_acquire);
    TunnerMasterPcmRing* m_ring = &engine->master_capture_ring;
    uint32_t m_w = 0u;
    uint32_t m_avail_write = 0u;
    uint32_t m_written = 0u;
    if (master_cap_on) {
        m_w = atomic_load_explicit(&m_ring->write_idx, memory_order_relaxed);
        uint32_t m_r = atomic_load_explicit(&m_ring->read_idx, memory_order_acquire);
        m_avail_write = TUNNER_ENGINE_MASTER_RING_FRAMES - (m_w - m_r);
    }

    float master_audible = engine->master_mute ? 0.0f : 1.0f;
    if (master_audible != engine->master_audible_ramp.target) {
        _tunner_ramp_set(&engine->master_audible_ramp, master_audible, TUNNER_DEZIPPER_MS, engine->sample_rate);
    }
    for (uint32_t i = 0u; i < frames; i++) {
        float mg = _tunner_ramp_next(&engine->master_gain_ramp) * _tunner_ramp_next(&engine->master_audible_ramp);
        float ml = engine->scratch_master_l[i] * mg;
        float mr = engine->scratch_master_r[i] * mg;

        _tunner_master_dynamics_process_sample(&engine->master_comp, &ml, &mr);

        if (!isfinite(ml)) ml = 0.0f;
        if (!isfinite(mr)) mr = 0.0f;

        float out_l = ml;
        float out_r = mr;

        if (lim->enabled && lookahead > 0u) {
            uint32_t pos = lim->write_pos;
            float delayed_l = lim->left_buf[pos];
            float delayed_r = lim->right_buf[pos];
            float outgoing_peak = lim->peak_buf[pos];

            float in_peak = fmaxf(fabsf(ml), fabsf(mr));
            lim->left_buf[pos] = ml;
            lim->right_buf[pos] = mr;
            lim->peak_buf[pos] = in_peak;

            pos++;
            if (pos >= lookahead) {
                pos = 0u;
            }
            lim->write_pos = pos;

            if (in_peak >= lim->window_max) {
                lim->window_max = in_peak;
            } else if (outgoing_peak >= lim->window_max) {
                float m = 0.0f;
                for (uint32_t k = 0u; k < lookahead; k++) {
                    if (lim->peak_buf[k] > m) {
                        m = lim->peak_buf[k];
                    }
                }
                lim->window_max = m;
            }

            float target_gain = (lim->window_max > ceiling && lim->window_max > TUNNER_MIN_DENOM)
                                    ? (ceiling / lim->window_max)
                                    : 1.0f;

            if (target_gain < lim->envelope_gain) {
                lim->envelope_gain +=
                    lim->attack_coeff * (target_gain - lim->envelope_gain);
            } else {
                lim->envelope_gain +=
                    lim->release_coeff * (target_gain - lim->envelope_gain);
            }

            float g = lim->envelope_gain;
            if (outgoing_peak > ceiling && outgoing_peak * g > ceiling) {
                g = ceiling / outgoing_peak;
                lim->envelope_gain = g;
            }
            if (g < lim->min_block_gain) {
                lim->min_block_gain = g;
            }

            out_l = delayed_l * g;
            out_r = delayed_r * g;
        }

        if (stereo_out != NULL) {
            stereo_out[i * 2u] = out_l;
            stereo_out[i * 2u + 1u] = out_r;
        }
        if (out_l_planar != NULL && out_r_planar != NULL) {
            out_l_planar[i] = out_l;
            out_r_planar[i] = out_r;
        }
        if (master_cap_on && m_written < m_avail_write) {
            uint32_t m_idx = (m_w + m_written) & TUNNER_MASTER_RING_MASK;
            m_ring->left[m_idx] = out_l;
            m_ring->right[m_idx] = out_r;
            m_written++;
        }

        float al = fabsf(out_l);
        float ar = fabsf(out_r);
        if (al > *master_peak_l) *master_peak_l = al;
        if (ar > *master_peak_r) *master_peak_r = ar;
        *sum_sq_l += (double)out_l * (double)out_l;
        *sum_sq_r += (double)out_r * (double)out_r;
    }

    if (master_cap_on && m_written > 0u) {
        atomic_store_explicit(&m_ring->write_idx, m_w + m_written, memory_order_release);
    }
}

#if TUNNER_HAS_MINIAUDIO
static void _tunner_ma_duplex_callback(
    ma_device* pDevice,
    void* pOutput,
    const void* pInput,
    ma_uint32 frameCount
) {
    TunnerAudioEngine* engine = (TunnerAudioEngine*)pDevice->pUserData;
    if (engine == NULL) {
        if (pOutput != NULL) {
            memset(pOutput, 0, (size_t)frameCount * 2u * sizeof(float));
        }
        return;
    }
    tunner_engine_render_block(
        engine,
        (const float*)pInput,
        (float*)pOutput,
        (uint32_t)frameCount
    );
}
#endif

/* ============================================================================
 * Ciclo de vida (asignacion unica en tunner_engine_create / free en destroy)
 * ========================================================================== */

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

    atomic_init(&engine->is_running, 0);
    atomic_init(&engine->dropped_commands, 0u);
    atomic_init(&engine->capture_overruns, 0u);
    atomic_init(&engine->meters_seq, 0u);
    atomic_init(&engine->cmd_queue.write_idx, 0u);
    atomic_init(&engine->cmd_queue.read_idx, 0u);
    atomic_init(&engine->capture_ring.write_idx, 0u);
    atomic_init(&engine->capture_ring.read_idx, 0u);
    atomic_init(&engine->master_capture_enabled, 0);
    atomic_init(&engine->master_capture_ring.write_idx, 0u);
    atomic_init(&engine->master_capture_ring.read_idx, 0u);

    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        TunnerTrack* track = &engine->tracks[t];
        track->active = (t == 0u) ? 1u : 0u;
        track->source_type = TUNNER_SOURCE_NONE;
        track->route_bus = 0;
        track->mute = 0u;
        track->solo = 0u;
        track->loop_enabled = 0u; /* loop: false por defecto */
        track->key_lock = 1u;
        track->tempo_ratio = 1.0f;
        track->pitch_semitones = 0.0f;
        _tunner_ramp_init(&track->gain_ramp, 1.0f);
        _tunner_ramp_init(&track->audible_ramp, 1.0f);
        _tunner_track_pan_init(&track->pan_ramp, 0.0f);
        for (uint32_t b = 0u; b < TUNNER_ENGINE_MAX_BUSES; b++) {
            _tunner_ramp_init(&track->send_ramp[b], 0.0f);
            _tunner_ramp_init(&track->route_ramp[b], b == 0u ? 1.0f : 0.0f);
        }
        tunner_dj_eq_init(&track->eq, engine->sample_rate);
        tunner_bipolar_filter_init(&track->filter, engine->sample_rate);
        if (t < TUNNER_ENGINE_DJ_FX_TRACKS) {
            track->delay = (TunnerStereoDelay*)calloc(1, sizeof(TunnerStereoDelay));
            if (track->delay != NULL) {
                tunner_stereo_delay_init(track->delay);
            }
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
        free(track->delay);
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
        if (slot->left != NULL) {
            free(slot->left);
            slot->left = NULL;
        }
        if (slot->right != NULL) {
            free(slot->right);
            slot->right = NULL;
        }
    }
    free(engine);
}



TUNNER_ENGINE_EXPORT int32_t tunner_engine_has_miniaudio(void) {
    return TUNNER_HAS_MINIAUDIO;
}

#if TUNNER_HAS_MINIAUDIO
static ma_context g_tunner_ma_context;
static int g_tunner_ma_context_initialized = 0;

static void _tunner_ensure_context(void) {
    if (!g_tunner_ma_context_initialized) {
        if (ma_context_init(NULL, 0, NULL, &g_tunner_ma_context) == MA_SUCCESS) {
            g_tunner_ma_context_initialized = 1;
        }
    }
}
#endif

TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_duplex(TunnerAudioEngine* engine) {
    if (engine == NULL) {
        return -1;
    }
#if TUNNER_HAS_MINIAUDIO
    if (engine->device_initialized) {
        return 0;
    }
    ma_device_id playback_device_id_obj;
    ma_device_id* pPlaybackDeviceID = NULL;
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
                        playback_device_id_obj = pPlaybackDeviceInfos[i].id;
                        pPlaybackDeviceID = &playback_device_id_obj;
                        break;
                    }
                }
            }
        }
    }

    ma_device_config config = ma_device_config_init(ma_device_type_duplex);
    config.playback.format = ma_format_f32;
    config.playback.channels = 2;
    config.playback.pDeviceID = pPlaybackDeviceID;
    config.capture.format = ma_format_f32;
    config.capture.channels = 2;
    config.sampleRate = engine->sample_rate;
    config.periodSizeInFrames = engine->block_size;
    config.dataCallback = _tunner_ma_duplex_callback;
    config.pUserData = engine;

    ma_result res = ma_device_init(NULL, &config, &engine->device);
    if (res == MA_SUCCESS) {
        engine->device_initialized = 1;
        res = ma_device_start(&engine->device);
        if (res == MA_SUCCESS) {
            atomic_store_explicit(&engine->is_running, 1, memory_order_release);
            return 0;
        }
        ma_device_uninit(&engine->device);
        engine->device_initialized = 0;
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
    res = ma_device_start(&engine->device);
    if (res != MA_SUCCESS) {
        ma_device_uninit(&engine->device);
        engine->device_initialized = 0;
        return (int32_t)res;
    }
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
#endif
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

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_pull_callback(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback callback,
    void* user_data
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) {
        return -1;
    }
    TunnerTrack* track = &engine->tracks[track_index];
    track->pull_cb = callback;
    track->pull_user_data = user_data;
    if (callback != NULL) {
        track->active = 1u;
        track->source_type = TUNNER_SOURCE_CALLBACK;
    }
    return 0;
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
    track->active = 1u;
    track->source_type = TUNNER_SOURCE_PCM_RING;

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
    return engine->tracks[track_index].loop_enabled ? 1 : 0;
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
    free(track->deck_buf_l);
    free(track->deck_buf_r);
    track->deck_buf_l = new_l;
    track->deck_buf_r = new_r;
    track->deck_buf_frames = frame_count;
    track->deck_play_pos = 0u;
    track->loop_enabled = loop_enabled ? 1u : 0u;
    track->active = 1u;
    track->source_type = TUNNER_SOURCE_DECK_BUFFER;
    if (track->sinc != NULL) tunner_sinc_init(track->sinc);
    if (track->wsola != NULL) tunner_wsola_init(track->wsola, engine->sample_rate);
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
    if (track->deck_buf_frames == 0u) {
        track->deck_play_pos = 0u;
    } else {
        track->deck_play_pos =
            (frame_pos < track->deck_buf_frames) ? frame_pos : track->deck_buf_frames;
    }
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

static void _tunner_reclaim_finished_clips(TunnerAudioEngine* engine) {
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

static void _tunner_request_stop_slot(TunnerPcmClipSlot* slot) {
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
    if (track->source_type != TUNNER_SOURCE_PCM_CLIPS &&
        track->source_type != TUNNER_SOURCE_DRONE_CLIP &&
        track->source_type != TUNNER_SOURCE_TIMELINE_CLIP) {
        if (category == TUNNER_CLIP_CAT_DRONE) {
            track->source_type = TUNNER_SOURCE_DRONE_CLIP;
        } else if (category == TUNNER_CLIP_CAT_TIMELINE) {
            track->source_type = TUNNER_SOURCE_TIMELINE_CLIP;
        } else {
            track->source_type = TUNNER_SOURCE_PCM_CLIPS;
        }
        track->active = 1u;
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

static void _tunner_render_internal(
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
