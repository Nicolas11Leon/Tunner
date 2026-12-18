#ifndef TUNNER_SF2_BANK_INTERNAL_H
#define TUNNER_SF2_BANK_INTERNAL_H

#include "tunner_sf2_bank.h"

#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>

#define TUNNER_SF2_BANK_CMD_MASK (TUNNER_SF2_BANK_CMD_QUEUE_CAPACITY - 1u)
#define TUNNER_SF2_BANK_RETIRE_CAPACITY 64u
#define TUNNER_SF2_BANK_RETIRE_MASK (TUNNER_SF2_BANK_RETIRE_CAPACITY - 1u)

#if defined(__GNUC__) || defined(__clang__)
    #define TUNNER_SF2_BANK_INTERNAL __attribute__((visibility("hidden")))
#else
    #define TUNNER_SF2_BANK_INTERNAL
#endif

typedef void (*TunnerTrackPullDetachCallback)(void* user_data);

extern TUNNER_SF2_BANK_INTERNAL int32_t _tunner_engine_set_track_pull_callback_ex(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback callback,
    void* user_data,
    TunnerTrackPullDetachCallback on_detach
);

extern TUNNER_SF2_BANK_INTERNAL int32_t _tunner_engine_detach_track_pull_callback_if_match(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    TunnerTrackPullCallback expected_callback,
    void* expected_user_data
);

typedef enum TunnerSf2BankCmdType {
    TUNNER_SF2_BANK_CMD_SET_SLOT = 0,
    TUNNER_SF2_BANK_CMD_SET_CHANNEL_SLOT = 1,
    TUNNER_SF2_BANK_CMD_NOTE_ON = 2,
    TUNNER_SF2_BANK_CMD_NOTE_OFF = 3,
    TUNNER_SF2_BANK_CMD_NOTE_OFF_ALL = 4,
    TUNNER_SF2_BANK_CMD_RESET = 5,
    TUNNER_SF2_BANK_CMD_SET_SAMPLE_RATE = 6,
    TUNNER_SF2_BANK_CMD_SET_GLOBAL_GAIN_DB = 7
} TunnerSf2BankCmdType;

typedef struct TunnerSf2BankCmd {
    uint32_t type;
    int32_t slot_or_channel;
    int32_t arg_a;
    int32_t arg_b;
    uint32_t value_u32;
    float value_f32;
    TunnerSf2Synth* synth_ptr;
} TunnerSf2BankCmd;

typedef struct TunnerSf2BankCmdQueue {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    TunnerSf2BankCmd slots[TUNNER_SF2_BANK_CMD_QUEUE_CAPACITY];
} TunnerSf2BankCmdQueue;

typedef struct TunnerSf2BankRetireQueue {
    atomic_uint_least32_t write_idx;
    atomic_uint_least32_t read_idx;
    TunnerSf2Synth* items[TUNNER_SF2_BANK_RETIRE_CAPACITY];
} TunnerSf2BankRetireQueue;

struct TunnerSf2Bank {
    TunnerSf2Synth* rt_slots[TUNNER_SF2_BANK_MAX_SLOTS];
    TunnerSf2Synth* ctrl_slots[TUNNER_SF2_BANK_MAX_SLOTS];
    int32_t rt_channel_slots[TUNNER_SF2_BANK_MIDI_CHANNELS];
    int32_t ctrl_channel_slots[TUNNER_SF2_BANK_MIDI_CHANNELS];
    atomic_uint_least32_t sample_rate;
    uint32_t rt_sample_rate;
    int32_t max_voices_per_slot;
    float ctrl_global_gain_db;
    float rt_global_gain_db;
    atomic_int_least32_t active_voices;
    atomic_uint_least64_t dropped_commands;
    TunnerAudioEngine* attached_engine;
    uint32_t attached_track_index;
    atomic_int is_attached;
    TunnerSf2BankCmdQueue cmd_queue;
    TunnerSf2BankRetireQueue retire_queue;
};

static inline int tunner_sf2_bank_is_attached(const TunnerSf2Bank* bank) {
    return atomic_load_explicit(&bank->is_attached, memory_order_acquire) != 0;
}

static inline int tunner_sf2_bank_valid_slot(int32_t slot_index) {
    return slot_index >= 0 && slot_index < TUNNER_SF2_BANK_MAX_SLOTS;
}

static inline int tunner_sf2_bank_valid_channel(int32_t channel) {
    return channel >= 0 && channel < TUNNER_SF2_BANK_MIDI_CHANNELS;
}

static inline int32_t tunner_sf2_bank_resolve_slot(
    const int32_t* channel_map,
    int32_t channel
) {
    if (!tunner_sf2_bank_valid_channel(channel)) {
        return 0;
    }
    const int32_t assigned = channel_map[channel];
    if (tunner_sf2_bank_valid_slot(assigned)) {
        return assigned;
    }
    return 0;
}

static inline void tunner_sf2_bank_on_engine_detach(void* user_data) {
    TunnerSf2Bank* bank = (TunnerSf2Bank*)user_data;
    if (bank == NULL) {
        return;
    }
    bank->attached_engine = NULL;
    bank->attached_track_index = 0u;
    atomic_store_explicit(&bank->is_attached, 0, memory_order_release);
}

static inline void tunner_sf2_bank_publish_active_voices(TunnerSf2Bank* bank) {
    int32_t total = 0;
    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            const int32_t v = tunner_sf2_active_voice_count(bank->rt_slots[i]);
            if (v > 0) {
                total += v;
            }
        }
    }
    atomic_store_explicit(&bank->active_voices, total, memory_order_release);
}

int32_t _tunner_sf2_bank_enqueue_cmd(
    TunnerSf2Bank* bank,
    uint32_t type,
    int32_t slot_or_channel,
    int32_t arg_a,
    int32_t arg_b,
    uint32_t value_u32,
    float value_f32,
    TunnerSf2Synth* synth_ptr
);

void _tunner_sf2_bank_pull_callback(
    void* user_data,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    uint32_t sample_rate
);

#endif /* TUNNER_SF2_BANK_INTERNAL_H */
