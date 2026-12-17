#ifndef TUNNER_SF2_SYNTH_H
#define TUNNER_SF2_SYNTH_H

#include <stdint.h>

#include "tunner_audio_engine.h"

#ifdef __cplusplus
extern "C" {
#endif

#define TUNNER_SF2_DEFAULT_MAX_VOICES 64
#define TUNNER_SF2_NOTE_QUEUE_CAPACITY 512
#define TUNNER_SF2_SCRATCH_FRAMES 512
#define TUNNER_SF2_DECLICK_FRAMES 64
#define TUNNER_SF2_PRESET_NAME_MAX 64

typedef enum TunnerSf2Result {
    TUNNER_SF2_OK = 0,
    TUNNER_SF2_ERR_INVALID_ARG = -1,
    TUNNER_SF2_ERR_PRESET_NOT_FOUND = -2,
    TUNNER_SF2_ERR_VOICE_ALLOC = -3,
    TUNNER_SF2_ERR_LOAD_FAILED = -4,
    TUNNER_SF2_ERR_QUEUE_FULL = -5
} TunnerSf2Result;

typedef struct TunnerSf2Synth TunnerSf2Synth;

/**
 * Snapshot lock-free del estado y telemetria del pool de voces polifonicas.
 */
typedef struct TunnerSf2VoicePoolStats {
    int32_t max_voices;
    int32_t active_voices;
    int32_t releasing_voices;
    int32_t peak_active_voices;
    uint64_t total_notes_triggered;
    uint64_t stolen_voices;
    uint64_t stolen_released_voices;
    uint64_t stolen_active_voices;
    uint64_t dropped_note_events;
} TunnerSf2VoicePoolStats;

/**
 * Carga un archivo SoundFont (.sf2) desde disco mediante TinySoundFont.
 * Configura salida estereo intercalada y preasigna max_voices voces.
 * Retorna NULL si la ruta es invalida o el archivo SF2 no puede decodificarse.
 */
TUNNER_ENGINE_EXPORT TunnerSf2Synth* tunner_sf2_create_from_file(
    const char* sf2_path,
    uint32_t sample_rate,
    int32_t max_voices
);

/**
 * Carga un banco SoundFont (.sf2) desde un buffer en memoria.
 * Retorna NULL si el buffer es invalido o el parseo SF2 falla.
 */
TUNNER_ENGINE_EXPORT TunnerSf2Synth* tunner_sf2_create_from_memory(
    const uint8_t* data,
    uint32_t size_bytes,
    uint32_t sample_rate,
    int32_t max_voices
);

/**
 * Libera toda la memoria nativa asociada al sintetizador TinySoundFont.
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_destroy(TunnerSf2Synth* synth);

/**
 * Retorna la frecuencia de muestreo configurada actualmente.
 */
TUNNER_ENGINE_EXPORT uint32_t tunner_sf2_get_sample_rate(const TunnerSf2Synth* synth);

/**
 * Actualiza la frecuencia de muestreo de salida sin reasignar memoria.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_set_sample_rate(
    TunnerSf2Synth* synth,
    uint32_t sample_rate
);

/**
 * Retorna el numero total de presets disponibles en el SoundFont o -1 si invalido.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_count(const TunnerSf2Synth* synth);

/**
 * Busca el indice interno de un preset por banco y numero de programa.
 * Retorna indice >= 0 si existe, TUNNER_SF2_ERR_PRESET_NOT_FOUND (-2) si no existe,
 * o TUNNER_SF2_ERR_INVALID_ARG (-1) si synth es NULL.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_index(
    const TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number
);

/**
 * Obtiene banco, numero de preset y nombre para un preset_index valido.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_info(
    const TunnerSf2Synth* synth,
    int32_t preset_index,
    int32_t* out_bank,
    int32_t* out_preset_number,
    char* out_name,
    uint32_t out_name_capacity
);

/**
 * Copia el nombre de un preset identificado por (bank, preset_number).
 * Retorna TUNNER_SF2_ERR_PRESET_NOT_FOUND (-2) si no existe.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_preset_name(
    const TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    char* out_name,
    uint32_t out_name_capacity
);

/**
 * Dispara una nota directamente sobre (bank, preset_number).
 * Falla explicitamente con TUNNER_SF2_ERR_PRESET_NOT_FOUND (-2) si el preset no existe.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_note_on(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key,
    float velocity
);

/**
 * Libera una nota activa sobre (bank, preset_number).
 * Falla explicitamente con TUNNER_SF2_ERR_PRESET_NOT_FOUND (-2) si el preset no existe.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_note_off(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key
);

/**
 * Envia note_off a todas las voces activas (permite cola de liberacion ADSR).
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_note_off_all(TunnerSf2Synth* synth);

/**
 * Detiene inmediatamente todas las voces activas y restablece canales.
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_reset(TunnerSf2Synth* synth);

/**
 * Retorna la cantidad de voces activas actualmente en TinySoundFont.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_active_voice_count(const TunnerSf2Synth* synth);

/**
 * Configura la ganancia global en dB del sintetizador TinySoundFont.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_set_global_gain_db(
    TunnerSf2Synth* synth,
    float global_gain_db
);

/**
 * Renderiza audio estereo intercalado (L, R, L, R, ...).
 * Si mix_into_existing es distinto de cero, mezcla aditivamente sobre stereo_out.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_render_interleaved(
    TunnerSf2Synth* synth,
    float* stereo_out,
    uint32_t frame_count,
    int32_t mix_into_existing
);

/**
 * Renderiza audio estereo planar hacia out_left y out_right sin asignaciones dinamicas.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_render_planar(
    TunnerSf2Synth* synth,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    int32_t mix_into_existing
);

/**
 * Encola un evento NoteOn en la cola SPSC lock-free para ejecucion segura en hilo de audio.
 * Valida previamente la existencia del preset y retorna TUNNER_SF2_ERR_PRESET_NOT_FOUND (-2)
 * si el par (bank, preset_number) no existe.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_enqueue_note_on(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key,
    float velocity
);

/**
 * Encola un evento NoteOff en la cola SPSC lock-free para ejecucion segura en hilo de audio.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_enqueue_note_off(
    TunnerSf2Synth* synth,
    int32_t bank,
    int32_t preset_number,
    int32_t midi_key
);

/**
 * Conecta el sintetizador TinySoundFont como fuente pull nativa en una pista de TunnerAudioEngine.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_attach_to_engine_track(
    TunnerSf2Synth* synth,
    TunnerAudioEngine* engine,
    uint32_t track_index
);

/**
 * Desconecta el callback pull de una pista del TunnerAudioEngine.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_detach_from_engine_track(
    TunnerAudioEngine* engine,
    uint32_t track_index
);

/**
 * Retorna el numero de eventos de nota descartados por saturacion de la cola SPSC.
 */
TUNNER_ENGINE_EXPORT uint64_t tunner_sf2_get_dropped_note_events(
    const TunnerSf2Synth* synth
);

/**
 * Obtiene un snapshot atomico lock-free de las estadisticas del pool de voces.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_voice_pool_stats(
    const TunnerSf2Synth* synth,
    TunnerSf2VoicePoolStats* out_stats
);

/**
 * Retorna el numero acumulado de voces robadas por el algoritmo de voice stealing.
 */
TUNNER_ENGINE_EXPORT uint64_t tunner_sf2_get_stolen_voice_count(
    const TunnerSf2Synth* synth
);

/**
 * Retorna la capacidad maxima preasignada del pool de voces.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_get_max_voices(
    const TunnerSf2Synth* synth
);

/**
 * Reinicia los contadores de telemetria del pool de voces sin interrumpir audio.
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_reset_voice_pool_stats(
    TunnerSf2Synth* synth
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_SF2_SYNTH_H */
