#ifndef TUNNER_DJ_BEAT_FX_H
#define TUNNER_DJ_BEAT_FX_H

#include "tunner_dj_fx.h"

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Constantes DSP documentadas para Beat FX sincronizados al BPM (AGENTS.md 5.3):
 * - TUNNER_BEAT_FX_MAX_DELAY_FRAMES: 262144 muestras (~5.46 s a 48 kHz), potencia de 2
 *   para enmascarado O(1) en Echo, Flanger y captura de Vinyl Brake hasta 4 beats.
 * - TUNNER_BEAT_FX_PHASER_STAGES: 4 etapas all-pass de 1er orden en cascada por canal.
 * - TUNNER_BEAT_FX_MIN_BPM / MAX_BPM: rango valido de tempo [40.0, 240.0] BPM.
 */
#define TUNNER_BEAT_FX_MAX_DELAY_FRAMES 262144u
#define TUNNER_BEAT_FX_DELAY_MASK (TUNNER_BEAT_FX_MAX_DELAY_FRAMES - 1u)
#define TUNNER_BEAT_FX_PHASER_STAGES 4u
#define TUNNER_BEAT_FX_MIN_BPM 40.0f
#define TUNNER_BEAT_FX_MAX_BPM 240.0f

typedef enum TunnerBeatFxType {
    TUNNER_BEAT_FX_NONE = 0,
    TUNNER_BEAT_FX_ECHO = 1,
    TUNNER_BEAT_FX_FLANGER = 2,
    TUNNER_BEAT_FX_PHASER = 3,
    TUNNER_BEAT_FX_GATER = 4,
    TUNNER_BEAT_FX_VINYL_BRAKE = 5
} TunnerBeatFxType;

/**
 * Procesador estereo de efectos Beat FX sincronizados al BPM (Echo, Flanger,
 * Phaser, Gater, Vinyl Brake) con memoria preasignada y cero asignaciones RT.
 */
typedef struct TunnerDjBeatFx {
    uint32_t sample_rate;
    uint32_t active;
    uint32_t type;
    float bpm;
    float beat_factor;
    float dry_wet;
    float param;

    TunnerFxRamp wet_ramp;
    TunnerFxDelayTap echo_tap;

    /* Ring buffer compartido para Echo, Flanger y Vinyl Brake */
    uint32_t write_idx;
    float delay_l[TUNNER_BEAT_FX_MAX_DELAY_FRAMES];
    float delay_r[TUNNER_BEAT_FX_MAX_DELAY_FRAMES];

    /* Filtro de amortiguacion en feedback de Echo */
    float echo_lp_l;
    float echo_lp_r;

    /* Estado de LFO para Flanger, Phaser y Gater */
    double lfo_phase;

    /* Estado de Phaser (4 all-pass por canal + feedback) */
    float phaser_z_l[TUNNER_BEAT_FX_PHASER_STAGES];
    float phaser_z_r[TUNNER_BEAT_FX_PHASER_STAGES];
    float phaser_fb_l;
    float phaser_fb_r;

    /* Envolvente suavizada para Gater */
    float gate_env;

    /* Estado de desaceleracion para Vinyl Brake */
    uint32_t brake_engaged;
    double brake_read_pos;
    float brake_speed;
} TunnerDjBeatFx;

TUNNER_FX_EXPORT TunnerDjBeatFx* tunner_dj_beat_fx_create(uint32_t sample_rate);
TUNNER_FX_EXPORT void tunner_dj_beat_fx_destroy(TunnerDjBeatFx* fx);
TUNNER_FX_EXPORT void tunner_dj_beat_fx_init(
    TunnerDjBeatFx* fx,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT void tunner_dj_beat_fx_set(
    TunnerDjBeatFx* fx,
    uint32_t type,
    uint32_t active,
    float dry_wet,
    float param,
    float ramp_ms
);
TUNNER_FX_EXPORT void tunner_dj_beat_fx_set_timing(
    TunnerDjBeatFx* fx,
    float bpm,
    float beat_factor
);
TUNNER_FX_EXPORT void tunner_dj_beat_fx_process_stereo(
    TunnerDjBeatFx* fx,
    float* left,
    float* right,
    uint32_t frames
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_DJ_BEAT_FX_H */
