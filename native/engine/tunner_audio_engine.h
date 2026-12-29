#ifndef TUNNER_AUDIO_ENGINE_H
#define TUNNER_AUDIO_ENGINE_H

#include <stddef.h>
#include <stdint.h>
#include "tunner_sequencer.h"
#include "tunner_dj_fx.h"
#include "tunner_dj_beat_fx.h"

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
/* Orden de delay, Beat FX o tempo a una pista que no tiene ese efecto. */
#define TUNNER_ENGINE_ERR_TRACK_WITHOUT_FX (-7)
#define TUNNER_ENGINE_LIMITER_MAX_LOOKAHEAD 512
#define TUNNER_ENGINE_MAX_POLY_VOICES 32
#define TUNNER_ENGINE_MAX_CLIP_SLOTS 32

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
/* Sidechain ranges/defaults are documented in DOC-DSP-06-2026-001. */
#define TUNNER_ENGINE_SIDECHAIN_MIN_THRESHOLD_DB (-60.0f)
#define TUNNER_ENGINE_SIDECHAIN_MAX_THRESHOLD_DB (0.0f)
#define TUNNER_ENGINE_SIDECHAIN_DEFAULT_THRESHOLD_DB (-18.0f)
#define TUNNER_ENGINE_SIDECHAIN_MIN_RATIO (1.0f)
#define TUNNER_ENGINE_SIDECHAIN_MAX_RATIO (20.0f)
#define TUNNER_ENGINE_SIDECHAIN_DEFAULT_RATIO (4.0f)
#define TUNNER_ENGINE_SIDECHAIN_MIN_ATTACK_MS (0.1f)
#define TUNNER_ENGINE_SIDECHAIN_MAX_ATTACK_MS (100.0f)
#define TUNNER_ENGINE_SIDECHAIN_DEFAULT_ATTACK_MS (10.0f)
#define TUNNER_ENGINE_SIDECHAIN_MIN_RELEASE_MS (10.0f)
#define TUNNER_ENGINE_SIDECHAIN_MAX_RELEASE_MS (2000.0f)
#define TUNNER_ENGINE_SIDECHAIN_DEFAULT_RELEASE_MS (180.0f)

typedef enum TunnerSourceType {
    TUNNER_SOURCE_NONE = 0,
    TUNNER_SOURCE_SINE = 1,
    TUNNER_SOURCE_PCM_RING = 2,
    TUNNER_SOURCE_CAPTURE_INPUT = 3,
    TUNNER_SOURCE_CALLBACK = 4,
    TUNNER_SOURCE_METRONOME = 5,
    TUNNER_SOURCE_SEQUENCER = 6,
    TUNNER_SOURCE_DECK_BUFFER = 7,
    TUNNER_SOURCE_SYNTH_POLY = 8,
    TUNNER_SOURCE_PCM_CLIPS = 9,
    TUNNER_SOURCE_DRONE_CLIP = 10,
    TUNNER_SOURCE_TIMELINE_CLIP = 11
} TunnerSourceType;

typedef enum TunnerFileStreamState {
    TUNNER_FILE_STREAM_IDLE = 0,
    TUNNER_FILE_STREAM_RUNNING = 1,
    TUNNER_FILE_STREAM_EOF = 2,
    TUNNER_FILE_STREAM_ERROR = 3,
    TUNNER_FILE_STREAM_STOPPED = 4,
    TUNNER_FILE_STREAM_PAUSED = 5
} TunnerFileStreamState;

typedef enum TunnerClipCategory {
    TUNNER_CLIP_CAT_SFX_NOTE = 0,
    TUNNER_CLIP_CAT_DRONE = 1,
    TUNNER_CLIP_CAT_TIMELINE = 2,
    TUNNER_CLIP_CAT_CHANNEL = 3
} TunnerClipCategory;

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
    TUNNER_CMD_SET_BUS_REVERB_MIX = 22,
    TUNNER_CMD_TRIGGER_NOTE = 23,
    TUNNER_CMD_STOP_POLY_NOTES = 24,
    TUNNER_CMD_SET_TRACK_PAUSED = 25,
    TUNNER_CMD_SET_MASTER_EQ_BAND = 26,
    TUNNER_CMD_SET_MASTER_EQ_BYPASS = 27,
    TUNNER_CMD_SET_MASTER_COMP_THRESHOLD = 28,
    TUNNER_CMD_SET_MASTER_COMP_RATIO = 29,
    TUNNER_CMD_SET_MASTER_COMP_BYPASS = 30,
    TUNNER_CMD_SET_MASTER_MONO = 31,
    /* Minimum transition duration in ms; invalid values are ignored. */
    TUNNER_CMD_SET_DEZIPPER_MS = 32,
    TUNNER_CMD_SET_TRACK_SOURCE = 33,
    TUNNER_CMD_SET_TRACK_BINAURAL_PANNER = 34,
    TUNNER_CMD_SET_TRACK_SIDECHAIN_ROUTE = 35,
    TUNNER_CMD_SET_TRACK_SIDECHAIN_DYNAMICS = 36,
    TUNNER_CMD_SET_TRACK_SIDECHAIN_TIMES = 37,
    TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND = 38,
    TUNNER_CMD_SET_TRACK_BEAT_FX = 39,
    TUNNER_CMD_SET_TRACK_BEAT_FX_TIMING = 40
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

/** Configuración C11 y periodo de playback reportado por el backend, no latencia acústica. */
typedef struct TunnerEngineLatencyInfo {
    uint32_t configured_sample_rate;
    uint32_t configured_block_frames;
    uint32_t playback_sample_rate;
    uint32_t playback_period_frames;
    uint32_t playback_available;
} TunnerEngineLatencyInfo;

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

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_playback_device_count(void);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_playback_device_info(uint32_t index, char* out_name, uint32_t max_name_len, char* out_id, uint32_t max_id_len);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_capture_device_count(void);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_capture_device_info(uint32_t index, char* out_name, uint32_t max_name_len, char* out_id, uint32_t max_id_len);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_reconfigure(TunnerAudioEngine* engine, uint32_t sample_rate, uint32_t block_size);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_select_output_device(TunnerAudioEngine* engine, const char* device_id);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_select_input_device(TunnerAudioEngine* engine, const char* device_id);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_selected_input_device(const TunnerAudioEngine* engine, char* out_id, uint32_t max_len);
/* Enable the stereo split matrix and select pre-fader tracks by bit index. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_split_cue(
    TunnerAudioEngine* engine, uint32_t enabled, uint32_t track_mask
);
TUNNER_ENGINE_EXPORT int32_t tunner_engine_select_cue_output_device(TunnerAudioEngine* engine, const char* device_id);

/**
 * Inicia el dispositivo full-duplex de miniaudio (2 canales entrada, 2 canales salida float32).
 * Retorna 0 en exito o codigo negativo de miniaudio en fallo (ej. CI sin hardware de audio).
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_duplex(TunnerAudioEngine* engine);

/** Inicia el dispositivo playback-only sin abrir captura de audio. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_playback(TunnerAudioEngine* engine);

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
 * Retorna 0 en exito, -1 si parametros invalidos, -2 si cola llena (desbordamiento registrado),
 * TUNNER_ENGINE_ERR_TRACK_WITHOUT_FX si la pista no tiene el efecto de la orden.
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

/** Inicia decodificación local en segundo plano al ring acotado de la pista. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_file_stream(
    TunnerAudioEngine* engine, uint32_t track_index, const char* file_path
);
/** Solicita stop, une el productor y libera recursos fuera del callback. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_file_stream(
    TunnerAudioEngine* engine, uint32_t track_index
);
/** Devuelve un valor TunnerFileStreamState. */
TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_file_stream_state(
    const TunnerAudioEngine* engine, uint32_t track_index
);
/** Frames PCM actualmente retenidos en el ring SPSC de la pista. */
TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_file_stream_buffered_frames(
    const TunnerAudioEngine* engine, uint32_t track_index
);
/** Analyzes local-file tempo in bounded chunks; returns 1 when BPM is reliable.
 * Waveform capacity >= 288 floats is required. Capacity >= 4608 returns
 * 1536 RGB buckets for 16x zoom, otherwise 96 buckets are written.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_analyze_file_tempo(
    const char* file_path,
    double* out_bpm,
    uint64_t* out_duration_frames,
    uint32_t* out_sample_rate,
    float* out_waveform_summary,
    uint32_t waveform_capacity
);
/** Reads up to three one-second mono windows at 22050 Hz for key analysis.
 * Output capacity must be at least 66150 floats. Returns frames or a negative error.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_file_key_samples(
    const char* file_path, float* output, uint32_t capacity
);
/** Sets a half-open loop region in source frames. Disable with enabled = 0.
 * For streaming, seek after changing the region to flush prefetched frames.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_loop_region(
    TunnerAudioEngine* engine, uint32_t track_index,
    uint64_t start_frame, uint64_t end_frame, uint32_t enabled
);
/** Solicita seek absoluto en frames PCM; el worker lo aplica sin bloquear render. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_seek_file_stream(
    TunnerAudioEngine* engine, uint32_t track_index, uint64_t frame
);
/** Habilita o deshabilita loop al alcanzar EOF en un stream de archivo. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_file_stream_loop(
    TunnerAudioEngine* engine, uint32_t track_index, uint32_t enabled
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
 * @return 0 si pinta, -1 si un argumento no es valido, -4 si el dispositivo ya pinta este grafo.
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

/** Lee una vez un snapshot de configuración/período; -1 si no es consistente. */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_latency_info(
    const TunnerAudioEngine* engine,
    TunnerEngineLatencyInfo* out_info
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
 * Indica si el modo multibanda LR4 del limitador master esta activo (1) o no (0).
 */
TUNNER_ENGINE_EXPORT uint32_t tunner_engine_is_limiter_multiband_enabled(
    const TunnerAudioEngine* engine
);

/**
 * Retorna el numero de correcciones de techo aplicadas por el guard comun multibanda.
 */
TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_limiter_guard_corrections(
    const TunnerAudioEngine* engine
);

/**
 * Retorna el puntero al secuenciador sample-accurate embebido en el motor.
 */
TUNNER_ENGINE_EXPORT TunnerSequencer* tunner_engine_get_sequencer(
    TunnerAudioEngine* engine
);

/**
 * Configura el tipo de fuente de una pista (incluyendo metrónomo, secuenciador,
 * sintetizador polifonico y clips PCM en RAM).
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

/**
 * Dispara una nota armonica polifonica de duracion y frecuencia arbitraria sobre
 * el banco interno de 32 voces (TUNNER_SOURCE_SYNTH_POLY), sin asignaciones en RT.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_trigger_note(
    TunnerAudioEngine* engine,
    float frequency_hz,
    uint32_t duration_ms,
    float gain
);

/**
 * Detiene con liberacion suave todas las voces polifonicas activas de TUNNER_SOURCE_SYNTH_POLY.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_poly_notes(
    TunnerAudioEngine* engine
);

/**
 * Pausa (1) o reanuda (0) la reproduccion de una pista.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_track_paused(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t paused
);

/**
 * Carga y reproduce un buffer PCM en RAM en un slot libre del pool de clips,
 * sin archivos temporales y con remuestreo lineal hacia sample_rate del motor.
 * Retorna el indice de slot [0..31] en exito o codigo negativo en error.
 */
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
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_clip_slot(
    TunnerAudioEngine* engine,
    uint32_t slot_id
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_clips_by_category(
    TunnerAudioEngine* engine,
    uint32_t category
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_all_clips(
    TunnerAudioEngine* engine
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_pause_clip_slot(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    uint32_t paused
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_clip_gain(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    float gain
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_clip_playback_rate(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    float rate
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_seek_clip_slot(
    TunnerAudioEngine* engine,
    uint32_t slot_id,
    uint32_t frame_pos
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_is_clip_slot_active(
    const TunnerAudioEngine* engine,
    uint32_t slot_id
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_active_clip_count(
    const TunnerAudioEngine* engine
);

TUNNER_ENGINE_EXPORT int32_t tunner_engine_get_active_synth_voice_count(
    const TunnerAudioEngine* engine
);

/**
 * Decodifica un archivo de audio comprimido o WAV (MP3, FLAC, OGV/Vorbis, WAV) en-proceso
 * usando miniaudio ma_decoder a PCM estereo flotante 32-bit a 48000 Hz.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_decode_file(
    const char* file_path,
    float** out_left,
    float** out_right,
    uint32_t* out_frame_count,
    uint32_t* out_sample_rate
);

/**
 * Decodifica bytes en memoria de audio comprimido o WAV (MP3, FLAC, OGV/Vorbis, WAV) en-proceso
 * usando miniaudio ma_decoder a PCM estereo flotante 32-bit a 48000 Hz.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_decode_memory(
    const void* data,
    size_t data_size,
    float** out_left,
    float** out_right,
    uint32_t* out_frame_count,
    uint32_t* out_sample_rate
);

/**
 * Libera un buffer alocado por el motor nativo.
 */
TUNNER_ENGINE_EXPORT void tunner_engine_free_buffer(float* ptr);

TUNNER_ENGINE_EXPORT double tunner_engine_get_clip_playhead(
    const TunnerAudioEngine* engine,
    uint32_t slot_id
);

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_clip_state(
    const TunnerAudioEngine* engine,
    uint32_t slot_id
);

typedef enum TunnerOfflineWavFormat {
    TUNNER_WAV_PCM16 = 16,
    TUNNER_WAV_PCM24 = 24,
    TUNNER_WAV_IEEE_FLOAT32 = 32
} TunnerOfflineWavFormat;

/**
 * Renders `frame_count` stereo frames offline directly from the C11 audio graph
 * (same DSP, FX, mixer, buses, and master limiter) without sleeping on a hardware
 * audio device. Rejects calls while real-time hardware playback is active (-4).
 *
 * @param engine Engine instance.
 * @param out_left Non-null planar left output buffer of length `frame_count`.
 * @param out_right Non-null planar right output buffer of length `frame_count`.
 * @param frame_count Number of stereo frames to render (> 0).
 * @param track_mask 0 for full master mix, or bitmask `(1u << track)` for stem isolation.
 * @return 0 on success, -1 on invalid arguments, -4 if real-time device is running.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_render_offline_block(
    TunnerAudioEngine* engine,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    uint32_t track_mask
);

/**
 * Bounces `total_frames` from the C11 audio graph directly to a RIFF/WAVE file
 * faster than real-time using the exact same DSP/FX/mixer/limiter graph.
 *
 * @param engine Engine instance (must not be running a hardware RT device).
 * @param wav_path Destination RIFF/WAVE file path (UTF-8).
 * @param total_frames Number of stereo frames to render (> 0).
 * @param block_frames Render chunk size in frames (0 uses `engine->block_size`).
 * @param track_mask 0 for full master mix, or bitmask `(1u << track)` for stem isolation.
 * @param bits_per_sample 16 (PCM16), 24 (PCM24), or 32 (IEEE float32).
 * @return 0 on success, -1 on invalid args, -2 on file I/O error, -4 if RT device is running.
 */
TUNNER_ENGINE_EXPORT int32_t tunner_engine_bounce_to_wav(
    TunnerAudioEngine* engine,
    const char* wav_path,
    uint64_t total_frames,
    uint32_t block_frames,
    uint32_t track_mask,
    uint32_t bits_per_sample
);
TUNNER_ENGINE_EXPORT void tunner_engine_set_aec_enabled(
    TunnerAudioEngine* engine,
    int enabled
);
TUNNER_ENGINE_EXPORT int tunner_engine_get_aec_enabled(
    const TunnerAudioEngine* engine
);
TUNNER_ENGINE_EXPORT void tunner_engine_set_aec_params(
    TunnerAudioEngine* engine,
    float step_size,
    float dtd_threshold
);
TUNNER_ENGINE_EXPORT void tunner_engine_reset_aec(TunnerAudioEngine* engine);
TUNNER_ENGINE_EXPORT float tunner_engine_get_aec_erle_db(
    const TunnerAudioEngine* engine
);
#ifdef __cplusplus
}
#endif

#endif /* TUNNER_AUDIO_ENGINE_H */
