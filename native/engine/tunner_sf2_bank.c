#include "tunner_sf2_bank_internal.h"

#include <stdlib.h>

TUNNER_ENGINE_EXPORT TunnerSf2Bank* tunner_sf2_bank_create(
    uint32_t sample_rate,
    int32_t max_voices_per_slot
) {
    TunnerSf2Bank* bank = (TunnerSf2Bank*)calloc(1u, sizeof(TunnerSf2Bank));
    if (bank == NULL) {
        return NULL;
    }
    const uint32_t resolved_sr = sample_rate > 0u ? sample_rate : 44100u;
    const int32_t resolved_voices = max_voices_per_slot > 0
        ? max_voices_per_slot
        : TUNNER_SF2_DEFAULT_MAX_VOICES;

    atomic_init(&bank->sample_rate, resolved_sr);
    bank->rt_sample_rate = resolved_sr;
    bank->max_voices_per_slot = resolved_voices;
    bank->ctrl_global_gain_db = 0.0f;
    bank->rt_global_gain_db = 0.0f;
    atomic_init(&bank->active_voices, 0);
    atomic_init(&bank->dropped_commands, 0u);
    atomic_init(&bank->is_attached, 0);
    atomic_init(&bank->cmd_queue.write_idx, 0u);
    atomic_init(&bank->cmd_queue.read_idx, 0u);
    atomic_init(&bank->retire_queue.write_idx, 0u);
    atomic_init(&bank->retire_queue.read_idx, 0u);

    for (int32_t ch = 0; ch < TUNNER_SF2_BANK_MIDI_CHANNELS; ch++) {
        bank->rt_channel_slots[ch] = TUNNER_SF2_BANK_UNASSIGNED_SLOT;
        bank->ctrl_channel_slots[ch] = TUNNER_SF2_BANK_UNASSIGNED_SLOT;
    }
    return bank;
}

TUNNER_ENGINE_EXPORT void tunner_sf2_bank_reclaim_retired(TunnerSf2Bank* bank) {
    if (bank == NULL) {
        return;
    }
    uint32_t read_idx =
        atomic_load_explicit(&bank->retire_queue.read_idx, memory_order_relaxed);
    const uint32_t write_idx =
        atomic_load_explicit(&bank->retire_queue.write_idx, memory_order_acquire);
    while (read_idx != write_idx) {
        TunnerSf2Synth* old =
            bank->retire_queue.items[read_idx & TUNNER_SF2_BANK_RETIRE_MASK];
        bank->retire_queue.items[read_idx & TUNNER_SF2_BANK_RETIRE_MASK] = NULL;
        if (old != NULL) {
            tunner_sf2_destroy(old);
        }
        read_idx++;
    }
    atomic_store_explicit(
        &bank->retire_queue.read_idx,
        read_idx,
        memory_order_release
    );
}

TUNNER_ENGINE_EXPORT void tunner_sf2_bank_destroy(TunnerSf2Bank* bank) {
    if (bank == NULL) {
        return;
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

    tunner_sf2_bank_reclaim_retired(bank);

    uint32_t read_idx =
        atomic_load_explicit(&bank->cmd_queue.read_idx, memory_order_relaxed);
    const uint32_t write_idx =
        atomic_load_explicit(&bank->cmd_queue.write_idx, memory_order_acquire);
    while (read_idx != write_idx) {
        const TunnerSf2BankCmd cmd =
            bank->cmd_queue.slots[read_idx & TUNNER_SF2_BANK_CMD_MASK];
        if (cmd.type == TUNNER_SF2_BANK_CMD_SET_SLOT && cmd.synth_ptr != NULL) {
            tunner_sf2_destroy(cmd.synth_ptr);
        }
        read_idx++;
    }

    for (int32_t i = 0; i < TUNNER_SF2_BANK_MAX_SLOTS; i++) {
        if (bank->rt_slots[i] != NULL) {
            tunner_sf2_destroy(bank->rt_slots[i]);
            bank->rt_slots[i] = NULL;
        }
        bank->ctrl_slots[i] = NULL;
    }
    free(bank);
}

static int32_t tunner_sf2_bank_commit_slot(
    TunnerSf2Bank* bank,
    int32_t slot_index,
    TunnerSf2Synth* next_synth
) {
    tunner_sf2_bank_reclaim_retired(bank);
    if (next_synth != NULL) {
        (void)tunner_sf2_set_global_gain_db(next_synth, bank->ctrl_global_gain_db);
    }

    if (tunner_sf2_bank_is_attached(bank)) {
        const int32_t rc = _tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_SET_SLOT,
            slot_index,
            0,
            0,
            0u,
            0.0f,
            next_synth
        );
        if (rc != TUNNER_SF2_OK) {
            if (next_synth != NULL) {
                tunner_sf2_destroy(next_synth);
            }
            return rc;
        }
        bank->ctrl_slots[slot_index] = next_synth;
        return TUNNER_SF2_OK;
    }

    if (bank->rt_slots[slot_index] != NULL) {
        tunner_sf2_destroy(bank->rt_slots[slot_index]);
    }
    bank->rt_slots[slot_index] = next_synth;
    bank->ctrl_slots[slot_index] = next_synth;
    tunner_sf2_bank_publish_active_voices(bank);
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_load_slot_from_file(
    TunnerSf2Bank* bank,
    int32_t slot_index,
    const char* sf2_path
) {
    if (bank == NULL || !tunner_sf2_bank_valid_slot(slot_index) ||
        sf2_path == NULL || sf2_path[0] == '\0') {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const uint32_t sr =
        atomic_load_explicit(&bank->sample_rate, memory_order_acquire);
    TunnerSf2Synth* next_synth = tunner_sf2_create_from_file(
        sf2_path,
        sr,
        bank->max_voices_per_slot
    );
    if (next_synth == NULL) {
        return TUNNER_SF2_ERR_LOAD_FAILED;
    }
    return tunner_sf2_bank_commit_slot(bank, slot_index, next_synth);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_load_slot_from_memory(
    TunnerSf2Bank* bank,
    int32_t slot_index,
    const uint8_t* data,
    uint32_t size_bytes
) {
    if (bank == NULL || !tunner_sf2_bank_valid_slot(slot_index) ||
        data == NULL || size_bytes == 0u) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const uint32_t sr =
        atomic_load_explicit(&bank->sample_rate, memory_order_acquire);
    TunnerSf2Synth* next_synth = tunner_sf2_create_from_memory(
        data,
        size_bytes,
        sr,
        bank->max_voices_per_slot
    );
    if (next_synth == NULL) {
        return TUNNER_SF2_ERR_LOAD_FAILED;
    }
    return tunner_sf2_bank_commit_slot(bank, slot_index, next_synth);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_unload_slot(
    TunnerSf2Bank* bank,
    int32_t slot_index
) {
    if (bank == NULL || !tunner_sf2_bank_valid_slot(slot_index)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return tunner_sf2_bank_commit_slot(bank, slot_index, NULL);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_is_slot_loaded(
    const TunnerSf2Bank* bank,
    int32_t slot_index
) {
    if (bank == NULL || !tunner_sf2_bank_valid_slot(slot_index)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return bank->ctrl_slots[slot_index] != NULL ? 1 : 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_slot_preset_count(
    const TunnerSf2Bank* bank,
    int32_t slot_index
) {
    if (bank == NULL || !tunner_sf2_bank_valid_slot(slot_index)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const TunnerSf2Synth* s = bank->ctrl_slots[slot_index];
    if (s == NULL) {
        return TUNNER_SF2_ERR_LOAD_FAILED;
    }
    return tunner_sf2_get_preset_count(s);
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_slot_preset_info(
    const TunnerSf2Bank* bank,
    int32_t slot_index,
    int32_t preset_index,
    int32_t* out_bank,
    int32_t* out_preset_number,
    char* out_name,
    uint32_t out_name_capacity
) {
    if (bank == NULL || !tunner_sf2_bank_valid_slot(slot_index)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const TunnerSf2Synth* s = bank->ctrl_slots[slot_index];
    if (s == NULL) {
        return TUNNER_SF2_ERR_LOAD_FAILED;
    }
    return tunner_sf2_get_preset_info(
        s,
        preset_index,
        out_bank,
        out_preset_number,
        out_name,
        out_name_capacity
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_has_slot_preset(
    const TunnerSf2Bank* bank,
    int32_t slot_index,
    int32_t sf_bank,
    int32_t preset_number
) {
    if (bank == NULL || !tunner_sf2_bank_valid_slot(slot_index) ||
        sf_bank < 0 || preset_number < 0) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    const TunnerSf2Synth* s = bank->ctrl_slots[slot_index];
    if (s == NULL) {
        return TUNNER_SF2_ERR_LOAD_FAILED;
    }
    return tunner_sf2_get_preset_index(s, sf_bank, preset_number) >= 0 ? 1 : 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_set_channel_slot(
    TunnerSf2Bank* bank,
    int32_t channel,
    int32_t slot_index
) {
    if (bank == NULL || !tunner_sf2_bank_valid_channel(channel)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    if (slot_index != TUNNER_SF2_BANK_UNASSIGNED_SLOT &&
        !tunner_sf2_bank_valid_slot(slot_index)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }

    bank->ctrl_channel_slots[channel] = slot_index;
    if (tunner_sf2_bank_is_attached(bank)) {
        return _tunner_sf2_bank_enqueue_cmd(
            bank,
            TUNNER_SF2_BANK_CMD_SET_CHANNEL_SLOT,
            channel,
            slot_index,
            0,
            0u,
            0.0f,
            NULL
        );
    }
    bank->rt_channel_slots[channel] = slot_index;
    return TUNNER_SF2_OK;
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_channel_slot(
    const TunnerSf2Bank* bank,
    int32_t channel
) {
    if (bank == NULL || !tunner_sf2_bank_valid_channel(channel)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return bank->ctrl_channel_slots[channel];
}

TUNNER_ENGINE_EXPORT int32_t tunner_sf2_bank_get_effective_channel_slot(
    const TunnerSf2Bank* bank,
    int32_t channel
) {
    if (bank == NULL || !tunner_sf2_bank_valid_channel(channel)) {
        return TUNNER_SF2_ERR_INVALID_ARG;
    }
    return tunner_sf2_bank_resolve_slot(bank->ctrl_channel_slots, channel);
}
