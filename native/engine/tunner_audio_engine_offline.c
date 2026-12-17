#include "tunner_audio_engine_internal.h"

#include <stdio.h>

typedef struct TunnerOfflineMaskBackup {
    uint32_t solo[TUNNER_ENGINE_MAX_TRACKS];
    TunnerRamp audible_ramp[TUNNER_ENGINE_MAX_TRACKS];
} TunnerOfflineMaskBackup;

static int32_t _tunner_validate_track_mask(uint32_t track_mask) {
    const uint32_t valid_mask = (1u << TUNNER_ENGINE_MAX_TRACKS) - 1u;
    return ((track_mask & ~valid_mask) == 0u) ? 0 : -1;
}

static void _tunner_apply_offline_track_mask(
    TunnerAudioEngine* engine,
    uint32_t track_mask,
    TunnerOfflineMaskBackup* backup
) {
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        TunnerTrack* track = &engine->tracks[t];
        backup->solo[t] = track->solo;
        backup->audible_ramp[t] = track->audible_ramp;
        uint32_t selected = (track_mask & (1u << t)) ? 1u : 0u;
        track->solo = selected;
        float audible = (!track->mute && selected) ? 1.0f : 0.0f;
        _tunner_ramp_init(&track->audible_ramp, audible);
    }
}

static void _tunner_restore_offline_track_mask(
    TunnerAudioEngine* engine,
    const TunnerOfflineMaskBackup* backup
) {
    for (uint32_t t = 0u; t < TUNNER_ENGINE_MAX_TRACKS; t++) {
        engine->tracks[t].solo = backup->solo[t];
        engine->tracks[t].audible_ramp = backup->audible_ramp[t];
    }
}

static void _tunner_write_u16_le(uint8_t* dst, uint16_t v) {
    dst[0] = (uint8_t)(v & 0xFFu);
    dst[1] = (uint8_t)((v >> 8) & 0xFFu);
}

static void _tunner_write_u32_le(uint8_t* dst, uint32_t v) {
    dst[0] = (uint8_t)(v & 0xFFu);
    dst[1] = (uint8_t)((v >> 8) & 0xFFu);
    dst[2] = (uint8_t)((v >> 16) & 0xFFu);
    dst[3] = (uint8_t)((v >> 24) & 0xFFu);
}

static float _tunner_sanitize_sample(float x) {
    if (!isfinite(x)) return 0.0f;
    if (x > 1.0f) return 1.0f;
    if (x < -1.0f) return -1.0f;
    return x;
}

static void _tunner_encode_wav_chunk(
    const float* left,
    const float* right,
    uint32_t frames,
    uint32_t bits_per_sample,
    uint8_t* out_bytes
) {
    if (bits_per_sample == TUNNER_WAV_PCM16) {
        /* 16-bit signed linear PCM full-scale amplitude: 2^15 - 1 = 32767. */
        const float scale = 32767.0f;
        for (uint32_t i = 0u; i < frames; i++) {
            float l = _tunner_sanitize_sample(left[i]);
            float r = _tunner_sanitize_sample(right[i]);
            int32_t il = (int32_t)lrintf(l * scale);
            int32_t ir = (int32_t)lrintf(r * scale);
            if (il > 32767) il = 32767;
            if (il < -32767) il = -32767;
            if (ir > 32767) ir = 32767;
            if (ir < -32767) ir = -32767;
            _tunner_write_u16_le(out_bytes + (size_t)i * 4u, (uint16_t)(int16_t)il);
            _tunner_write_u16_le(out_bytes + (size_t)i * 4u + 2u, (uint16_t)(int16_t)ir);
        }
    } else if (bits_per_sample == TUNNER_WAV_PCM24) {
        /* 24-bit signed linear PCM full-scale amplitude: 2^23 - 1 = 8388607. */
        const double scale = 8388607.0;
        for (uint32_t i = 0u; i < frames; i++) {
            double l = (double)_tunner_sanitize_sample(left[i]);
            double r = (double)_tunner_sanitize_sample(right[i]);
            int32_t il = (int32_t)llround(l * scale);
            int32_t ir = (int32_t)llround(r * scale);
            if (il > 8388607) il = 8388607;
            if (il < -8388607) il = -8388607;
            if (ir > 8388607) ir = 8388607;
            if (ir < -8388607) ir = -8388607;
            uint32_t ul = (uint32_t)il;
            uint32_t ur = (uint32_t)ir;
            size_t base = (size_t)i * 6u;
            out_bytes[base + 0u] = (uint8_t)(ul & 0xFFu);
            out_bytes[base + 1u] = (uint8_t)((ul >> 8) & 0xFFu);
            out_bytes[base + 2u] = (uint8_t)((ul >> 16) & 0xFFu);
            out_bytes[base + 3u] = (uint8_t)(ur & 0xFFu);
            out_bytes[base + 4u] = (uint8_t)((ur >> 8) & 0xFFu);
            out_bytes[base + 5u] = (uint8_t)((ur >> 16) & 0xFFu);
        }
    } else {
        for (uint32_t i = 0u; i < frames; i++) {
            float l = isfinite(left[i]) ? left[i] : 0.0f;
            float r = isfinite(right[i]) ? right[i] : 0.0f;
            uint32_t ul = 0u;
            uint32_t ur = 0u;
            memcpy(&ul, &l, sizeof(uint32_t));
            memcpy(&ur, &r, sizeof(uint32_t));
            _tunner_write_u32_le(out_bytes + (size_t)i * 8u, ul);
            _tunner_write_u32_le(out_bytes + (size_t)i * 8u + 4u, ur);
        }
    }
}

static int32_t _tunner_write_wav_header(
    FILE* fp,
    uint32_t sample_rate,
    uint32_t bits_per_sample,
    uint32_t data_bytes
) {
    uint8_t hdr[44];
    const uint16_t channels = 2u;
    const uint16_t audio_format = (bits_per_sample == TUNNER_WAV_IEEE_FLOAT32) ? 3u : 1u;
    const uint16_t block_align = (uint16_t)(channels * (bits_per_sample / 8u));
    const uint32_t byte_rate = sample_rate * (uint32_t)block_align;

    memcpy(hdr + 0, "RIFF", 4);
    _tunner_write_u32_le(hdr + 4, 36u + data_bytes);
    memcpy(hdr + 8, "WAVE", 4);
    memcpy(hdr + 12, "fmt ", 4);
    _tunner_write_u32_le(hdr + 16, 16u);
    _tunner_write_u16_le(hdr + 20, audio_format);
    _tunner_write_u16_le(hdr + 22, channels);
    _tunner_write_u32_le(hdr + 24, sample_rate);
    _tunner_write_u32_le(hdr + 28, byte_rate);
    _tunner_write_u16_le(hdr + 32, block_align);
    _tunner_write_u16_le(hdr + 34, (uint16_t)bits_per_sample);
    memcpy(hdr + 36, "data", 4);
    _tunner_write_u32_le(hdr + 40, data_bytes);

    return (fwrite(hdr, 1u, sizeof(hdr), fp) == sizeof(hdr)) ? 0 : -2;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_render_offline_block(
    TunnerAudioEngine* engine,
    float* out_left,
    float* out_right,
    uint32_t frame_count,
    uint32_t track_mask
) {
    if (engine == NULL ||
        out_left == NULL ||
        out_right == NULL ||
        frame_count == 0u ||
        _tunner_validate_track_mask(track_mask) != 0) {
        return -1;
    }
    if (tunner_engine_is_running(engine)) {
        return -4;
    }

    TunnerOfflineMaskBackup backup;
    if (track_mask != 0u) {
        _tunner_apply_offline_track_mask(engine, track_mask, &backup);
    }

    int32_t rc = tunner_engine_render_block_planar(
        engine, NULL, NULL, out_left, out_right, frame_count
    );

    if (track_mask != 0u) {
        _tunner_restore_offline_track_mask(engine, &backup);
    }
    return rc;
}

TUNNER_ENGINE_EXPORT int32_t tunner_engine_bounce_to_wav(
    TunnerAudioEngine* engine,
    const char* wav_path,
    uint64_t total_frames,
    uint32_t block_frames,
    uint32_t track_mask,
    uint32_t bits_per_sample
) {
    if (engine == NULL ||
        wav_path == NULL ||
        wav_path[0] == '\0' ||
        total_frames == 0u ||
        _tunner_validate_track_mask(track_mask) != 0 ||
        (bits_per_sample != TUNNER_WAV_PCM16 &&
         bits_per_sample != TUNNER_WAV_PCM24 &&
         bits_per_sample != TUNNER_WAV_IEEE_FLOAT32)) {
        return -1;
    }
    if (tunner_engine_is_running(engine)) {
        return -4;
    }

    const uint32_t bytes_per_sample = bits_per_sample / 8u;
    const uint32_t block_align = 2u * bytes_per_sample;
    const uint64_t data_bytes_u64 = total_frames * (uint64_t)block_align;
    if (data_bytes_u64 > (uint64_t)(0xFFFFFFFFu - 36u)) {
        return -1;
    }

    uint32_t chunk_frames = (block_frames == 0u) ? engine->block_size : block_frames;
    if (chunk_frames == 0u) chunk_frames = 256u;
    if (chunk_frames > TUNNER_ENGINE_MAX_BLOCK_FRAMES) {
        chunk_frames = TUNNER_ENGINE_MAX_BLOCK_FRAMES;
    }

    float* left_buf = (float*)calloc(chunk_frames, sizeof(float));
    float* right_buf = (float*)calloc(chunk_frames, sizeof(float));
    uint8_t* enc_buf = (uint8_t*)calloc(chunk_frames, (size_t)block_align);
    if (left_buf == NULL || right_buf == NULL || enc_buf == NULL) {
        free(left_buf);
        free(right_buf);
        free(enc_buf);
        return -2;
    }

    FILE* fp = fopen(wav_path, "wb");
    if (fp == NULL) {
        free(left_buf);
        free(right_buf);
        free(enc_buf);
        return -2;
    }

    int32_t status = _tunner_write_wav_header(
        fp, engine->sample_rate, bits_per_sample, (uint32_t)data_bytes_u64
    );

    TunnerOfflineMaskBackup backup;
    if (status == 0 && track_mask != 0u) {
        _tunner_apply_offline_track_mask(engine, track_mask, &backup);
    }

    uint64_t remaining = total_frames;
    while (status == 0 && remaining > 0u) {
        uint32_t n = (remaining > (uint64_t)chunk_frames)
                         ? chunk_frames
                         : (uint32_t)remaining;
        if (tunner_engine_render_block_planar(
                engine, NULL, NULL, left_buf, right_buf, n) != 0) {
            status = -1;
            break;
        }
        _tunner_encode_wav_chunk(left_buf, right_buf, n, bits_per_sample, enc_buf);
        if (fwrite(enc_buf, (size_t)block_align, (size_t)n, fp) != (size_t)n) {
            status = -2;
            break;
        }
        remaining -= (uint64_t)n;
    }

    if (track_mask != 0u) {
        _tunner_restore_offline_track_mask(engine, &backup);
    }

    if (fclose(fp) != 0 && status == 0) {
        status = -2;
    }
    free(left_buf);
    free(right_buf);
    free(enc_buf);
    return status;
}
