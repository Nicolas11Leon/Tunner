#ifndef TUNNER_AUDIO_ENGINE_AEC_H
#define TUNNER_AUDIO_ENGINE_AEC_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Constantes DSP documentadas (AGENTS.md 5.3):
 * - TUNNER_ENGINE_AEC_TAPS: longitud FIR adaptativa (256 muestras ~= 5.3 ms a 48 kHz)
 *   para cancelar acoplamiento acustico cercano altavoz-microfono en tiempo real.
 * - TUNNER_ENGINE_AEC_MAX_BLOCK: cota de bloque consistente con el grafo.
 */
#define TUNNER_ENGINE_AEC_TAPS 256
#define TUNNER_ENGINE_AEC_STATE_LEN 8
#define TUNNER_ENGINE_AEC_MAX_BLOCK 4096

typedef struct TunnerEngineAecState {
    float weights[TUNNER_ENGINE_AEC_TAPS];
    float ref_history[TUNNER_ENGINE_AEC_TAPS * 2];
    float last_master_mono[TUNNER_ENGINE_AEC_MAX_BLOCK];
    float mic_mono_scratch[TUNNER_ENGINE_AEC_MAX_BLOCK];
    float out_mono_scratch[TUNNER_ENGINE_AEC_MAX_BLOCK];
    uint32_t last_master_frames;
    float state[TUNNER_ENGINE_AEC_STATE_LEN];
} TunnerEngineAecState;

void _tunner_engine_aec_init(TunnerEngineAecState* aec);
void _tunner_engine_aec_reset(TunnerEngineAecState* aec);
void _tunner_engine_aec_set_params(
    TunnerEngineAecState* aec,
    float step_size,
    float dtd_threshold
);
void _tunner_engine_aec_process_mono(
    TunnerEngineAecState* aec,
    const float* mic_mono,
    float* out_mono,
    uint32_t frames
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_AUDIO_ENGINE_AEC_H */
