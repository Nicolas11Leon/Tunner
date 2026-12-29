#ifndef TUNNER_AUDIO_ENGINE_TIME_PITCH_H
#define TUNNER_AUDIO_ENGINE_TIME_PITCH_H

#include "tunner_audio_engine.h"
#include "tunner_dj_fx.h"

#if defined(__GNUC__) || defined(__clang__)
#define TUNNER_ENGINE_INTERNAL __attribute__((visibility("hidden")))
#else
#define TUNNER_ENGINE_INTERNAL
#endif

struct TunnerTrack;

/* Estado por pista de la cadena de tempo y tono (ADR 0365): WSOLA estira
 * tempo / tono y el remuestreador lee a ritmo = tono. */
typedef struct TunnerTimePitch {
    uint32_t active;
    /* Generacion del archivo cuyo audio llena las etapas y el historial. */
    uint32_t file_generation;
    /* Ultimas muestras que sonaron sin la cadena: el historial que necesita el
     * remuestreador para entrar sin salto. */
    uint32_t history_frames;
    float history_l[TUNNER_FX_SINC_HALF_WIDTH];
    float history_r[TUNNER_FX_SINC_HALF_WIDTH];
} TunnerTimePitch;

/* Vacia y desactiva la cadena. Apta para el hilo de audio; quien llama desde
 * otro hilo tiene la pista en exclusiva. */
TUNNER_ENGINE_INTERNAL void _tunner_time_pitch_reset(struct TunnerTrack* track);

/* Saca `frames` muestras de una pista con fuente de memoria o de archivo y con
 * remuestreador y estirador. */
TUNNER_ENGINE_INTERNAL void _tunner_time_pitch_render(
    TunnerAudioEngine* engine,
    struct TunnerTrack* track,
    float* out_l,
    float* out_r,
    uint32_t frames
);

#endif
