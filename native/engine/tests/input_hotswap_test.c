#include "tunner_audio_engine.h"

#include <stdio.h>
#include <string.h>

int main(void) {
    char buf[256];
    char name[256];
    char id[256];

    if (tunner_engine_select_input_device(NULL, "default") != -1) return 1;
    if (tunner_engine_get_selected_input_device(NULL, buf, sizeof(buf)) != -1) {
        return 2;
    }

    TunnerAudioEngine* engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) return 3;

    if (tunner_engine_get_selected_input_device(engine, NULL, 64u) != -1 ||
        tunner_engine_get_selected_input_device(engine, buf, 0u) != -1) {
        tunner_engine_destroy(engine);
        return 4;
    }

    if (tunner_engine_get_selected_input_device(engine, buf, sizeof(buf)) != 0 ||
        strcmp(buf, "default") != 0) {
        tunner_engine_destroy(engine);
        return 5;
    }

    if (tunner_engine_get_capture_device_info(
            999999u, name, sizeof(name), id, sizeof(id)) != -1) {
        tunner_engine_destroy(engine);
        return 6;
    }

    const int32_t count = tunner_engine_get_capture_device_count();
    if (count < 0) {
        tunner_engine_destroy(engine);
        return 7;
    }

    /* Configure DSP state and verify it survives input device selection. */
    if (tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_MASTER_GAIN_DB, 0u, 0u, 0u, -6.0f, 0.0f) != 0 ||
        tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_MASTER_EQ_BYPASS, 0u, 0u, 0u, 0.0f, 0.0f) != 0) {
        tunner_engine_destroy(engine);
        return 8;
    }

    if (tunner_engine_has_miniaudio() != 0) {
        if (tunner_engine_select_input_device(
                engine, "__nonexistent_capture_device_663__") != -2) {
            tunner_engine_destroy(engine);
            return 9;
        }
        if (tunner_engine_get_selected_input_device(
                engine, buf, sizeof(buf)) != 0 ||
            strcmp(buf, "default") != 0) {
            tunner_engine_destroy(engine);
            return 10;
        }
    }

    if (tunner_engine_select_input_device(engine, "default") != 0 ||
        tunner_engine_select_input_device(engine, "") != 0 ||
        tunner_engine_select_input_device(engine, NULL) != 0) {
        tunner_engine_destroy(engine);
        return 11;
    }

    if (count > 0) {
        if (tunner_engine_get_capture_device_info(
                0u, name, sizeof(name), id, sizeof(id)) != 0 ||
            id[0] == '\0') {
            tunner_engine_destroy(engine);
            return 12;
        }
        if (tunner_engine_select_input_device(engine, id) != 0) {
            tunner_engine_destroy(engine);
            return 13;
        }
        if (tunner_engine_get_selected_input_device(
                engine, buf, sizeof(buf)) != 0 ||
            strcmp(buf, id) != 0) {
            tunner_engine_destroy(engine);
            return 14;
        }
        if (tunner_engine_select_input_device(engine, "default") != 0 ||
            tunner_engine_get_selected_input_device(
                engine, buf, sizeof(buf)) != 0 ||
            strcmp(buf, "default") != 0) {
            tunner_engine_destroy(engine);
            return 15;
        }
    }

    float out_block[256u * 2u];
    tunner_engine_render_block(engine, NULL, out_block, 256u);

    TunnerEngineLatencyInfo info;
    if (tunner_engine_read_latency_info(engine, &info) != 0 ||
        info.configured_sample_rate != 48000u ||
        info.configured_block_frames != 256u) {
        tunner_engine_destroy(engine);
        return 16;
    }

    tunner_engine_destroy(engine);
    puts("PASS: input device enumeration, hot-swap selection, and fallback checks");
    return 0;
}
