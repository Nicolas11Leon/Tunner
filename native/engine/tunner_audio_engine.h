#ifndef TUNNER_AUDIO_ENGINE_H
#define TUNNER_AUDIO_ENGINE_H

#include <stdint.h>
#include "tunner_sequencer.h"
#include "tunner_dj_fx.h"

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32) || defined(_WIN64)
    #define TUNNER_ENGINE_EXPORT __declspec(dllexport)
#else
    #define TUNNER_ENGINE_EXPORT __attribute__((visibility("default")))
#endif

/**
 * Capacidades estaticas preasignadas del grafo de audio.
 * Cero asignaciones dinamicas en tiempo real despues de tunner_engine_create.
 */
#define TUNNER_ENGINE_MAX_TRACKS 16
#define TUNNER_ENGINE_MAX_BUSES 4
#define TUNNER_ENGINE_MAX_BLOCK_FRAMES 4096
#define TUNNER_ENGINE_CMD_QUEUE_CAPACITY 1024
#define TUNNER_ENGINE_PCM_RING_FRAMES 8192
#define TUNNER_ENGINE_MASTER_RING_FRAMES 65536
#define TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD 512

/**
 * Constantes DSP documentadas (AGENTS.md 5.3):
 * - TUNNER_ENGINE_SILENCE_DB: -96.0 dB equivale al piso de cuantizacion PCM de 16 bits
 *   (-20 * log10(65536) = -96.33 dB). Por debajo se fuerza ganancia lineal 0.0 exacta.
 * - TUNNER_ENGINE_LIMITER_LOOKAHEAD_MS: 5.0 ms de ventana look-ahead para anticipacion
 *   de transitorios sin recorte abrupto (a 48 kHz = 240 muestras).
 * - TUNNER_ENGINE_DEFAULT_LIMITER_DB: -0.3 dBFS (10^(-0.3/20) = 0.96605) para prevenir
 *   picos inter-muestra en el convertidor DAC.
 * - TUNNER_ENGINE_DEFAULT_RELEASE_MS: 50.0 ms de recuperacion exponencial del limitador.
 */
#define TUNNER_ENGINE_SILENCE_DB (-96.0f)
#define TUNNER_ENGINE_LIMITER_LOOKAHEAD_MS (5.0f)
#define TUNNER_ENGINE_DEFAULT_LIMITER_DB (-0.3f)
#define TUNNER_ENGINE_DEFAULT_RELEASE_MS (50.0f)

typedef enum TunnerSourceType {
    TUNNER_SOURCE_NONE = 0,
    TUNNER_SOURCE_SINE = 1,
    TUNNER_SOURCE_PCM_RING = 2,
    TUNNER_SOURCE_CAPTURE_INPUT = 3,
    TUNNER_SOURCE_CALLBACK = 4,
    TUNNER_SOURCE_METRONOME = 5,
    TUNNER_SOURCE_SEQUENCER = 6,
    TUNNER_SOURCE_DECK_BUFFER = 7
} TunnerSourceType;

typedef enum TunnerEngineCommandType {
    TUNNER_CMD_NOP = 0,
    TUNNER_CMD_SET_TRACK_GAIN_DB = 1,
    TUNNER_CMD_SET_TRACK_PAN = 2,
    TUNNER_CMD_SET_TRACK_MUTE = 3,
    TUNNER_CMD_SET_TRACK_SOLO = 4,
    TUNNER_CMD_SET_TRACK_ROUTE_BUS = 5,
    TUNNER_CMD_SET_TRACK_SEND_DB = 6,
    TUNNER_CMD_SET_TRACK_SOURCE_SINE = 7,
    TUNNER_CMD_SET_BUS_GAIN_DB = 8,
    TUNNER_CMD_SET_BUS_PAN = 9,
    TUNNER_CMD_SET_BUS_MUTE = 10,
    TUNNER_CMD_SET_BUS_SOLO = 11,
    TUNNER_CMD_SET_MASTER_GAIN_DB = 12,
    TUNNER_CMD_SET_MASTER_MUTE = 13,
    TUNNER_CMD_SET_MASTER_LIMITER = 14,
    TUNNER_CMD_SET_TRACK_EQ_BAND = 15,
    TUNNER_CMD_SET_TRACK_EQ_BYPASS = 16,
    TUNNER_CMD_SET_TRACK_FILTER = 17,
    TUNNER_CMD_SET_TRACK_DELAY = 18,
    TUNNER_CMD_SET_TRACK_TIME_PITCH = 19,
    TUNNER_CMD_SET_TRACK_LOOP = 20,
    TUNNER_CMD_SET_BUS_REVERB = 21,
    TUNNER_CMD_SET_BUS_REVERB_MIX = 22
} TunnerEngineCommandType;

/**
 * Comando POD para cola SPSC lock-free Dart -> C.
 */
typedef struct TunnerEngineCommand {
    uint32_t type;
    uint32_t target_id;
    uint32_t aux_id;
    uint32_t value_u1;
    float value_f1;
    float value_f2;
} TunnerEngineCommand;

/**
 * Estructura de medidores en memoria compartida C -> Dart.
 * Alineada de forma determinista para lectura directa sin asignaciones via dart:ffi.
 */
typedef struct TunnerEngineMeters {
    uint64_t sequence;
    uint64_t processed_frames;
    uint64_t callback_count;
    uint64_t command_queue_dropped;
    uint64_t capture_overruns;
    float master_peak_l;
    float master_peak_r;
    float master_rms_l;
    float master_rms_r;
    float master_peak_db_l;
    float master_peak_db_r;
    float limiter_gain_reduction_db;
    float reserved_f;
    float track_peak[TUNNER_ENGINE_MAX_TRACKS];
    float bus_peak[TUNNER_ENGINE_MAX_BUSES];
} TunnerEngineMeters;

/**
 * Callback opcional de fuente nativa pull por pista (sin asignaciones ni bloqueos).
 */
typedef void (*TunnerTrackPullCallback)(
    void* user_data,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    uint32_t sample_rate
);

typedef struct TunnerAudioEngine TunnerAudioEngine;

/**
 * Crea e inicializa el motor de audio preasignando toda la memoria del grafo.
 */
TUNNER_ENGINE_EXPORT TunnerAudioEngine* tunner_engine_create(
    uint32_t sample_rate,
    uint32_t block_size
);

/**
 * Detiene el dispositivo de hardware si esta activo y libera la memoria del motor.
 */
TUNNER_ENGINE_EXPORT void tunner_engine_destroy(TunnerAudioEngine* engine);

/**
 * Indica si el binario fue compilado con soporte miniaudio.h (1 si disponible, 0 si no).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_has_miniaudio(void);

/**
 * Inicia el dispositivo full-duplex de miniaudio (2 canales entrada, 2 canales salida float32).
 * Retorna 0 en exito o codigo negativo de miniaudio en fallo (ej. CI sin hardware de audio).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_duplex(TunnerAudioEngine* engine);

/**
 * Detiene y cierra el dispositivo full-duplex de miniaudio de forma segura.
 */
TUNNER_ENGINE_EXPORT void tunner_engine_stop_duplex(TunnerAudioEngine* engine);

/**
 * Retorna 1 si el dispositivo full-duplex esta activo, 0 en caso contrario.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_is_running(const TunnerAudioEngine* engine);

/**
 * Encola un comando en la cola SPSC lock-free Dart -> C.
 * Retorna 0 en exito, -1 si parametros invalidos, -2 si cola llena (desbordamiento registrado).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_enqueue_command(
    TunnerAudioEngine* engine,
    const TunnerEngineCommand* cmd
);

/**
 * Encola un comando pasando campos escalares directamente desde Dart FFI.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_enqueue_scalar(
    TunnerAudioEngine* engine,
    uint32_t type,
    uint32_t target_id,
    uint32_t aux_id,
    uint32_t value_u1,
    float value_f1,
    float value_f2
);

/**
 * Registra un callback pull nativo para una pista especifica (fuera del callback de audio).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_pull_callback(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback callback,
    void* user_data
);

/**
 * Escribe muestras PCM estereo en el anillo SPSC preasignado de una pista (sin malloc).
 * Retorna el numero de tramas escritas o codigo negativo si los parametros son invalidos.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_write_track_pcm(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    const float* left,
    const float* right,
    uint32_t frame_count
);

/**
 * Lee muestras capturadas por la entrada duplex desde el anillo SPSC de captura.
 * Retorna el numero de tramas leidas.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_capture_pcm(
    TunnerAudioEngine* engine,
    float* out_left,
    float* out_right,
    uint32_t max_frames
);

/**
 * Habilita (1) o deshabilita (0) la captura SPSC lock-free de la salida
 * final del bus maestro. Al habilitar reinicia los indices del anillo.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_master_capture_enabled(
    TunnerAudioEngine* engine,
    int32_t enabled
);

/**
 * Lee tramas estereo renderizadas del bus maestro desde el anillo SPSC
 * de captura maestra. Retorna el numero de tramas leidas.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_master_pcm(
    TunnerAudioEngine* engine,
    float* out_left,
    float* out_right,
    uint32_t max_frames
);

/**
 * Funcion pura y determinista del grafo pull:
 * Drena la cola SPSC -> Fuentes -> Pistas (dB, rampas, pan constante, sends, mute/solo)
 * -> Buses (float) -> Master (dB, rampa, limitador look-ahead) -> Medidores compartidos.
 * Cero asignaciones dinamicas y cero bloqueos.
 *
 * @param engine Instancia del motor.
 * @param capture_in Opcional: entrada estereo intercalada de captura (puede ser NULL).
 * @param stereo_out Salida estereo intercalada de longitud frame_count * 2.
 * @param frame_count Cantidad de tramas estereo a renderizar.
 */
TUNNER_ENGINE_EXPORT void tunner_engine_render_block(
    TunnerAudioEngine* engine,
    const float* capture_in,
    float* stereo_out,
    uint32_t frame_count
);

/**
 * Variante planar de tunner_engine_render_block para invocacion directa desde pruebas y buffers separados.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_render_block_planar(
    TunnerAudioEngine* engine,
    const float* cap_left,
    const float* cap_right,
    float* out_left,
    float* out_right,
    uint32_t frame_count
);

/**
 * Retorna el puntero inmutable a la estructura de medidores en memoria compartida.
 */
TUNNER_ENGINE_EXPORT const TunnerEngineMeters* tunner_engine_get_meters_ptr(
    const TunnerAudioEngine* engine
);

/**
 * Toma una instantanea consistente de medidores hacia out_meters (0 en exito, -1 si invalido).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_meters(
    const TunnerAudioEngine* engine,
    TunnerEngineMeters* out_meters
);

/**
 * Retorna la capacidad configurada de la cola de comandos SPSC.
 */
TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_command_queue_capacity(void);

/**
 * Retorna el retardo look-ahead activo del limitador master en muestras.
 */
TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_lookahead_samples(
    const TunnerAudioEngine* engine
);

/**
 * Retorna el puntero al secuenciador sample-accurate embebido en el motor.
 */
TUNNER_ENGINE_EXPORT TunnerSequencer* tunner_engine_get_sequencer(
    TunnerAudioEngine* engine
);

/**
 * Configura el tipo de fuente de una pista (incluyendo TUNNER_SOURCE_METRONOME y TUNNER_SOURCE_SEQUENCER).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_source_type(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t source_type
);

/**
 * Consulta si una pista tiene el modo loop habilitado (0 por defecto: loop=false).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_track_loop(
    const TunnerAudioEngine* engine,
    uint32_t track_index
);

/**
 * Carga un buffer estereo finito en la pista (fuera del callback real-time).
 * loop_enabled=0 por defecto para reproduccion unica sin bucle.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_load_track_buffer(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    const float* left,
    const float* right,
    uint32_t frame_count,
    uint32_t loop_enabled
);

/**
 * Desplaza el cabezal de reproduccion de una pista cargada por buffer.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_seek_track(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t frame_pos
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_AUDIO_ENGINE_H */
