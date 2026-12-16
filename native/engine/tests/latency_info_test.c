#include "tunner_audio_engine.h"

#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>

typedef struct WriterState {
    TunnerAudioEngine* engine;
    atomic_int done;
} WriterState;

static void* reconfigure(void* opaque) {
    WriterState* state = (WriterState*)opaque;
    for (uint32_t i = 0u; i < 2000u; i++) {
        const uint32_t rate = (i & 1u) == 0u ? 44100u : 48000u;
        const uint32_t frames = (i & 1u) == 0u ? 128u : 256u;
        if (tunner_engine_reconfigure(state->engine, rate, frames) != 0) {
            atomic_store(&state->done, -1);
            return NULL;
        }
    }
    atomic_store(&state->done, 1);
    return NULL;
}

int main(void) {
    TunnerAudioEngine* engine = tunner_engine_create(48000u, 256u);
    if (engine == NULL) return 1;
    TunnerEngineLatencyInfo info;
    if (tunner_engine_read_latency_info(engine, &info) != 0 ||
        info.configured_sample_rate != 48000u ||
        info.configured_block_frames != 256u ||
        info.playback_available != 0u ||
        info.playback_sample_rate != 0u ||
        info.playback_period_frames != 0u) {
        tunner_engine_destroy(engine);
        return 2;
    }
    if (tunner_engine_read_latency_info(NULL, &info) != -1 ||
        tunner_engine_read_latency_info(engine, NULL) != -1) {
        tunner_engine_destroy(engine);
        return 3;
    }

    WriterState state = { .engine = engine };
    atomic_init(&state.done, 0);
    pthread_t writer;
    if (pthread_create(&writer, NULL, reconfigure, &state) != 0) {
        tunner_engine_destroy(engine);
        return 4;
    }
    uint32_t successful_reads = 0u;
    do {
        const int32_t result = tunner_engine_read_latency_info(engine, &info);
        if (result == 0) {
            const int pair_a = info.configured_sample_rate == 44100u &&
                info.configured_block_frames == 128u;
            const int pair_b = info.configured_sample_rate == 48000u &&
                info.configured_block_frames == 256u;
            if ((!pair_a && !pair_b) || info.playback_available != 0u) {
                fprintf(stderr, "inconsistent latency snapshot: %u Hz / %u frames\n",
                    info.configured_sample_rate, info.configured_block_frames);
                pthread_join(writer, NULL);
                tunner_engine_destroy(engine);
                return 5;
            }
            successful_reads++;
        } else if (result != -1) {
            pthread_join(writer, NULL);
            tunner_engine_destroy(engine);
            return 6;
        }
    } while (atomic_load(&state.done) == 0);
    pthread_join(writer, NULL);
    if (atomic_load(&state.done) < 0 || successful_reads == 0u) {
        tunner_engine_destroy(engine);
        return 7;
    }
    puts("PASS: native buffer-period snapshot is consistent and non-blocking");
    tunner_engine_destroy(engine);
    return 0;
}
