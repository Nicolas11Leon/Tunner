#ifndef TUNNER_SF2_BANK_H
#define TUNNER_SF2_BANK_H

#include <stdint.h>

#include "tunner_sf2_synth.h"

#ifdef __cplusplus
extern "C" {
#endif

#define TUNNER_SF2_BANK_MAX_SLOTS 16
#define TUNNER_SF2_BANK_MIDI_CHANNELS 16
#define TUNNER_SF2_BANK_UNASSIGNED_SLOT (-1)
#define TUNNER_SF2_BANK_CMD_QUEUE_CAPACITY 512

typedef struct TunnerSf2Bank TunnerSf2Bank;

/**
 * Crea un banco multi-SoundFont capaz de alojar hasta TUNNER_SF2_BANK_MAX_SLOTS
 * archivos .sf2 simultaneos y enrutar cada canal MIDI (0..15) a un slot.
 * Los canales no asignados (-1) hacen fallback automatico al slot 0.
 */
TUNNER_ENGINE_EXPORT TunnerSf2Bank* tunner_sf2_bank_create(
    uint32_t sample_rate,
    int32_t max_voices_per_slot
);

/**
 * Desconecta el banco del motor de audio si esta adjunto y libera todos los
 * SoundFonts cargados y recursos nativos asociados.
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_bank_destroy(TunnerSf2Bank* bank);

/**
 * Carga un archivo .sf2 en el slot indicado [0..TUNNER_SF2_BANK_MAX_SLOTS-1].
 * Si el banco esta adjunto a un motor en tiempo real, el intercambio se realiza
 * mediante cola SPSC lock-free sin liberar memoria en el hilo de audio.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_load_slot_from_file(
    TunnerSf2Bank* bank,
    int32_t slot_index,
    const char* sf2_path
);

/**
 * Carga un SoundFont .sf2 desde un buffer en memoria en el slot indicado.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_load_slot_from_memory(
    TunnerSf2Bank* bank,
    int32_t slot_index,
    const uint8_t* data,
    uint32_t size_bytes
);

/**
 * Descarga el SoundFont del slot indicado de forma segura para tiempo real.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_unload_slot(
    TunnerSf2Bank* bank,
    int32_t slot_index
);

/**
 * Libera en el hilo de control cualquier instancia reemplazada y retirada por
 * el hilo de audio. Se invoca automaticamente en operaciones de control.
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_bank_reclaim_retired(TunnerSf2Bank* bank);

/**
 * Retorna 1 si el slot tiene un SoundFont cargado, 0 si esta vacio, o < 0 si error.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_is_slot_loaded(
    const TunnerSf2Bank* bank,
    int32_t slot_index
);

/**
 * Retorna el numero de presets disponibles en el slot indicado, o < 0 si vacio/invalido.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_slot_preset_count(
    const TunnerSf2Bank* bank,
    int32_t slot_index
);

/**
 * Obtiene banco, numero de preset y nombre para un preset_index en un slot cargado.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_slot_preset_info(
    const TunnerSf2Bank* bank,
    int32_t slot_index,
    int32_t preset_index,
    int32_t* out_bank,
    int32_t* out_preset_number,
    char* out_name,
    uint32_t out_name_capacity
);

/**
 * Retorna 1 si el par (sf_bank, preset_number) existe en el slot, 0 si no existe,
 * o < 0 si argumentos invalidos o slot vacio.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_has_slot_preset(
    const TunnerSf2Bank* bank,
    int32_t slot_index,
    int32_t sf_bank,
    int32_t preset_number
);

/**
 * Asigna un canal MIDI [0..15] a un slot [0..MAX_SLOTS-1], o -1 para fallback a slot 0.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_set_channel_slot(
    TunnerSf2Bank* bank,
    int32_t channel,
    int32_t slot_index
);

/**
 * Retorna el slot configurado para un canal MIDI (-1 si no esta asignado).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_channel_slot(
    const TunnerSf2Bank* bank,
    int32_t channel
);

/**
 * Retorna el slot efectivo para un canal MIDI (resuelve -1 a slot 0).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_effective_channel_slot(
    const TunnerSf2Bank* bank,
    int32_t channel
);

/**
 * Dispara una nota en el canal MIDI indicado usando el SoundFont asignado al canal
 * (o slot 0 si el canal no esta asignado).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_note_on(
    TunnerSf2Bank* bank,
    int32_t channel,
    int32_t sf_bank,
    int32_t preset_number,
    int32_t midi_key,
    float velocity
);

/**
 * Libera una nota activa en el canal MIDI indicado.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_note_off(
    TunnerSf2Bank* bank,
    int32_t channel,
    int32_t sf_bank,
    int32_t preset_number,
    int32_t midi_key
);

/**
 * Envia note_off a todas las voces activas en todos los slots cargados.
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_bank_note_off_all(TunnerSf2Bank* bank);

/**
 * Detiene inmediatamente todas las voces activas en todos los slots cargados.
 */
TUNNER_ENGINE_EXPORT void tunner_sf2_bank_reset(TunnerSf2Bank* bank);

/**
 * Retorna la suma de voces activas en todos los slots del banco.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_active_voice_count(
    const TunnerSf2Bank* bank
);

/**
 * Retorna la frecuencia de muestreo configurada del banco.
 */
TUNNER_ENGINE_EXPORT uint32_t tunner_sf2_bank_get_sample_rate(
    const TunnerSf2Bank* bank
);

/**
 * Actualiza la frecuencia de muestreo de todos los slots activos.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_set_sample_rate(
    TunnerSf2Bank* bank,
    uint32_t sample_rate
);

/**
 * Configura la ganancia global en dB para todos los slots activos.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_set_global_gain_db(
    TunnerSf2Bank* bank,
    float global_gain_db
);

/**
 * Renderiza y mezcla todos los slots activos en salida estereo planar.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_render_planar(
    TunnerSf2Bank* bank,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    int32_t mix_into_existing
);

/**
 * Renderiza y mezcla todos los slots activos en salida estereo intercalada.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_render_interleaved(
    TunnerSf2Bank* bank,
    float* stereo_out,
    uint32_t frame_count,
    int32_t mix_into_existing
);

/**
 * Conecta el banco multi-SoundFont como fuente pull nativa en una pista de TunnerAudioEngine.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_attach_to_engine_track(
    TunnerSf2Bank* bank,
    TunnerAudioEngine* engine,
    uint32_t track_index
);

/**
 * Desconecta el callback pull de una pista del TunnerAudioEngine.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_detach_from_engine_track(
    TunnerAudioEngine* engine,
    uint32_t track_index
);

/**
 * Retorna el numero de comandos descartados por saturacion de la cola SPSC.
 */
TUNNER_ENGINE_EXPORT uint64_t tunner_sf2_bank_get_dropped_commands(
    const TunnerSf2Bank* bank
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_SF2_BANK_H */
