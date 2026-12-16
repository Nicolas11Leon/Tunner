#if !defined(_WIN32) && !defined(_WIN64) && !defined(_POSIX_C_SOURCE)
    #define _POSIX_C_SOURCE 199309L
#endif

#include "tunner_audio_engine_internal.h"

#include <errno.h>
#include <math.h>
#if defined(_WIN32) || defined(_WIN64)
    #define WIN32_LEAN_AND_MEAN
    #include <windows.h>
#else
    #include <pthread.h>
    #include <time.h>
#endif

/* 1024 frames × 2 channels × float32 = 8192 bytes of fixed staging per stream. */
#define TUNNER_FILE_STREAM_BLOCK_FRAMES 1024u
/* Yield to the OS under ring backpressure; also bounds stop polling latency. */
#define TUNNER_FILE_STREAM_BACKPRESSURE_MS 1u
#define TUNNER_TEMPO_SAMPLE_RATE 44100u
#define TUNNER_TEMPO_WINDOW_FRAMES 512u
#define TUNNER_TEMPO_HOP_FRAMES 128u
#define TUNNER_TEMPO_CHUNK_FRAMES 4096u
#define TUNNER_TEMPO_MIN_BPM 60.0
#define TUNNER_TEMPO_MAX_BPM 180.0
#define TUNNER_TEMPO_LAG_CAPACITY 346u
#define TUNNER_DJ_WAVEFORM_BUCKETS 96u
#define TUNNER_DJ_WAVEFORM_DETAIL_BUCKETS (TUNNER_DJ_WAVEFORM_BUCKETS * 16u)

struct TunnerFileStream {
    TunnerAudioEngine* engine;
    uint32_t track_index;
    atomic_uint stop_requested;
    char* path;
    float* interleaved;
    atomic_uint_fast64_t length_frames;
#if defined(_WIN32) || defined(_WIN64)
    HANDLE thread;
#else
    pthread_t thread;
#endif
};

static void tunner_file_stream_sleep(void) {
#if defined(_WIN32) || defined(_WIN64)
    Sleep(TUNNER_FILE_STREAM_BACKPRESSURE_MS);
#else
    struct timespec delay;
    delay.tv_sec = 0;
    delay.tv_nsec = (long)TUNNER_FILE_STREAM_BACKPRESSURE_MS * 1000000L;
    while (nanosleep(&delay, &delay) != 0 && errno == EINTR) {
    }
#endif
}

static int32_t tunner_file_stream_write(
    TunnerPcmRing* ring,
    const float* interleaved,
    uint32_t frame_count
) {
    uint32_t write_idx = atomic_load_explicit(&ring->write_idx, memory_order_relaxed);
    uint32_t read_idx = atomic_load_explicit(&ring->read_idx, memory_order_acquire);
    uint32_t used = write_idx - read_idx;
    if (used > TUNNER_ENGINE_PCM_RING_FRAMES) {
        return -1;
    }
    uint32_t free_frames = TUNNER_ENGINE_PCM_RING_FRAMES - used;
    uint32_t to_write = (frame_count < free_frames) ? frame_count : free_frames;
    for (uint32_t i = 0; i < to_write; i++) {
        uint32_t index = (write_idx + i) & TUNNER_PCM_RING_MASK;
        ring->left[index] = interleaved[i * 2u];
        ring->right[index] = interleaved[i * 2u + 1u];
    }
    atomic_store_explicit(&ring->write_idx, write_idx + to_write, memory_order_release);
    return (int32_t)to_write;
}

static void tunner_file_stream_run(TunnerFileStream* stream) {
#if TUNNER_HAS_MINIAUDIO
    TunnerTrack* track = &stream->engine->tracks[stream->track_index];
    ma_decoder_config config = ma_decoder_config_init(
        ma_format_f32, 2, stream->engine->sample_rate
    );
    ma_decoder decoder;
    ma_result result = ma_decoder_init_file(stream->path, &config, &decoder);
    if (result != MA_SUCCESS) {
        atomic_store_explicit(
            &track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release
        );
        return;
    }
    ma_uint64 length_frames = 0u;
    (void)ma_decoder_get_length_in_pcm_frames(&decoder, &length_frames);
    atomic_store_explicit(&stream->length_frames, length_frames, memory_order_release);

    while (atomic_load_explicit(&track->file_stream_ready, memory_order_acquire) == 0u &&
           atomic_load_explicit(&stream->stop_requested, memory_order_acquire) == 0u) {
        tunner_file_stream_sleep();
    }

    uint32_t applied_generation = 0u;
    uint64_t decoder_frame = 0u;
    while (atomic_load_explicit(&stream->stop_requested, memory_order_acquire) == 0u) {
        uint32_t requested_generation = atomic_load_explicit(
            &track->file_stream_requested_generation, memory_order_acquire
        );
        if (requested_generation != applied_generation) {
            uint64_t target = atomic_load_explicit(
                &track->file_stream_seek_frame, memory_order_acquire
            );
            if (target > length_frames ||
                ma_decoder_seek_to_pcm_frame(&decoder, target) != MA_SUCCESS) {
                atomic_store_explicit(
                    &track->file_stream_state, TUNNER_FILE_STREAM_ERROR,
                    memory_order_release
                );
                break;
            }
            /* Single-writer SPSC invariant: producer never rewinds write_idx
             * nor writes read_idx. Publish current write_idx as the flush
             * watermark so the RT consumer advances read_idx to flush_w. */
            uint32_t current_write_idx = atomic_load_explicit(
                &track->pcm_ring.write_idx, memory_order_relaxed
            );
            atomic_store_explicit(
                &track->file_stream_flush_write_idx, current_write_idx,
                memory_order_release
            );
            decoder_frame = target;
            applied_generation = requested_generation;
            atomic_store_explicit(
                &track->file_stream_published_generation, applied_generation,
                memory_order_release
            );
            uint32_t next_state;
            if (target == length_frames) {
                next_state = TUNNER_FILE_STREAM_EOF;
            } else if (atomic_load_explicit(
                    &track->file_stream_paused, memory_order_acquire) != 0u) {
                next_state = TUNNER_FILE_STREAM_PAUSED;
            } else {
                next_state = TUNNER_FILE_STREAM_RUNNING;
            }
            atomic_store_explicit(
                &track->file_stream_state,
                next_state,
                memory_order_release
            );
            continue;
        }

        uint32_t state = atomic_load_explicit(
            &track->file_stream_state, memory_order_acquire
        );
        if (state == TUNNER_FILE_STREAM_EOF) {
            if (atomic_load_explicit(
                    &track->file_stream_loop_enabled, memory_order_acquire) == 0u) {
                tunner_file_stream_sleep();
                continue;
            }
            if (ma_decoder_seek_to_pcm_frame(&decoder, 0u) != MA_SUCCESS) {
                atomic_store_explicit(
                    &track->file_stream_state, TUNNER_FILE_STREAM_ERROR,
                    memory_order_release
                );
                break;
            }
            decoder_frame = 0u;
            atomic_store_explicit(
                &track->file_stream_state,
                atomic_load_explicit(&track->file_stream_paused, memory_order_acquire) != 0u
                    ? TUNNER_FILE_STREAM_PAUSED
                    : TUNNER_FILE_STREAM_RUNNING,
                memory_order_release
            );
        }
        uint32_t write_idx = atomic_load_explicit(&track->pcm_ring.write_idx, memory_order_relaxed);
        uint32_t read_idx = atomic_load_explicit(&track->pcm_ring.read_idx, memory_order_acquire);
        uint32_t used = write_idx - read_idx;
        if (used > TUNNER_ENGINE_PCM_RING_FRAMES) {
            atomic_store_explicit(
                &track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release
            );
            break;
        }
        uint32_t free_frames = TUNNER_ENGINE_PCM_RING_FRAMES - used;
        if (free_frames == 0u) {
            tunner_file_stream_sleep();
            continue;
        }

        ma_uint64 frames_read = 0;
        ma_uint32 request_frames = free_frames < TUNNER_FILE_STREAM_BLOCK_FRAMES
            ? free_frames : TUNNER_FILE_STREAM_BLOCK_FRAMES;
        const uint32_t region = atomic_load_explicit(&track->loop_region_enabled, memory_order_acquire);
        const uint64_t start = atomic_load_explicit(&track->loop_region_start, memory_order_relaxed);
        const uint64_t end = atomic_load_explicit(&track->loop_region_end, memory_order_relaxed);
        const int valid_region = region && start < end && end <= length_frames;
        if (valid_region && decoder_frame >= end) {
            if (ma_decoder_seek_to_pcm_frame(&decoder, start) != MA_SUCCESS) {
                atomic_store_explicit(&track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release);
                break;
            }
            decoder_frame = start;
        }
        if (valid_region && end - decoder_frame < request_frames) {
            request_frames = (ma_uint32)(end - decoder_frame);
        }
        result = ma_decoder_read_pcm_frames(
            &decoder, stream->interleaved, request_frames, &frames_read
        );
        decoder_frame += frames_read;
        if (frames_read > 0u) {
            if (atomic_load_explicit(
                    &track->file_stream_requested_generation, memory_order_acquire
                ) != applied_generation) {
                continue;
            }
            int32_t written = tunner_file_stream_write(
                &track->pcm_ring, stream->interleaved, (uint32_t)frames_read
            );
            if (written < 0 || (ma_uint64)written != frames_read) {
                atomic_store_explicit(
                    &track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release
                );
                break;
            }
        }
        if (result == MA_AT_END && valid_region && decoder_frame >= end) {
            continue;
        }
        if (result == MA_AT_END) {
            atomic_store_explicit(
                &track->file_stream_state, TUNNER_FILE_STREAM_EOF,
                memory_order_release
            );
            /* Empty files with loop enabled must still yield to the OS. */
            if (frames_read == 0u) tunner_file_stream_sleep();
            continue;
        }
        if (result != MA_SUCCESS) {
            atomic_store_explicit(
                &track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release
            );
            break;
        }
        if (frames_read == 0u) {
            atomic_store_explicit(
                &track->file_stream_state, TUNNER_FILE_STREAM_EOF, memory_order_release
            );
            continue;
        }
    }
    ma_decoder_uninit(&decoder);
    if (atomic_load_explicit(&stream->stop_requested, memory_order_acquire) != 0u) {
        atomic_store_explicit(
            &track->file_stream_state, TUNNER_FILE_STREAM_STOPPED, memory_order_release
        );
    }
#else
    TunnerTrack* track = &stream->engine->tracks[stream->track_index];
    atomic_store_explicit(
        &track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release
    );
#endif
}

#if defined(_WIN32) || defined(_WIN64)
static DWORD WINAPI tunner_file_stream_thread(LPVOID data) {
    tunner_file_stream_run((TunnerFileStream*)data);
    return 0;
}
#else
static void* tunner_file_stream_thread(void* data) {
    tunner_file_stream_run((TunnerFileStream*)data);
    return NULL;
}
#endif

static void tunner_file_stream_free(TunnerFileStream* stream) {
    if (stream == NULL) return;
    free(stream->path);
    free(stream->interleaved);
    free(stream);
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_start_file_stream(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    const char* file_path
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS ||
        file_path == NULL || file_path[0] == '\0') {
        return -1;
    }
#if !TUNNER_HAS_MINIAUDIO
    return -3;
#else
    TunnerTrack* track = &engine->tracks[track_index];
    if (track->file_stream != NULL) {
        return -2;
    }
    size_t path_size = strlen(file_path) + 1u;
    TunnerFileStream* stream = (TunnerFileStream*)calloc(1, sizeof(*stream));
    if (stream == NULL) return -4;
    stream->path = (char*)malloc(path_size);
    stream->interleaved = (float*)malloc(
        TUNNER_FILE_STREAM_BLOCK_FRAMES * 2u * sizeof(float)
    );
    if (stream->path == NULL || stream->interleaved == NULL) {
        tunner_file_stream_free(stream);
        return -4;
    }
    memcpy(stream->path, file_path, path_size);
    stream->engine = engine;
    stream->track_index = track_index;
    atomic_init(&stream->stop_requested, 0u);
    atomic_init(&stream->length_frames, 0u);
    atomic_store_explicit(&track->file_stream_ready, 0u, memory_order_release);
    atomic_store_explicit(&track->file_stream_requested_generation, 0u, memory_order_release);
    atomic_store_explicit(&track->file_stream_published_generation, 0u, memory_order_release);
    atomic_store_explicit(&track->file_stream_seek_frame, 0u, memory_order_release);
    atomic_store_explicit(&track->file_stream_loop_enabled, 0u, memory_order_release);
    track->file_stream = stream;
    atomic_store_explicit(
        &track->file_stream_state, TUNNER_FILE_STREAM_RUNNING, memory_order_release
    );

#if defined(_WIN32) || defined(_WIN64)
    stream->thread = CreateThread(NULL, 0, tunner_file_stream_thread, stream, 0, NULL);
    if (stream->thread == NULL) {
        track->file_stream = NULL;
        atomic_store_explicit(
            &track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release
        );
        tunner_file_stream_free(stream);
        return -5;
    }
#else
    if (pthread_create(&stream->thread, NULL, tunner_file_stream_thread, stream) != 0) {
        track->file_stream = NULL;
        atomic_store_explicit(
            &track->file_stream_state, TUNNER_FILE_STREAM_ERROR, memory_order_release
        );
        tunner_file_stream_free(stream);
        return -5;
    }
#endif
    if (tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_TRACK_SOURCE, track_index, 0u,
            TUNNER_SOURCE_PCM_RING, 0.0f, 0.0f) != 0) {
        (void)_tunner_engine_stop_file_stream(engine, track_index);
        return -6;
    }
    return 0;
#endif
}

TUNNER_ENGINE_INTERNAL int32_t _tunner_engine_stop_file_stream(
    TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) return -1;
    TunnerTrack* track = &engine->tracks[track_index];
    TunnerFileStream* stream = track->file_stream;
    if (stream == NULL) return 0;
    atomic_store_explicit(&stream->stop_requested, 1u, memory_order_release);
#if defined(_WIN32) || defined(_WIN64)
    WaitForSingleObject(stream->thread, INFINITE);
    CloseHandle(stream->thread);
#else
    (void)pthread_join(stream->thread, NULL);
#endif
    track->file_stream = NULL;
    atomic_store_explicit(
        &track->file_stream_state, TUNNER_FILE_STREAM_STOPPED, memory_order_release
    );
    tunner_file_stream_free(stream);
    return tunner_engine_enqueue_scalar(
        engine, TUNNER_CMD_SET_TRACK_SOURCE, track_index, 0u,
        TUNNER_SOURCE_NONE, 0.0f, 0.0f
    );
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_stop_file_stream(
    TunnerAudioEngine* engine,
    uint32_t track_index
) {
    return _tunner_engine_stop_file_stream(engine, track_index);
}

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_file_stream_state(
    const TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) return TUNNER_FILE_STREAM_ERROR;
    return atomic_load_explicit(
        &engine->tracks[track_index].file_stream_state, memory_order_acquire
    );
}

TUNNER_ENGINE_EXPORT uint32_t tunner_engine_get_file_stream_buffered_frames(
    const TunnerAudioEngine* engine,
    uint32_t track_index
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) return 0u;
    const TunnerPcmRing* ring = &engine->tracks[track_index].pcm_ring;
    uint32_t write_idx = atomic_load_explicit(&ring->write_idx, memory_order_acquire);
    uint32_t read_idx = atomic_load_explicit(&ring->read_idx, memory_order_acquire);
    uint32_t buffered = write_idx - read_idx;
    return buffered <= TUNNER_ENGINE_PCM_RING_FRAMES ? buffered : 0u;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_analyze_file_tempo(
    const char* file_path,
    double* out_bpm,
    uint64_t* out_duration_frames,
    uint32_t* out_sample_rate,
    float* out_waveform_summary,
    uint32_t waveform_capacity
) {
    if (file_path == NULL || file_path[0] == '\0' || out_bpm == NULL ||
        out_duration_frames == NULL || out_sample_rate == NULL ||
        out_waveform_summary == NULL ||
        waveform_capacity < TUNNER_DJ_WAVEFORM_BUCKETS * 3u) {
        return -1;
    }
#if !TUNNER_HAS_MINIAUDIO
    return -2;
#else
    ma_decoder_config config = ma_decoder_config_init(
        ma_format_f32, 1u, TUNNER_TEMPO_SAMPLE_RATE
    );
    ma_decoder decoder;
    ma_result result = ma_decoder_init_file(file_path, &config, &decoder);
    if (result != MA_SUCCESS) return -3;

    ma_uint64 duration_frames = 0u;
    (void)ma_decoder_get_length_in_pcm_frames(&decoder, &duration_frames);
    float pcm[TUNNER_TEMPO_CHUNK_FRAMES];
    double window[TUNNER_TEMPO_WINDOW_FRAMES] = {0.0};
    double onset_history[TUNNER_TEMPO_LAG_CAPACITY] = {0.0};
    double correlation[TUNNER_TEMPO_LAG_CAPACITY] = {0.0};
    const uint32_t waveform_buckets = waveform_capacity >= TUNNER_DJ_WAVEFORM_DETAIL_BUCKETS * 3u
        ? TUNNER_DJ_WAVEFORM_DETAIL_BUCKETS : TUNNER_DJ_WAVEFORM_BUCKETS;
    float waveform[TUNNER_DJ_WAVEFORM_DETAIL_BUCKETS * 3u] = {0.0f};
    const double dt = 1.0 / (double)TUNNER_TEMPO_SAMPLE_RATE;
    const double alpha_low = dt / ((1.0 / (2.0 * 3.141592653589793 * 220.0)) + dt);
    const double alpha_high = dt / ((1.0 / (2.0 * 3.141592653589793 * 3800.0)) + dt);
    double low_pass = 0.0;
    double high_pass = 0.0;
    uint64_t samples_seen = 0u;
    uint64_t analysis_frames = 0u;
    double previous_energy = 0.0;
    double maximum_onset = 0.0;

    for (;;) {
        ma_uint64 frames_read = 0u;
        result = ma_decoder_read_pcm_frames(
            &decoder, pcm, TUNNER_TEMPO_CHUNK_FRAMES, &frames_read
        );
        if (result != MA_SUCCESS || frames_read == 0u) break;
        for (ma_uint64 i = 0u; i < frames_read; i++) {
            const double sample = (double)pcm[i];
            low_pass += alpha_low * (sample - low_pass);
            high_pass += alpha_high * (sample - high_pass);
            uint32_t bucket = duration_frames > 0u
                ? (uint32_t)((samples_seen * waveform_buckets) /
                             duration_frames)
                : 0u;
            if (bucket >= waveform_buckets) {
                bucket = waveform_buckets - 1u;
            }
            const double bands[3] = {
                fabs(low_pass), fabs(high_pass - low_pass), fabs(sample - high_pass)
            };
            for (uint32_t band = 0u; band < 3u; band++) {
                const uint32_t index = bucket * 3u + band;
                if (bands[band] > (double)waveform[index]) {
                    waveform[index] = (float)fmin(1.0, bands[band]);
                }
            }
            window[samples_seen % TUNNER_TEMPO_WINDOW_FRAMES] = (double)pcm[i];
            samples_seen++;
            if (samples_seen < TUNNER_TEMPO_WINDOW_FRAMES ||
                (samples_seen - TUNNER_TEMPO_WINDOW_FRAMES) %
                    TUNNER_TEMPO_HOP_FRAMES != 0u) {
                continue;
            }
            double square_sum = 0.0;
            const uint64_t start = samples_seen % TUNNER_TEMPO_WINDOW_FRAMES;
            for (uint32_t k = 0u; k < TUNNER_TEMPO_WINDOW_FRAMES; k++) {
                const double value =
                    window[(start + k) % TUNNER_TEMPO_WINDOW_FRAMES];
                square_sum += value * value;
            }
            const double energy = sqrt(square_sum / TUNNER_TEMPO_WINDOW_FRAMES);
            if (analysis_frames > 0u) {
                const double delta = energy - previous_energy;
                const double onset = delta > 0.0 ? delta : 0.0;
                if (onset > maximum_onset) maximum_onset = onset;
                for (uint32_t lag = 1u;
                     lag < TUNNER_TEMPO_LAG_CAPACITY && lag <= analysis_frames;
                     lag++) {
                    const uint32_t old_index =
                        (uint32_t)((analysis_frames - lag) %
                                   TUNNER_TEMPO_LAG_CAPACITY);
                    correlation[lag] += onset * onset_history[old_index];
                }
                onset_history[analysis_frames % TUNNER_TEMPO_LAG_CAPACITY] = onset;
            }
            previous_energy = energy;
            analysis_frames++;
        }
    }
    ma_decoder_uninit(&decoder);
    *out_duration_frames = (uint64_t)duration_frames;
    *out_sample_rate = TUNNER_TEMPO_SAMPLE_RATE;
    *out_bpm = 0.0;
    memcpy(
        out_waveform_summary, waveform, sizeof(float) * waveform_buckets * 3u
    );

    const double frame_rate =
        (double)TUNNER_TEMPO_SAMPLE_RATE / (double)TUNNER_TEMPO_HOP_FRAMES;
    const uint32_t min_lag = (uint32_t)llround(
        frame_rate * 60.0 / TUNNER_TEMPO_MAX_BPM
    );
    const uint32_t max_lag = (uint32_t)llround(
        frame_rate * 60.0 / TUNNER_TEMPO_MIN_BPM
    );
    if (samples_seen < TUNNER_TEMPO_SAMPLE_RATE ||
        analysis_frames <= max_lag || maximum_onset < 0.001) {
        return 0;
    }

    double best_score = -1.0;
    uint32_t best_lag = (uint32_t)llround(frame_rate * 60.0 / 120.0);
    for (uint32_t lag = min_lag; lag <= max_lag; lag++) {
        const double value = correlation[lag] /
            (double)(analysis_frames - lag);
        const double bpm = frame_rate * 60.0 / (double)lag;
        const double prior_delta = bpm - 120.0;
        const double prior = exp(
            -(prior_delta * prior_delta) / (2.0 * 35.0 * 35.0)
        );
        const uint32_t fast_lag = lag / 2u;
        double octave_penalty = 1.0;
        if (fast_lag >= min_lag) {
            const double fast_value = correlation[fast_lag] /
                (double)(analysis_frames - fast_lag);
            if (fast_value > value * 0.6) octave_penalty = 0.4;
        }
        const double score = value * prior * octave_penalty;
        if (score > best_score) {
            best_score = score;
            best_lag = lag;
        }
    }
    if (best_score <= 0.0 || best_lag <= min_lag || best_lag >= max_lag) {
        if (best_score <= 0.0) return 0;
        *out_bpm = fmin(
            TUNNER_TEMPO_MAX_BPM,
            fmax(TUNNER_TEMPO_MIN_BPM, frame_rate * 60.0 / (double)best_lag)
        );
        return 1;
    }

    const double y1 = correlation[best_lag - 1u] /
        (double)(analysis_frames - best_lag + 1u);
    const double y2 = correlation[best_lag] /
        (double)(analysis_frames - best_lag);
    const double y3 = correlation[best_lag + 1u] /
        (double)(analysis_frames - best_lag - 1u);
    const double denominator = y1 - 2.0 * y2 + y3;
    double exact_lag = (double)best_lag;
    if (denominator != 0.0) {
        const double offset = 0.5 * (y1 - y3) / denominator;
        if (fabs(offset) <= 1.0) exact_lag += offset;
    }
    if (exact_lag <= 0.0) return 0;
    *out_bpm = fmin(
        TUNNER_TEMPO_MAX_BPM,
        fmax(TUNNER_TEMPO_MIN_BPM, frame_rate * 60.0 / exact_lag)
    );
    return 1;
#endif
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_seek_file_stream(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint64_t frame
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) return -1;
    TunnerTrack* track = &engine->tracks[track_index];
    if (track->file_stream == NULL ||
        (atomic_load_explicit(&track->file_stream_state, memory_order_acquire) !=
             TUNNER_FILE_STREAM_RUNNING &&
         atomic_load_explicit(&track->file_stream_state, memory_order_acquire) !=
             TUNNER_FILE_STREAM_EOF)) {
        return -2;
    }
    uint64_t length_frames = atomic_load_explicit(
        &track->file_stream->length_frames, memory_order_acquire
    );
    if (length_frames != 0u && frame > length_frames) return -3;
    atomic_store_explicit(&track->file_stream_seek_frame, frame, memory_order_relaxed);
    (void)atomic_fetch_add_explicit(
        &track->file_stream_requested_generation, 1u, memory_order_release
    );
    atomic_store_explicit(&track->file_stream_state, TUNNER_FILE_STREAM_RUNNING,
                          memory_order_release);
    return 0;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_set_file_stream_loop(
    TunnerAudioEngine* engine,
    uint32_t track_index,
    uint32_t enabled
) {
    if (engine == NULL || track_index >= TUNNER_ENGINE_MAX_TRACKS) return -1;
    TunnerTrack* track = &engine->tracks[track_index];
    if (track->file_stream == NULL) return -2;
    atomic_store_explicit(&track->file_stream_loop_enabled, enabled != 0u,
                          memory_order_release);
    return 0;
}

/* Three one-second windows at 22050 Hz cover the pitch classes in octaves 2–4.
 * This offline function never runs in the audio callback.
 */
#define TUNNER_KEY_SAMPLE_RATE 22050u
#define TUNNER_KEY_WINDOW_FRAMES TUNNER_KEY_SAMPLE_RATE
#define TUNNER_KEY_WINDOWS 3u

TUNNER_ENGINE_EXPORT int32_t tunner_engine_read_file_key_samples(
    const char* file_path, float* output, uint32_t capacity
) {
    if (file_path == NULL || file_path[0] == '\0' || output == NULL ||
        capacity < TUNNER_KEY_WINDOW_FRAMES * TUNNER_KEY_WINDOWS) return -1;
#if !TUNNER_HAS_MINIAUDIO
    return -2;
#else
    ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 1u, TUNNER_KEY_SAMPLE_RATE);
    ma_decoder decoder;
    if (ma_decoder_init_file(file_path, &config, &decoder) != MA_SUCCESS) return -3;
    ma_uint64 length = 0u;
    (void)ma_decoder_get_length_in_pcm_frames(&decoder, &length);
    const double positions[TUNNER_KEY_WINDOWS] = {0.20, 0.50, 0.80};
    ma_uint64 written = 0u;
    uint32_t windows = length > 2u * TUNNER_KEY_WINDOW_FRAMES ? TUNNER_KEY_WINDOWS : 1u;
    for (uint32_t i = 0u; i < windows; i++) {
        if (windows > 1u) {
            ma_uint64 start = (ma_uint64)((double)(length - TUNNER_KEY_WINDOW_FRAMES) * positions[i]);
            if (ma_decoder_seek_to_pcm_frame(&decoder, start) != MA_SUCCESS) continue;
        }
        ma_uint64 count = 0u;
        (void)ma_decoder_read_pcm_frames(&decoder, output + written, TUNNER_KEY_WINDOW_FRAMES, &count);
        written += count;
    }
    ma_decoder_uninit(&decoder);
    return (int32_t)written;
#endif
}
