#include "tunner_sf2_bank_internal.h"

#include <math.h>
#include <string.h>

static void tunner_sf2_bank_push_retired_rt(
    TunnerSf2Bank* bank,
    TunnerSf2Synth* old
) {
    if (old == NULL) {
        return;
    }
    const uint32_t write_idx =
        atomic_load_explicit(&bank->retire_queue.write_idx, memory_order_relaxed);
    const uint32_t read_idx =
        atomic_load_explicit(&bank->retire_queue.read_idx, memory_order_acquire);
    if ((write_idx - read_idx) >= TUNNER_SF2_BANK_RETIRE_CAPACITY) {
        return;
    }
    bank->retire_queue.items[write_idx & TUNNER_SF2_BANK_RETIRE_MASK] = old;
    atomic_store_explicit(
        &bank->retire_queue.write_idx,
        write_idx + 1u,
        memory_order_release
    );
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
) {
    if (bank == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const uint32_t write_idx =
        atomic_load_explicit(&bank->cmd_queue.write_idx, memory_order_relaxed);
    const uint32_t read_idx =
        atomic_load_explicit(&bank->cmd_queue.read_idx, memory_order_acquire);
    if ((write_idx - read_idx) >= TUNNER_SF2_BANK_CMD_QUEUE_CAPACITY) {
        atomic_fetch_add_explicit(
            &bank->dropped_commands,
            1u,
            memory_order_relaxed
        );
        return TUNNER_SF2_ERR_QUEUE_FULL;
    }

    TunnerSf2BankCmd* cmd =
        &bank->cmd_queue.slots[write_idx & TUNNER_SF2_BANK_CMD_MASK];
    cmd->type = type;
    cmd->slot_or_channel = slot_or_channel;
    cmd->arg_a = arg_a;
    cmd->arg_b = arg_b;
    cmd->value_u32 = value_u32;
    cmd->value_f32 = value_f32;
    cmd->synth_ptr = synth_ptr;

    atomic_store_explicit(
        &bank->cmd_queue.write_idx,
        write_idx + 1u,
        memory_order_release
    );
    return TUNNER_SF2_OK;
}

static void tunner_sf2_bank_apply_cmd_rt(
    TunnerSf2Bank* bank,
    const TunnerSf2BankCmd* cmd
) {
    switch (cmd->type) {
        case TUNNER_SF2_BANK_CMD_SET_SLOT: {
            const int32_t slot = cmd->slot_or_channel;
            if (tunner_sf2_bank_valid_slot(slot)) {
                TunnerSf2Synth* old = bank->rt_slots[slot];
                bank->rt_slots[slot] = cmd->synth_ptr;
                if (bank->rt_slots[slot] != NULL) {
                    (void)tunner_sf2_set_sample_rate(
                        bank->rt_slots[slot],
                        bank->rt_sample_rate
                    );
                    (void)tunner_sf2_set_global_gain_db(
                        bank->rt_slots[slot],
                        bank->rt_global_gain_db
                    );
                }
                tunner_sf2_bank_push_retired_rt(bank, old);
            }
            break;
        }
        case TUNNER_SF2_BANK_CMD_SET_CHANNEL_SLOT: {
            const int32_t ch = cmd->slot_or_channel;
            if (tunner_sf2_bank_valid_channel(ch)) {
                bank->rt_channel_slots[ch] = cmd->arg_a;
            }
            break;
        }
        case TUNNER_SF2_BANK_CMD_NOTE_ON: {
            const int32_t slot = tunner_sf2_bank_resolve_slot(
                bank->rt_channel_slots,
                cmd->slot_or_channel
            );
            TunnerSf2Synth* s = bank->rt_slots[slot];
            if (s != NULL) {
                (void)tunner_sf2_note_on(
                    s,
                    cmd->arg_a,
                    cmd->arg_b,
                    (int32_t)cmd->value_u32,
                    cmd->value_f32
                );
            }
            break;
        }
        case TUNNER_SF2_BANK_CMD_NOTE_OFF: {
            const int32_t slot = tunner_sf2_bank_resolve_slot(
                bank->rt_channel_slots,
                cmd->slot_or_channel
            );
            TunnerSf2Synth* s = bank->rt_slots[slot];
            if (s != NULL) {
                (void)tunner_sf2_note_off(
                    s,
                    cmd->arg_a,
                    cmd->arg_b,
                    (int32_t)cmd->value_u32
                );
            }
            break;
        }
        case TUNNER_SF2_BANK_CMD_NOTE_OFF_ALL:
            for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
                if (bank->rt_slots[i] != NULL) {
                    tunner_sf2_note_off_all(bank->rt_slots[i]);
                }
            }
            break;
        case TUNNER_SF2_BANK_CMD_RESET:
            for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
                if (bank->rt_slots[i] != NULL) {
                    tunner_sf2_reset(bank->rt_slots[i]);
                }
            }
            break;
        case TUNNER_SF2_BANK_CMD_SET_SAMPLE_RATE:
            if (cmd->value_u32 > 0u) {
                bank->rt_sample_rate = cmd->value_u32;
                atomic_store_explicit(
                    &bank->sample_rate,
                    cmd->value_u32,
                    memory_order_release
                );
                for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
                    if (bank->rt_slots[i] != NULL) {
                        (void)tunner_sf2_set_sample_rate(
                            bank->rt_slots[i],
                            cmd->value_u32
                        );
                    }
                }
            }
            break;
        case TUNNER_SF2_BANK_CMD_SET_GLOBAL_GAIN_DB:
            bank->rt_global_gain_db = cmd->value_f32;
            for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
                if (bank->rt_slots[i] != NULL) {
                    (void)tunner_sf2_set_global_gain_db(
                        bank->rt_slots[i],
                        cmd->value_f32
                    );
                }
            }
            break;
        default:
            break;
    }
}

static void tunner_sf2_bank_drain_cmd_queue(TunnerSf2Bank* bank) {
    uint32_t read_idx =
        atomic_load_explicit(&bank->cmd_queue.read_idx, memory_order_relaxed);
    const uint32_t write_idx =
        atomic_load_explicit(&bank->cmd_queue.write_idx, memory_order_acquire);

    while (read_idx != write_idx) {
        const TunnerSf2BankCmd cmd =
            bank->cmd_queue.slots[read_idx & TUNNER_SF2_BANK_CMD_MASK];
        tunner_sf2_bank_apply_cmd_rt(bank, &cmd);
        read_idx++;
    }

    atomic_store_explicit(
        &bank->cmd_queue.read_idx,
        read_idx,
        memory_order_release
    );
}

void _tunner_sf2_bank_pull_callback(
    void* user_data,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    uint32_t sample_rate
) {
    if (out_left == NULL || out_right == NULL || frame_count == 0u) {
        return;
    }
    TunnerSf2Bank* bank = (TunnerSf2Bank*)user_data;
    if (bank == NULL) {
        memset(out_left, 0, frame_count * sizeof(float));
        memset(out_right, 0, frame_count * sizeof(float));
        return;
    }
    if (sample_rate > 0u && sample_rate != bank->rt_sample_rate) {
        bank->rt_sample_rate = sample_rate;
        atomic_store_explicit(&bank->sample_rate, sample_rate, memory_order_release);
        for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
            if (bank->rt_slots[i] != NULL) {
                (void)tunner_sf2_set_sample_rate(bank->rt_slots[i], sample_rate);
            }
        }
    }
    (void)tunner_sf2_bank_render_planar(bank, out_left, out_right, frame_count, 0);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_note_on(
    TunnerSf2Bank* bank,
    int32_t channel,
    int32_t sf_bank,
    int32_t preset_number,
    int32_t midi_key,
    float velocity
) {
    if (bank == NULL ||
        !tunner_sf2_bank_valid_channel(channel) ||
        midi_key < 0 ||
        midi_key > 127 ||
        !isfinite(velocity) ||
        velocity < 0.0f ||
        velocity > 1.0f) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }

    const int32_t slot =
        tunner_sf2_bank_resolve_slot(bank->ctrl_channel_slots, channel);
    TunnerSf2Synth* s = bank->ctrl_slots[slot];
    if (s == NULL) {
        return TUNNER_SF2_ERR_LOAD_FAILED;
    }
    const int32_t preset_idx =
        tunner_sf2_get_preset_index(s, sf_bank, preset_number);
    if (preset_idx < 0) {
        return preset_idx;
    }

    if (tunner_sf2_bank_is_attached(bank)) {
        return _tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_NOTE_ON,
            channel,
            sf_bank,
            preset_number,
            (uint32_t)midi_key,
            velocity,
            NULL
        );
    }
    const int32_t rc = tunner_sf2_note_on(
        bank->rt_slots[slot],
        sf_bank,
        preset_number,
        midi_key,
        velocity
    );
    tunner_sf2_bank_publish_active_voices(bank);
    return rc;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_note_off(
    TunnerSf2Bank* bank,
    int32_t channel,
    int32_t sf_bank,
    int32_t preset_number,
    int32_t midi_key
) {
    if (bank == NULL ||
        !tunner_sf2_bank_valid_channel(channel) ||
        midi_key < 0 ||
        midi_key > 127) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }

    const int32_t slot =
        tunner_sf2_bank_resolve_slot(bank->ctrl_channel_slots, channel);
    TunnerSf2Synth* s = bank->ctrl_slots[slot];
    if (s == NULL) {
        return TUNNER_SF2_ERR_LOAD_FAILED;
    }
    const int32_t preset_idx =
        tunner_sf2_get_preset_index(s, sf_bank, preset_number);
    if (preset_idx < 0) {
        return preset_idx;
    }

    if (tunner_sf2_bank_is_attached(bank)) {
        return _tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_NOTE_OFF,
            channel,
            sf_bank,
            preset_number,
            (uint32_t)midi_key,
            0.0f,
            NULL
        );
    }
    const int32_t rc = tunner_sf2_note_off(
        bank->rt_slots[slot],
        sf_bank,
        preset_number,
        midi_key
    );
    tunner_sf2_bank_publish_active_voices(bank);
    return rc;
}

TUNNER_ENGINE_EXPORT void tunner_sf2_bank_note_off_all(TunnerSf2Bank* bank) {
    if (bank == NULL) {
        return;
    }
    if (tunner_sf2_bank_is_attached(bank)) {
        (void)_tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_NOTE_OFF_ALL,
            0, 0, 0, 0u, 0.0f, NULL
        );
        return;
    }
    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            tunner_sf2_note_off_all(bank->rt_slots[i]);
        }
    }
    tunner_sf2_bank_publish_active_voices(bank);
}

TUNNER_ENGINE_EXPORT void tunner_sf2_bank_reset(TunnerSf2Bank* bank) {
    if (bank == NULL) {
        return;
    }
    if (tunner_sf2_bank_is_attached(bank)) {
        (void)_tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_RESET,
            0, 0, 0, 0u, 0.0f, NULL
        );
        return;
    }
    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            tunner_sf2_reset(bank->rt_slots[i]);
        }
    }
    tunner_sf2_bank_publish_active_voices(bank);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_active_voice_count(
    const TunnerSf2Bank* bank
) {
    if (bank == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (tunner_sf2_bank_is_attached(bank)) {
        return atomic_load_explicit(&bank->active_voices, memory_order_acquire);
    }
    int32_t total = 0;
    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            const int32_t v = tunner_sf2_active_voice_count(bank->rt_slots[i]);
            if (v > 0) {
                total += v;
            }
        }
    }
    return total;
}

TUNNER_ENGINE_EXPORT uint32_t tunner_sf2_bank_get_sample_rate(
    const TunnerSf2Bank* bank
) {
    if (bank == NULL) {
        return 0u;
    }
    return atomic_load_explicit(&bank->sample_rate, memory_order_acquire);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_set_sample_rate(
    TunnerSf2Bank* bank,
    uint32_t sample_rate
) {
    if (bank == NULL || sample_rate == 0u) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    atomic_store_explicit(&bank->sample_rate, sample_rate, memory_order_release);
    if (tunner_sf2_bank_is_attached(bank)) {
        return _tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_SET_SAMPLE_RATE,
            0, 0, 0, sample_rate, 0.0f, NULL
        );
    }
    bank->rt_sample_rate = sample_rate;
    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            (void)tunner_sf2_set_sample_rate(bank->rt_slots[i], sample_rate);
        }
    }
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_set_global_gain_db(
    TunnerSf2Bank* bank,
    float global_gain_db
) {
    if (bank == NULL || !isfinite(global_gain_db)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    bank->ctrl_global_gain_db = global_gain_db;
    if (tunner_sf2_bank_is_attached(bank)) {
        return _tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_SET_GLOBAL_GAIN_DB,
            0, 0, 0, 0u, global_gain_db, NULL
        );
    }
    bank->rt_global_gain_db = global_gain_db;
    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            (void)tunner_sf2_set_global_gain_db(bank->rt_slots[i], global_gain_db);
        }
    }
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_render_planar(
    TunnerSf2Bank* bank,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    int32_t mix_into_existing
) {
    if (bank == NULL || out_left == NULL || out_right == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (frame_count == 0u) {
        return TUNNER_SF2_OK;
    }

    tunner_sf2_bank_drain_cmd_queue(bank);

    if (mix_into_existing == 0) {
        memset(out_left, 0, frame_count * sizeof(float));
        memset(out_right, 0, frame_count * sizeof(float));
    }

    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            (void)tunner_sf2_render_planar(
                bank->rt_slots[i],
                out_left,
                out_right,
                frame_count,
                1
            );
        }
    }

    tunner_sf2_bank_publish_active_voices(bank);
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_render_interleaved(
    TunnerSf2Bank* bank,
    float* stereo_out,
    uint32_t frame_count,
    int32_t mix_into_existing
) {
    if (bank == NULL || stereo_out == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (frame_count == 0u) {
        return TUNNER_SF2_OK;
    }

    tunner_sf2_bank_drain_cmd_queue(bank);

    if (mix_into_existing == 0) {
        memset(stereo_out, 0, (size_t)frame_count * 2u * sizeof(float));
    }

    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            (void)tunner_sf2_render_interleaved(
                bank->rt_slots[i],
                stereo_out,
                frame_count,
                1
            );
        }
    }

    tunner_sf2_bank_publish_active_voices(bank);
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_attach_to_engine_track(
    TunnerSf2Bank* bank,
    TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (bank == NULL || engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (tunner_sf2_bank_is_attached(bank) && bank->attached_engine != NULL) {
        (void)_tunner_engine_detach_track_pull_callback_if_match(
            bank->attached_engine,
            bank->attached_track_index,
            _tunner_sf2_bank_pull_callback,
            bank
        );
        tunner_sf2_bank_on_engine_detach(bank);
    }
    bank->attached_engine = engine;
    bank->attached_track_index = track_index;
    atomic_store_explicit(&bank->is_attached, 1, memory_order_release);
    const int32_t rc = _tunner_engine_set_track_pull_callback_ex(
        engine,
        track_index,
        _tunner_sf2_bank_pull_callback,
        bank,
        tunner_sf2_bank_on_engine_detach
    );
    if (rc != 0) {
        tunner_sf2_bank_on_engine_detach(bank);
    }
    return rc;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_detach_from_engine_track(
    TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (engine == NULL) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return tunner_engine_set_track_pull_callback(
        engine,
        track_index,
        NULL,
        NULL
    );
}

TUNNER_ENGINE_EXPORT uint64_t tunner_sf2_bank_get_dropped_commands(
    const TunnerSf2Bank* bank
) {
    if (bank == NULL) {
        return 0u;
    }
    return atomic_load_explicit(&bank->dropped_commands, memory_order_relaxed);
}
