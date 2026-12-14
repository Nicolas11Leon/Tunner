#include "tunner_dsp.h"

#include <math.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <time.h>

TUNNER_EXPORT unsigned long long tunner_dsp_process_cpu_nanoseconds(void) {
    const clock_t ticks = clock();
    if (ticks == (clock_t)-1 || CLOCKS_PER_SEC <= 0) return 0ull;
    const unsigned long long ticks_per_second = (unsigned long long)CLOCKS_PER_SEC;
    const unsigned long long elapsed_ticks = (unsigned long long)ticks;
    const unsigned long long whole_seconds = elapsed_ticks / ticks_per_second;
    const unsigned long long remainder_ticks = elapsed_ticks % ticks_per_second;
    return whole_seconds * 1000000000ull +
           (remainder_ticks * 1000000000ull) / ticks_per_second;
}

#if !defined(_WIN32) && !defined(_WIN64)
#include <pthread.h>
#include <time.h>
#include <stdatomic.h>

#define TUNNER_DSP_PI 3.14159265358979323846264338327950288

#define TUNNER_SPECTRUM_QUEUE_CAPACITY 2u
#define TUNNER_SPECTRUM_SNAPSHOT_SLOTS 3u
#define TUNNER_SPECTRUM_WRITER UINT_MAX

typedef struct TunnerSpectrumSnapshot {
    atomic_uint users;
    int count;
    unsigned long long generation;
    unsigned long long processing_nanoseconds;
    double* magnitudes;
} TunnerSpectrumSnapshot;

struct TunnerSpectrumWorker {
    int fft_size;
    int sample_rate;
    int bin_count;
    double* window;
    double window_sum;
    double* twiddle_re;
    double* twiddle_im;
    double* fft_re;
    double* fft_im;
    double* input_queue[TUNNER_SPECTRUM_QUEUE_CAPACITY];
    atomic_uint write_sequence;
    atomic_uint read_sequence;
    atomic_int stopping;
    atomic_int published_slot;
    atomic_uint next_generation;
    TunnerSpectrumSnapshot snapshots[TUNNER_SPECTRUM_SNAPSHOT_SLOTS];
    pthread_t thread;
    pthread_mutex_t wake_mutex;
    pthread_cond_t wake_condition;
    int thread_started;
};

TUNNER_EXPORT unsigned long long tunner_spectrum_worker_allocated_bytes(
    const TunnerSpectrumWorker* worker
) {
    if (worker == NULL) return 0ull;
    const unsigned long long n = (unsigned long long)worker->fft_size;
    const unsigned long long bins = (unsigned long long)worker->bin_count;
    const unsigned long long allocated_doubles = 6ull * n + 3ull * bins;
    return (unsigned long long)sizeof(*worker) +
           allocated_doubles * (unsigned long long)sizeof(double);
}

static void tunner_spectrum_fft(TunnerSpectrumWorker* worker) {
    const int n = worker->fft_size;
    for (int i = 1, j = 0; i < n; ++i) {
        int bit = n >> 1;
        while ((j & bit) != 0) {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if (i < j) {
            const double re = worker->fft_re[i];
            const double im = worker->fft_im[i];
            worker->fft_re[i] = worker->fft_re[j];
            worker->fft_im[i] = worker->fft_im[j];
            worker->fft_re[j] = re;
            worker->fft_im[j] = im;
        }
    }

    for (int length = 2; length <= n; length <<= 1) {
        const int half = length >> 1;
        const int step = n / length;
        for (int base = 0; base < n; base += length) {
            for (int k = 0; k < half; ++k) {
                const int twiddle = k * step;
                const int even = base + k;
                const int odd = even + half;
                const double re = worker->fft_re[odd] * worker->twiddle_re[twiddle] -
                                  worker->fft_im[odd] * worker->twiddle_im[twiddle];
                const double im = worker->fft_re[odd] * worker->twiddle_im[twiddle] +
                                  worker->fft_im[odd] * worker->twiddle_re[twiddle];
                worker->fft_re[odd] = worker->fft_re[even] - re;
                worker->fft_im[odd] = worker->fft_im[even] - im;
                worker->fft_re[even] += re;
                worker->fft_im[even] += im;
            }
        }
    }
}

static int tunner_spectrum_reserve_snapshot(TunnerSpectrumWorker* worker) {
    const int published = atomic_load_explicit(&worker->published_slot, memory_order_acquire);
    for (int i = 0; i < (int)TUNNER_SPECTRUM_SNAPSHOT_SLOTS; ++i) {
        if (i == published) continue;
        unsigned expected = 0u;
        if (atomic_compare_exchange_strong_explicit(
                &worker->snapshots[i].users, &expected, TUNNER_SPECTRUM_WRITER,
                memory_order_acq_rel, memory_order_relaxed)) {
            return i;
        }
    }
    return -1;
}

static void tunner_spectrum_process(TunnerSpectrumWorker* worker, const double* input) {
    struct timespec started;
    (void)clock_gettime(CLOCK_MONOTONIC, &started);
    const int n = worker->fft_size;
    for (int i = 0; i < n; ++i) {
        const double sample = isfinite(input[i]) ? input[i] : 0.0;
        worker->fft_re[i] = sample * worker->window[i];
        worker->fft_im[i] = 0.0;
    }
    tunner_spectrum_fft(worker);

    const int slot_index = tunner_spectrum_reserve_snapshot(worker);
    if (slot_index < 0) return;
    TunnerSpectrumSnapshot* slot = &worker->snapshots[slot_index];
    const double scale = worker->window_sum > 1e-12 ? 2.0 / worker->window_sum : 0.0;
    slot->magnitudes[0] = hypot(worker->fft_re[0], worker->fft_im[0]) * scale * 0.5;
    for (int k = 1; k < n / 2; ++k) {
        slot->magnitudes[k] = hypot(worker->fft_re[k], worker->fft_im[k]) * scale;
    }
    slot->magnitudes[n / 2] = hypot(worker->fft_re[n / 2], worker->fft_im[n / 2]) * scale * 0.5;
    slot->count = worker->bin_count;
    slot->generation = atomic_fetch_add_explicit(&worker->next_generation, 1u, memory_order_relaxed) + 1u;
    struct timespec finished;
    (void)clock_gettime(CLOCK_MONOTONIC, &finished);
    const int64_t elapsed_ns =
        (int64_t)(finished.tv_sec - started.tv_sec) * 1000000000ll +
        (int64_t)(finished.tv_nsec - started.tv_nsec);
    slot->processing_nanoseconds = elapsed_ns > 0 ? (unsigned long long)elapsed_ns : 0ull;
    atomic_store_explicit(&slot->users, 0u, memory_order_release);
    atomic_store_explicit(&worker->published_slot, slot_index, memory_order_release);
}

static void* tunner_spectrum_thread_main(void* context) {
    TunnerSpectrumWorker* worker = (TunnerSpectrumWorker*)context;
    while (atomic_load_explicit(&worker->stopping, memory_order_acquire) == 0) {
        const unsigned read = atomic_load_explicit(&worker->read_sequence, memory_order_relaxed);
        const unsigned write = atomic_load_explicit(&worker->write_sequence, memory_order_acquire);
        if (read != write) {
            tunner_spectrum_process(worker, worker->input_queue[read % TUNNER_SPECTRUM_QUEUE_CAPACITY]);
            atomic_store_explicit(&worker->read_sequence, read + 1u, memory_order_release);
            continue;
        }

        /* Timed OS wait bounds missed condition signals without spinning. */
        struct timespec deadline;
        (void)clock_gettime(CLOCK_REALTIME, &deadline);
        deadline.tv_nsec += 2000000L;
        if (deadline.tv_nsec >= 1000000000L) {
            deadline.tv_sec += 1;
            deadline.tv_nsec -= 1000000000L;
        }
        (void)pthread_mutex_lock(&worker->wake_mutex);
        if (atomic_load_explicit(&worker->read_sequence, memory_order_relaxed) ==
                atomic_load_explicit(&worker->write_sequence, memory_order_acquire) &&
            atomic_load_explicit(&worker->stopping, memory_order_acquire) == 0) {
            (void)pthread_cond_timedwait(&worker->wake_condition, &worker->wake_mutex, &deadline);
        }
        (void)pthread_mutex_unlock(&worker->wake_mutex);
    }
    return NULL;
}

static void tunner_spectrum_free(TunnerSpectrumWorker* worker) {
    if (worker == NULL) return;
    for (unsigned i = 0; i < TUNNER_SPECTRUM_QUEUE_CAPACITY; ++i) free(worker->input_queue[i]);
    for (unsigned i = 0; i < TUNNER_SPECTRUM_SNAPSHOT_SLOTS; ++i) free(worker->snapshots[i].magnitudes);
    free(worker->window);
    free(worker->twiddle_re);
    free(worker->twiddle_im);
    free(worker->fft_re);
    free(worker->fft_im);
    free(worker);
}

TUNNER_EXPORT TunnerSpectrumWorker* tunner_spectrum_worker_create(int fft_size, int sample_rate) {
    if ((fft_size != 4096 && fft_size != 8192) || sample_rate <= 0) return NULL;
    TunnerSpectrumWorker* worker = (TunnerSpectrumWorker*)calloc(1u, sizeof(*worker));
    if (worker == NULL) return NULL;
    worker->fft_size = fft_size;
    worker->sample_rate = sample_rate;
    worker->bin_count = fft_size / 2 + 1;
    worker->window = (double*)calloc((size_t)fft_size, sizeof(double));
    worker->twiddle_re = (double*)calloc((size_t)fft_size / 2u, sizeof(double));
    worker->twiddle_im = (double*)calloc((size_t)fft_size / 2u, sizeof(double));
    worker->fft_re = (double*)calloc((size_t)fft_size, sizeof(double));
    worker->fft_im = (double*)calloc((size_t)fft_size, sizeof(double));
    for (unsigned i = 0; i < TUNNER_SPECTRUM_QUEUE_CAPACITY; ++i)
        worker->input_queue[i] = (double*)calloc((size_t)fft_size, sizeof(double));
    for (unsigned i = 0; i < TUNNER_SPECTRUM_SNAPSHOT_SLOTS; ++i)
        worker->snapshots[i].magnitudes = (double*)calloc((size_t)worker->bin_count, sizeof(double));
    if (worker->window == NULL || worker->twiddle_re == NULL || worker->twiddle_im == NULL ||
        worker->fft_re == NULL || worker->fft_im == NULL ||
        worker->input_queue[0] == NULL || worker->input_queue[1] == NULL ||
        worker->snapshots[0].magnitudes == NULL || worker->snapshots[1].magnitudes == NULL ||
        worker->snapshots[2].magnitudes == NULL) {
        tunner_spectrum_free(worker);
        return NULL;
    }

    for (int i = 0; i < fft_size; ++i) {
        worker->window[i] = 0.5 * (1.0 - cos(2.0 * TUNNER_DSP_PI * (double)i / (double)(fft_size - 1)));
        worker->window_sum += worker->window[i];
    }
    for (int i = 0; i < fft_size / 2; ++i) {
        const double angle = -2.0 * TUNNER_DSP_PI * (double)i / (double)fft_size;
        worker->twiddle_re[i] = cos(angle);
        worker->twiddle_im[i] = sin(angle);
    }
    atomic_init(&worker->write_sequence, 0u);
    atomic_init(&worker->read_sequence, 0u);
    atomic_init(&worker->stopping, 0);
    atomic_init(&worker->published_slot, -1);
    atomic_init(&worker->next_generation, 0u);
    for (unsigned i = 0; i < TUNNER_SPECTRUM_SNAPSHOT_SLOTS; ++i) atomic_init(&worker->snapshots[i].users, 0u);
    if (!atomic_is_lock_free(&worker->write_sequence) ||
        !atomic_is_lock_free(&worker->read_sequence) ||
        !atomic_is_lock_free(&worker->published_slot) ||
        !atomic_is_lock_free(&worker->snapshots[0].users)) {
        tunner_spectrum_free(worker);
        return NULL;
    }
    if (pthread_mutex_init(&worker->wake_mutex, NULL) != 0) {
        tunner_spectrum_free(worker);
        return NULL;
    }
    if (pthread_cond_init(&worker->wake_condition, NULL) != 0) {
        (void)pthread_mutex_destroy(&worker->wake_mutex);
        tunner_spectrum_free(worker);
        return NULL;
    }
    if (pthread_create(&worker->thread, NULL, tunner_spectrum_thread_main, worker) != 0) {
        (void)pthread_cond_destroy(&worker->wake_condition);
        (void)pthread_mutex_destroy(&worker->wake_mutex);
        tunner_spectrum_free(worker);
        return NULL;
    }
    worker->thread_started = 1;
    return worker;
}

TUNNER_EXPORT int tunner_spectrum_worker_submit(TunnerSpectrumWorker* worker, const double* samples, int sample_count) {
    if (worker == NULL || samples == NULL || sample_count != worker->fft_size ||
        atomic_load_explicit(&worker->stopping, memory_order_acquire) != 0) return 0;
    const unsigned write = atomic_load_explicit(&worker->write_sequence, memory_order_relaxed);
    const unsigned read = atomic_load_explicit(&worker->read_sequence, memory_order_acquire);
    if (write - read >= TUNNER_SPECTRUM_QUEUE_CAPACITY) return 0;
    double* destination = worker->input_queue[write % TUNNER_SPECTRUM_QUEUE_CAPACITY];
    for (int i = 0; i < sample_count; ++i) destination[i] = samples[i];
    atomic_store_explicit(&worker->write_sequence, write + 1u, memory_order_release);
    (void)pthread_cond_signal(&worker->wake_condition);
    return 1;
}

TUNNER_EXPORT int tunner_spectrum_worker_read(TunnerSpectrumWorker* worker, double* magnitudes,
                                               int capacity, int* count,
                                               unsigned long long* generation,
                                               unsigned long long* processing_nanoseconds) {
    if (worker == NULL || magnitudes == NULL || count == NULL || generation == NULL ||
        processing_nanoseconds == NULL) return 0;
    const int slot_index = atomic_load_explicit(&worker->published_slot, memory_order_acquire);
    if (slot_index < 0 || slot_index >= (int)TUNNER_SPECTRUM_SNAPSHOT_SLOTS) return 0;
    TunnerSpectrumSnapshot* slot = &worker->snapshots[slot_index];
    unsigned users = atomic_load_explicit(&slot->users, memory_order_relaxed);
    if (users == TUNNER_SPECTRUM_WRITER || users >= TUNNER_SPECTRUM_WRITER - 1u ||
        !atomic_compare_exchange_strong_explicit(&slot->users, &users, users + 1u,
                                                  memory_order_acquire, memory_order_relaxed)) {
        return 0;
    }
    if (atomic_load_explicit(&worker->published_slot, memory_order_acquire) != slot_index ||
        slot->count > capacity) {
        atomic_fetch_sub_explicit(&slot->users, 1u, memory_order_release);
        return 0;
    }
    for (int i = 0; i < slot->count; ++i) magnitudes[i] = slot->magnitudes[i];
    *count = slot->count;
    *generation = slot->generation;
    *processing_nanoseconds = slot->processing_nanoseconds;
    atomic_fetch_sub_explicit(&slot->users, 1u, memory_order_release);
    return 1;
}

TUNNER_EXPORT void tunner_spectrum_worker_destroy(TunnerSpectrumWorker* worker) {
    if (worker == NULL) return;
    atomic_store_explicit(&worker->stopping, 1, memory_order_release);
    (void)pthread_cond_signal(&worker->wake_condition);
    if (worker->thread_started) (void)pthread_join(worker->thread, NULL);
    (void)pthread_cond_destroy(&worker->wake_condition);
    (void)pthread_mutex_destroy(&worker->wake_mutex);
    tunner_spectrum_free(worker);
}

#else

struct TunnerSpectrumWorker { int unsupported; };
TUNNER_EXPORT TunnerSpectrumWorker* tunner_spectrum_worker_create(int fft_size, int sample_rate) {
    (void)fft_size; (void)sample_rate; return NULL;
}
TUNNER_EXPORT int tunner_spectrum_worker_submit(TunnerSpectrumWorker* worker, const double* samples, int sample_count) {
    (void)worker; (void)samples; (void)sample_count; return 0;
}
TUNNER_EXPORT int tunner_spectrum_worker_read(TunnerSpectrumWorker* worker, double* magnitudes, int capacity, int* count, unsigned long long* generation, unsigned long long* processing_nanoseconds) {
    (void)worker; (void)magnitudes; (void)capacity; (void)count; (void)generation; (void)processing_nanoseconds; return 0;
}
TUNNER_EXPORT void tunner_spectrum_worker_destroy(TunnerSpectrumWorker* worker) { (void)worker; }
TUNNER_EXPORT unsigned long long tunner_spectrum_worker_allocated_bytes(const TunnerSpectrumWorker* worker) { (void)worker; return 0ull; }

#endif
