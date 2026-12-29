#include "tunner_audio_engine_internal.h"

/* Muestras de salida por vuelta. En el peor caso, ritmo 4, el remuestreador
 * pide como mucho 511 * 4 + 17 + 4 = 2065 muestras: caben en el bufer
 * intermedio (4096) y en su historial (4096), junto a las 16 anteriores. */
#define TUNNER_TIME_PITCH_CHUNK_FRAMES 512u
/* Capacidad de scratch_raw_l y scratch_raw_r. */
#define TUNNER_TIME_PITCH_MAX_RAW_FRAMES (TUNNER_ENGINE_MAX_BLOCK_FRAMES * 2u)

static void _time_pitch_clear_stages(TunnerTrack* track) {
    tunner_wsola_reset(track->wsola);
    tunner_sinc_reset(track->sinc);
}

TUNNER_ENGINE_INTERNAL void _tunner_time_pitch_reset(TunnerTrack* track) {
    TunnerTimePitch* state = &track->time_pitch;
    _time_pitch_clear_stages(track);
    state->active = 0u;
    state->history_frames = 0u;
    state->file_generation = track->file_stream_consumed_generation;
}

/* 1 si el archivo ha saltado de posicion desde la ultima consulta. */
static int _time_pitch_file_moved(TunnerTrack* track) {
    if (track->time_pitch.file_generation == track->file_stream_consumed_generation) {
        return 0;
    }
    track->time_pitch.file_generation = track->file_stream_consumed_generation;
    return 1;
}

static void _time_pitch_remember(
    TunnerTimePitch* state,
    const float* left,
    const float* right,
    uint32_t frames
) {
    const uint32_t size = TUNNER_FX_SINC_HALF_WIDTH;
    const uint32_t added = frames < size ? frames : size;
    const uint32_t kept = state->history_frames < size - added
                              ? state->history_frames
                              : size - added;
    const uint32_t from = state->history_frames - kept;
    memmove(state->history_l, state->history_l + from, kept * sizeof(float));
    memmove(state->history_r, state->history_r + from, kept * sizeof(float));
    memcpy(state->history_l + kept, left + frames - added, added * sizeof(float));
    memcpy(state->history_r + kept, right + frames - added, added * sizeof(float));
    state->history_frames = kept + added;
}

TUNNER_ENGINE_INTERNAL void _tunner_time_pitch_render(
    TunnerAudioEngine* engine,
    TunnerTrack* track,
    float* out_l,
    float* out_r,
    uint32_t frames
) {
    TunnerTimePitch* state = &track->time_pitch;
    /* Antes de nada: un salto de archivo invalida lo guardado aunque en este
     * bloque no haga falta leer. */
    if (atomic_load_explicit(&track->source_type, memory_order_relaxed) ==
        TUNNER_SOURCE_PCM_RING) {
        (void)_tunner_pcm_ring_sync_generation(track);
    }
    if (_time_pitch_file_moved(track)) {
        _time_pitch_clear_stages(track);
        state->history_frames = 0u;
    }

    if (!state->active) {
        if (track->tempo_ratio == 1.0f && track->pitch_semitones == 0.0f) {
            _tunner_pull_track_source(
                engine, track, NULL, NULL, NULL, out_l, out_r, frames
            );
            if (_time_pitch_file_moved(track)) state->history_frames = 0u;
            _time_pitch_remember(state, out_l, out_r, frames);
            return;
        }
        state->active = 1u;
        tunner_wsola_reset(track->wsola);
        tunner_sinc_prime(
            track->sinc, state->history_l, state->history_r, state->history_frames
        );
    }

    const double tempo = (double)track->tempo_ratio;
    const double key = pow(2.0, (double)track->pitch_semitones / 12.0);
    const double pitch = track->key_lock ? key : tempo * key;
    const double stretch = tempo / pitch;

    /* Las dos vueltas terminan: para una sola trama o una sola muestra, la
     * funcion que pide y la que procesa usan la misma formula. */
    uint32_t done = 0u;
    while (done < frames) {
        const uint32_t left = frames - done;
        const uint32_t want = left < TUNNER_TIME_PITCH_CHUNK_FRAMES
                                  ? left
                                  : TUNNER_TIME_PITCH_CHUNK_FRAMES;
        uint32_t middle = tunner_sinc_input_needed(track->sinc, want, pitch);
        uint32_t stretched = 0u;
        while (stretched < middle) {
            uint32_t raw = tunner_wsola_input_needed(
                track->wsola, middle - stretched, stretch
            );
            if (raw > TUNNER_TIME_PITCH_MAX_RAW_FRAMES) {
                raw = TUNNER_TIME_PITCH_MAX_RAW_FRAMES;
            }
            _tunner_pull_track_source(
                engine, track, NULL, NULL, NULL,
                engine->scratch_raw_l, engine->scratch_raw_r, raw
            );
            if (_time_pitch_file_moved(track)) {
                /* Lo recien leido ya es de la posicion nueva. */
                _time_pitch_clear_stages(track);
                stretched = 0u;
                middle = tunner_sinc_input_needed(track->sinc, want, pitch);
            }
            stretched += tunner_wsola_process_stereo(
                track->wsola,
                engine->scratch_raw_l,
                engine->scratch_raw_r,
                raw,
                engine->scratch_track_l + stretched,
                engine->scratch_track_r + stretched,
                middle - stretched,
                stretch
            );
        }
        done += tunner_sinc_process_stereo(
            track->sinc,
            engine->scratch_track_l,
            engine->scratch_track_r,
            middle,
            out_l + done,
            out_r + done,
            want,
            pitch
        );
    }
}
