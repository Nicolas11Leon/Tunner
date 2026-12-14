#ifndef TUNNER_AUDIO_ENGINE_RESAMPLER_H
#define TUNNER_AUDIO_ENGINE_RESAMPLER_H

#include <stdint.h>

typedef struct TunnerClipResampler TunnerClipResampler;

TunnerClipResampler* tunner_clip_resampler_create(void);
void tunner_clip_resampler_destroy(TunnerClipResampler* resampler);
float tunner_clip_resampler_sample(
    const TunnerClipResampler* resampler,
    const float* samples,
    uint32_t frame_count,
    double position,
    uint32_t loop,
    double step
);
void tunner_clip_resampler_sample_stereo(
    const TunnerClipResampler* resampler,
    const float* left,
    const float* right,
    uint32_t frame_count,
    double position,
    uint32_t loop,
    double step,
    float* out_left,
    float* out_right
);
void tunner_clip_resampler_sample_stereo_scalar(
    const TunnerClipResampler* resampler,
    const float* left,
    const float* right,
    uint32_t frame_count,
    double position,
    uint32_t loop,
    double step,
    float* out_left,
    float* out_right
);

#endif
