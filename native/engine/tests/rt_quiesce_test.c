#if !defined(_WIN32) && !defined(_WIN64) && !defined(__APPLE__) && !defined(_POSIX_C_SOURCE)
    #define _POSIX_C_SOURCE 199309L
#endif

#include "tunner_audio_engine.h"

#include <errno.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define RT_TEST_SAMPLE_RATE 48000u
#define RT_TEST_BLOCK_FRAMES 128u
#define RT_TEST_MAGIC 0x54554E52u

static void sleep_us(long us) {
    struct timespec ts;
    ts.tv_sec = us / 1000000L;
    ts.tv_nsec = (us % 1000000L) * 1000L;
    while (nanosleep(&ts, &ts) != 0 && errno == EINTR) {
    }
}

typedef struct CallbackContext {
    uint32_t magic;
    atomic_int entered;
    atomic_int in_callback;
    atomic_int allow_exit;
    atomic_uint_least32_t calls;
} CallbackContext;

static void blocking_pull_cb(
    void* user_data,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    uint32_t sample_rate
) {
    (void)sample_rate;
    CallbackContext* ctx = (CallbackContext*)user_data;
    if (ctx == NULL || ctx->magic != RT_TEST_MAGIC) {
        fprintf(stderr, "FAIL: pull_cb observed invalid/freed user_data\n");
        abort();
    }
    atomic_store_explicit(&ctx->in_callback, 1, memory_order_release);
    atomic_store_explicit(&ctx->entered, 1, memory_order_release);
    atomic_fetch_add_explicit(&ctx->calls, 1u, memory_order_relaxed);
    while (atomic_load_explicit(&ctx->allow_exit, memory_order_acquire) == 0) {
        sleep_us(100);
    }
    for (uint32_t i = 0u; i < frame_count; i++) {
        out_left[i] = 0.25f;
        out_right[i] = -0.25f;
    }
    atomic_store_explicit(&ctx->in_callback, 0, memory_order_release);
}

typedef struct RenderLoopState {
    TunnerAudioEngine* engine;
    atomic_int stop;
    atomic_int bad_sample;
    atomic_uint_least32_t blocks_rendered;
} RenderLoopState;

static void* rt_render_thread(void* arg) {
    RenderLoopState* state = (RenderLoopState*)arg;
    float out[RT_TEST_BLOCK_FRAMES * 2u];
    while (atomic_load_explicit(&state->stop, memory_order_acquire) == 0) {
        tunner_engine_render_block(state->engine, NULL, out, RT_TEST_BLOCK_FRAMES);
        for (uint32_t i = 0u; i < RT_TEST_BLOCK_FRAMES * 2u; i++) {
            if (!isfinite(out[i])) {
                atomic_store_explicit(&state->bad_sample, 1, memory_order_release);
                return NULL;
            }
        }
        atomic_fetch_add_explicit(&state->blocks_rendered, 1u, memory_order_release);
    }
    return NULL;
}

typedef struct SingleBlockArg {
    TunnerAudioEngine* engine;
} SingleBlockArg;

static void* rt_single_block_thread(void* arg) {
    SingleBlockArg* s = (SingleBlockArg*)arg;
    float out[RT_TEST_BLOCK_FRAMES * 2u];
    tunner_engine_render_block(s->engine, NULL, out, RT_TEST_BLOCK_FRAMES);
    return NULL;
}

typedef struct ReleaseCtxArg {
    CallbackContext* ctx;
} ReleaseCtxArg;

static void* release_callback_later(void* arg) {
    ReleaseCtxArg* r = (ReleaseCtxArg*)arg;
    sleep_us(2000); /* 2 ms while control thread is waiting to quiesce */
    atomic_store_explicit(&r->ctx->allow_exit, 1, memory_order_release);
    return NULL;
}

static int test_pull_callback_quiesce(void) {
    TunnerAudioEngine* engine = tunner_engine_create(RT_TEST_SAMPLE_RATE, RT_TEST_BLOCK_FRAMES);
    if (engine == NULL) return 1;

    CallbackContext* ctx = (CallbackContext*)calloc(1, sizeof(CallbackContext));
    if (ctx == NULL) {
        tunner_engine_destroy(engine);
        return 2;
    }
    ctx->magic = RT_TEST_MAGIC;
    atomic_init(&ctx->entered, 0);
    atomic_init(&ctx->in_callback, 0);
    atomic_init(&ctx->allow_exit, 0);
    atomic_init(&ctx->calls, 0u);

    if (tunner_engine_set_track_pull_callback(engine, 0u, blocking_pull_cb, ctx) != 0) {
        free(ctx);
        tunner_engine_destroy(engine);
        return 3;
    }

    SingleBlockArg rt_arg = { .engine = engine };
    pthread_t rt_tid;
    if (pthread_create(&rt_tid, NULL, rt_single_block_thread, &rt_arg) != 0) {
        free(ctx);
        tunner_engine_destroy(engine);
        return 4;
    }

    /* Wait until RT thread is actively inside blocking_pull_cb. */
    while (atomic_load_explicit(&ctx->entered, memory_order_acquire) == 0) {
        sleep_us(100);
    }

    ReleaseCtxArg rel_arg = { .ctx = ctx };
    pthread_t rel_tid;
    if (pthread_create(&rel_tid, NULL, release_callback_later, &rel_arg) != 0) {
        atomic_store_explicit(&ctx->allow_exit, 1, memory_order_release);
        pthread_join(rt_tid, NULL);
        free(ctx);
        tunner_engine_destroy(engine);
        return 5;
    }

    /* Control thread clears callback; MUST wait until blocking_pull_cb exits. */
    if (tunner_engine_set_track_pull_callback(engine, 0u, NULL, NULL) != 0) {
        pthread_join(rel_tid, NULL);
        pthread_join(rt_tid, NULL);
        free(ctx);
        tunner_engine_destroy(engine);
        return 6;
    }

    if (atomic_load_explicit(&ctx->in_callback, memory_order_acquire) != 0) {
        fprintf(stderr, "FAIL: set_track_pull_callback returned while callback was still in flight\n");
        pthread_join(rel_tid, NULL);
        pthread_join(rt_tid, NULL);
        free(ctx);
        tunner_engine_destroy(engine);
        return 7;
    }

    /* Poison and free user_data immediately after quiesce returns. */
    ctx->magic = 0xDEADBEEFu;
    free(ctx);

    pthread_join(rel_tid, NULL);
    pthread_join(rt_tid, NULL);
    tunner_engine_destroy(engine);
    return 0;
}

static int test_deck_buffer_and_dsp_quiesce_stress(void) {
    TunnerAudioEngine* engine = tunner_engine_create(RT_TEST_SAMPLE_RATE, RT_TEST_BLOCK_FRAMES);
    if (engine == NULL) return 10;

    /* Initial buffer load on track 0 before starting RT thread. */
    float init_buf[512];
    for (uint32_t i = 0u; i < 512u; i++) {
        init_buf[i] = sinf(2.0f * 3.14159265f * 440.0f * (float)i / (float)RT_TEST_SAMPLE_RATE);
    }
    if (tunner_engine_load_track_buffer(engine, 0u, init_buf, init_buf, 512u, 1u) != 0) {
        tunner_engine_destroy(engine);
        return 11;
    }

    RenderLoopState state;
    state.engine = engine;
    atomic_init(&state.stop, 0);
    atomic_init(&state.bad_sample, 0);
    atomic_init(&state.blocks_rendered, 0u);

    pthread_t rt_tid;
    if (pthread_create(&rt_tid, NULL, rt_render_thread, &state) != 0) {
        tunner_engine_destroy(engine);
        return 12;
    }

    /* Hammer load_track_buffer (frees old deck_buf_l/r and resets sinc/wsola) + seek_track
     * across normal, WSOLA (key_lock=1), and Sinc (key_lock=0) modes while RT renders. */
    for (uint32_t iter = 0u; iter < 300u; iter++) {
        uint32_t mode = iter % 3u;
        if (mode == 0u) {
            /* WSOLA active */
            (void)tunner_engine_enqueue_scalar(
                engine, TUNNER_CMD_SET_TRACK_TIME_PITCH, 0u, 0u, 1u, 1.25f, 0.0f
            );
        } else if (mode == 1u) {
            /* Sinc resampler active */
            (void)tunner_engine_enqueue_scalar(
                engine, TUNNER_CMD_SET_TRACK_TIME_PITCH, 0u, 0u, 0u, 1.25f, 2.0f
            );
        } else {
            /* Direct deck playback */
            (void)tunner_engine_enqueue_scalar(
                engine, TUNNER_CMD_SET_TRACK_TIME_PITCH, 0u, 0u, 1u, 1.0f, 0.0f
            );
        }

        uint32_t frames = 256u + ((iter * 137u) % 2048u);
        float* l = (float*)malloc((size_t)frames * sizeof(float));
        float* r = (float*)malloc((size_t)frames * sizeof(float));
        if (l == NULL || r == NULL) {
            free(l);
            free(r);
            atomic_store_explicit(&state.stop, 1, memory_order_release);
            pthread_join(rt_tid, NULL);
            tunner_engine_destroy(engine);
            return 13;
        }
        for (uint32_t i = 0u; i < frames; i++) {
            float v = 0.25f * sinf(0.05f * (float)(i + iter));
            l[i] = v;
            r[i] = -v;
        }
        int32_t rc = tunner_engine_load_track_buffer(engine, 0u, l, r, frames, 1u);
        free(l);
        free(r);
        if (rc != 0) {
            fprintf(stderr, "FAIL: load_track_buffer returned %d at iter %u\n", rc, iter);
            atomic_store_explicit(&state.stop, 1, memory_order_release);
            pthread_join(rt_tid, NULL);
            tunner_engine_destroy(engine);
            return 14;
        }
        if (tunner_engine_seek_track(engine, 0u, frames / 2u) != 0) {
            fprintf(stderr, "FAIL: seek_track failed at iter %u\n", iter);
            atomic_store_explicit(&state.stop, 1, memory_order_release);
            pthread_join(rt_tid, NULL);
            tunner_engine_destroy(engine);
            return 15;
        }
    }

    atomic_store_explicit(&state.stop, 1, memory_order_release);
    pthread_join(rt_tid, NULL);

    uint32_t rendered = atomic_load_explicit(&state.blocks_rendered, memory_order_acquire);
    int bad = atomic_load_explicit(&state.bad_sample, memory_order_acquire);
    tunner_engine_destroy(engine);

    if (bad != 0 || rendered == 0u) {
        fprintf(stderr, "FAIL: bad_sample=%d blocks_rendered=%u\n", bad, rendered);
        return 16;
    }
    return 0;
}

int main(void) {
    int rc = test_pull_callback_quiesce();
    if (rc != 0) {
        fprintf(stderr, "FAIL: test_pull_callback_quiesce (%d)\n", rc);
        return rc;
    }
    rc = test_deck_buffer_and_dsp_quiesce_stress();
    if (rc != 0) {
        fprintf(stderr, "FAIL: test_deck_buffer_and_dsp_quiesce_stress (%d)\n", rc);
        return rc;
    }
    puts("PASS: RT quiesce handshake prevents UAF and DSP/callback data races");
    return 0;
}
