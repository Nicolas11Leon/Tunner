#ifndef TUNNER_SEQUENCER_H
#define TUNNER_SEQUENCER_H

#include <stdatomic.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32) || defined(_WIN64)
    #define TUNNER_SEQ_EXPORT __declspec(dllexport)
#else
    #define TUNNER_SEQ_EXPORT __attribute__((visibility("default")))
#endif

/**
 * Capacidades estaticas preasignadas del secuenciador y metronomo.
 * Cero asignaciones dinamicas en tiempo real dentro del callback de audio.
 */
#define TUNNER_SEQ_PPQ 960u
#define TUNNER_SEQ_MAX_TEMPO_EVENTS 256u
#define TUNNER_SEQ_MAX_NOTE_EVENTS 4096u
#define TUNNER_SEQ_MAX_VOICES 32u
#define TUNNER_SEQ_MAX_CLICK_VOICES 4u
#define TUNNER_SEQ_CMD_QUEUE_CAPACITY 512u
#define TUNNER_SEQ_EVENT_RING_CAPACITY 2048u
#define TUNNER_SEQ_MAX_BLOCK_FRAMES 4096u

/**
 * Constantes temporales y DSP documentadas (AGENTS.md 5.3):
 * - TUNNER_SEQ_MIN_BPM / MAX_BPM: Rango operativo [20.0, 300.0] BPM alineado con StudioMasterClockService.
 * - TUNNER_SEQ_A4_HZ / A4_MIDI: Referencia canonica de afinacion 12-TET (La4 = 440.0 Hz, MIDI 69).
 * - TUNNER_SEQ_NOTE_ATTACK_MS: Rampa lineal de ataque de 3.0 ms para suprimir clics de transitorio.
 * - TUNNER_SEQ_NOTE_RELEASE_MS: Rampa lineal de liberacion de 15.0 ms al concluir una nota.
 * - TUNNER_SEQ_PANIC_RELEASE_MS: Rampa rapida de 2.0 ms en pause/stop/seek/loop para evitar saltos.
 * - Woodblock metronome (alineado con PcmWavSynthesizer):
 *   Downbeat 3800 Hz (25 ms, tau_chirp=1.2 ms, tau_decay=1.5 ms),
 *   Offbeat  2800 Hz (18 ms, tau_chirp=1.0 ms, tau_decay=1.2 ms), ataque suave 0.25 ms.
 */
#define TUNNER_SEQ_MIN_BPM 20.0
#define TUNNER_SEQ_MAX_BPM 300.0
#define TUNNER_SEQ_DEFAULT_BPM 120.0
#define TUNNER_SEQ_A4_HZ 440.0
#define TUNNER_SEQ_A4_MIDI 69
#define TUNNER_SEQ_NOTE_ATTACK_MS 3.0f
#define TUNNER_SEQ_NOTE_RELEASE_MS 15.0f
#define TUNNER_SEQ_PANIC_RELEASE_MS 2.0f
#define TUNNER_SEQ_CLICK_ATTACK_MS 0.25

typedef enum TunnerSeqTransportState {
    TUNNER_SEQ_STOPPED = 0,
    TUNNER_SEQ_PLAYING = 1,
    TUNNER_SEQ_PAUSED = 2
} TunnerSeqTransportState;

typedef enum TunnerSeqTempoCurve {
    TUNNER_SEQ_TEMPO_STEP = 0,
    TUNNER_SEQ_TEMPO_LINEAR = 1
} TunnerSeqTempoCurve;

typedef enum TunnerSeqEventType {
    TUNNER_SEQ_EVT_NONE = 0,
    TUNNER_SEQ_EVT_METRONOME_BEAT = 1,
    TUNNER_SEQ_EVT_METRONOME_DOWNBEAT = 2,
    TUNNER_SEQ_EVT_NOTE_ON = 3,
    TUNNER_SEQ_EVT_NOTE_OFF = 4,
    TUNNER_SEQ_EVT_LOOP_WRAP = 5,
    TUNNER_SEQ_EVT_END_OF_SCORE = 6
} TunnerSeqEventType;

typedef enum TunnerSeqCommandType {
    TUNNER_SEQ_CMD_NOP = 0,
    TUNNER_SEQ_CMD_PLAY = 1,
    TUNNER_SEQ_CMD_PAUSE = 2,
    TUNNER_SEQ_CMD_STOP = 3,
    TUNNER_SEQ_CMD_SEEK_SAMPLE = 4,
    TUNNER_SEQ_CMD_SEEK_TICK = 5,
    TUNNER_SEQ_CMD_SET_BPM = 6,
    TUNNER_SEQ_CMD_CLEAR_BPM_OVERRIDE = 7,
    TUNNER_SEQ_CMD_SET_METER = 8,
    TUNNER_SEQ_CMD_SET_METRONOME_ENABLED = 9,
    TUNNER_SEQ_CMD_SET_SCORE_ENABLED = 10,
    TUNNER_SEQ_CMD_SET_LOOP = 11,
    TUNNER_SEQ_CMD_SET_METRONOME_GAIN = 12,
    TUNNER_SEQ_CMD_SET_SCORE_GAIN = 13,
    TUNNER_SEQ_CMD_TRIGGER_CLICK = 14
} TunnerSeqCommandType;

typedef struct TunnerSeqTempoEvent {
    uint64_t tick;
    double quarter_bpm;
    uint32_t curve;
    uint32_t reserved;
} TunnerSeqTempoEvent;

typedef struct TunnerSeqNoteEvent {
    uint64_t start_tick;
    uint64_t duration_ticks;
    uint8_t midi_note;
    uint8_t velocity;
    uint8_t channel;
    uint8_t reserved;
    float gain;
} TunnerSeqNoteEvent;

typedef struct TunnerSeqEmittedEvent {
    uint64_t sample_position;
    uint64_t tick;
    double expected_sample;
    double bpm;
    uint32_t event_type;
    uint32_t measure_index;
    uint32_t beat_index;
    uint8_t midi_note;
    uint8_t velocity;
    uint8_t is_downbeat;
    uint8_t reserved;
} TunnerSeqEmittedEvent;

typedef struct TunnerSeqTransportSnapshot {
    uint64_t sequence;
    uint64_t sample_position;
    uint64_t total_score_ticks;
    double current_tick;
    double current_bpm;
    double beat_phase;
    uint32_t state;
    uint32_t metronome_enabled;
    uint32_t score_enabled;
    uint32_t loop_enabled;
    uint64_t loop_start_tick;
    uint64_t loop_end_tick;
    uint32_t meter_numerator;
    uint32_t meter_denominator;
    uint32_t current_measure;
    uint32_t current_beat;
    uint64_t loop_count;
    uint64_t emitted_event_count;
    uint64_t event_ring_dropped;
    uint64_t cmd_queue_dropped;
} TunnerSeqTransportSnapshot;

typedef struct TunnerSeqCommand {
    uint32_t type;
    uint32_t u1;
    uint32_t u2;
    uint32_t reserved;
    uint64_t u64_1;
    uint64_t u64_2;
    double d1;
} TunnerSeqCommand;

typedef struct TunnerSeqCommandQueue {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    TunnerSeqCommand slots[TUNNER_SEQ_CMD_QUEUE_CAPACITY];
} TunnerSeqCommandQueue;

typedef struct TunnerSeqEventRing {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    TunnerSeqEmittedEvent slots[TUNNER_SEQ_EVENT_RING_CAPACITY];
} TunnerSeqEventRing;

typedef struct TunnerSeqTempoBank {
    uint32_t count;
    TunnerSeqTempoEvent events[TUNNER_SEQ_MAX_TEMPO_EVENTS];
} TunnerSeqTempoBank;

typedef struct TunnerSeqScoreBank {
    uint32_t count;
    uint64_t total_ticks;
    TunnerSeqNoteEvent events[TUNNER_SEQ_MAX_NOTE_EVENTS];
} TunnerSeqScoreBank;

typedef struct TunnerSeqClickVoice {
    uint8_t active;
    uint8_t is_downbeat;
    uint32_t sample_age;
    uint32_t total_samples;
    uint32_t attack_samples;
    double f_start;
    double tau_chirp;
    double tau_decay;
    float gain;
} TunnerSeqClickVoice;

typedef struct TunnerSeqVoice {
    uint8_t active;
    uint8_t releasing;
    uint8_t midi_note;
    uint8_t channel;
    double end_tick;
    double phase;
    double phase_inc;
    float target_amp;
    float env;
    float attack_step;
    float release_step;
    float panic_step;
    uint8_t in_panic;
} TunnerSeqVoice;

typedef struct TunnerSequencer {
    uint32_t sample_rate;
    uint32_t state;
    uint32_t metronome_enabled;
    uint32_t score_enabled;
    float metronome_gain;
    float score_gain;
    float metronome_gain_target, metronome_gain_step;
    float score_gain_target, score_gain_step;
    uint32_t metronome_gain_remaining, score_gain_remaining;

    uint32_t meter_numerator;
    uint32_t meter_denominator;
    uint64_t ticks_per_beat;

    uint32_t loop_enabled;
    uint64_t loop_start_tick;
    uint64_t loop_end_tick;
    uint64_t loop_count;

    uint32_t use_override_bpm;
    double override_bpm;

    uint64_t sample_position;
    double current_tick;
    double current_bpm;
    double beat_phase;

    /* Ancla exacta para evitar deriva acumulada en segmentos constantes y bucles */
    double anchor_sample_f;
    double anchor_tick;
    double timeline_sample_offset;
    uint32_t active_tempo_idx;

    uint64_t last_emitted_beat;
    uint32_t next_event_idx;
    uint64_t emitted_event_count;

    /* Doble buffer sin bloqueos para TempoMap y notas */
    TunnerSeqTempoBank tempo_banks[2];
    atomic_uint_least32_t active_tempo_bank;
    atomic_uint_least32_t pending_tempo_swap;

    TunnerSeqScoreBank score_banks[2];
    atomic_uint_least32_t active_score_bank;
    atomic_uint_least32_t pending_score_swap;

    TunnerSeqCommandQueue cmd_queue;
    TunnerSeqEventRing event_ring;
    atomic_uint_least64_t cmd_queue_dropped;
    atomic_uint_least64_t event_ring_dropped;
    atomic_uint_least64_t snapshot_seq;
    TunnerSeqTransportSnapshot snapshot;

    TunnerSeqClickVoice click_voices[TUNNER_SEQ_MAX_CLICK_VOICES];
    uint32_t next_click_voice;
    TunnerSeqVoice voices[TUNNER_SEQ_MAX_VOICES];

    /* Buffers preasignados para extraccion por el grafo pull */
    float metronome_buf_l[TUNNER_SEQ_MAX_BLOCK_FRAMES];
    float metronome_buf_r[TUNNER_SEQ_MAX_BLOCK_FRAMES];
    float score_buf_l[TUNNER_SEQ_MAX_BLOCK_FRAMES];
    float score_buf_r[TUNNER_SEQ_MAX_BLOCK_FRAMES];
} TunnerSequencer;

/**
 * Inicializa un TunnerSequencer preasignado sin asignaciones dinamicas.
 */
TUNNER_SEQ_EXPORT void tunner_sequencer_init(
    TunnerSequencer* seq,
    uint32_t sample_rate
);

/**
 * Funciones de ciclo de vida independiente para pruebas unitarias directas.
 */
TUNNER_SEQ_EXPORT TunnerSequencer* tunner_sequencer_create(uint32_t sample_rate);
TUNNER_SEQ_EXPORT void tunner_sequencer_destroy(TunnerSequencer* seq);

/**
 * Utilidades puras de TempoMap (equivalentes a TempoMap de Dart en PPQ = 960).
 */
TUNNER_SEQ_EXPORT double tunner_tempo_map_bpm_at_tick(
    const TunnerSeqTempoBank* bank,
    double tick
);
TUNNER_SEQ_EXPORT double tunner_tempo_map_ticks_to_samples(
    const TunnerSeqTempoBank* bank,
    double tick,
    uint32_t sample_rate
);

/**
 * Carga un TempoMap en el doble buffer sin bloquear el hilo de audio.
 */
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_tempo_map(
    TunnerSequencer* seq,
    const TunnerSeqTempoEvent* events,
    uint32_t event_count
);

/**
 * Carga las notas de partitura en el doble buffer sin bloquear el hilo de audio.
 */
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_score_notes(
    TunnerSequencer* seq,
    const TunnerSeqNoteEvent* notes,
    uint32_t note_count,
    uint64_t total_ticks
);

/**
 * Encola comandos lock-free de transporte, BPM double, metro, bucle o ganancias.
 */
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_enqueue_command(
    TunnerSequencer* seq,
    const TunnerSeqCommand* cmd
);

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_play(TunnerSequencer* seq);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_pause(TunnerSequencer* seq);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_stop(TunnerSequencer* seq);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_seek_tick(TunnerSequencer* seq, uint64_t tick);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_seek_sample(TunnerSequencer* seq, uint64_t sample_pos);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_bpm(TunnerSequencer* seq, double bpm);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_clear_bpm_override(TunnerSequencer* seq);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_meter(
    TunnerSequencer* seq,
    uint32_t numerator,
    uint32_t denominator
);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_metronome_enabled(
    TunnerSequencer* seq,
    uint32_t enabled
);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_score_enabled(
    TunnerSequencer* seq,
    uint32_t enabled
);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_metronome_gain(
    TunnerSequencer* seq,
    double linear_gain
);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_score_gain(
    TunnerSequencer* seq,
    double linear_gain
);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_set_loop(
    TunnerSequencer* seq,
    uint32_t enabled,
    uint64_t start_tick,
    uint64_t end_tick
);
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_trigger_click(
    TunnerSequencer* seq,
    uint32_t is_downbeat,
    double linear_gain
);

/**
 * Ruta real-time: procesa exactamente `frame_count` muestras del transporte,
 * metronomo y secuenciador de partitura. Cero malloc/free/locks.
 */
TUNNER_SEQ_EXPORT void tunner_sequencer_process_block(
    TunnerSequencer* seq,
    uint32_t frame_count
);

/**
 * Lectura lock-free de instantanea de transporte y drenado de eventos emitidos.
 */
TUNNER_SEQ_EXPORT int32_t tunner_sequencer_read_snapshot(
    const TunnerSequencer* seq,
    TunnerSeqTransportSnapshot* out_snapshot
);

TUNNER_SEQ_EXPORT int32_t tunner_sequencer_drain_events(
    TunnerSequencer* seq,
    TunnerSeqEmittedEvent* out_events,
    uint32_t max_events
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_SEQUENCER_H */
