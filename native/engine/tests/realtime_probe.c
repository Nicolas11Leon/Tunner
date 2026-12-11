#include "tunner_audio_engine.h"
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static _Thread_local int measuring;
static _Thread_local unsigned forbidden;
void *__real_malloc(size_t);
void *__real_calloc(size_t, size_t);
void *__real_realloc(void *, size_t);
void __real_free(void *);
int __real_pthread_mutex_lock(pthread_mutex_t *);

void *__wrap_malloc(size_t size) {
    forbidden += measuring;
    return __real_malloc(size);
}
void *__wrap_calloc(size_t count, size_t size) {
    forbidden += measuring;
    return __real_calloc(count, size);
}
void *__wrap_realloc(void *ptr, size_t size) {
    forbidden += measuring;
    return __real_realloc(ptr, size);
}
void __wrap_free(void *ptr) {
    forbidden += measuring;
    __real_free(ptr);
}
int __wrap_pthread_mutex_lock(pthread_mutex_t *mutex) {
    forbidden += measuring;
    return __real_pthread_mutex_lock(mutex);
}

int main(void) {
    enum { frames = 128 };
    float capture[2 * frames] = {0};
    float output[2 * frames] = {0};
    TunnerAudioEngine *engine = tunner_engine_create(48000, frames);
    if (!engine) return EXIT_FAILURE;
    const TunnerEngineMeters *meters = tunner_engine_get_meters_ptr(engine);
    if (!meters || (uintptr_t)meters % _Alignof(TunnerEngineMeters) != 0)
        return EXIT_FAILURE;
    const TunnerEngineCommand tone = {
        .type = TUNNER_CMD_SET_TRACK_SOURCE_SINE, .value_f1 = 440.0f,
        .value_f2 = 0.2f, .value_u1 = 1
    };
    if (tunner_engine_enqueue_command(engine, &tone) != 0) return EXIT_FAILURE;
    measuring = 1;
    tunner_engine_render_block(engine, capture, output, frames);
    int result = tunner_engine_render_block_planar(
        engine, capture, capture + frames, output, output + frames, frames);
    measuring = 0;
    int ok = result == 0 && meters->processed_frames == 2 * frames && forbidden == 0;
    fprintf(stderr, "frames=%llu forbidden_calls=%u\n",
            (unsigned long long)meters->processed_frames, forbidden);
    tunner_engine_destroy(engine);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
