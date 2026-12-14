#ifndef TUNNER_BINAURAL_PANNER_H
#define TUNNER_BINAURAL_PANNER_H

#include <stdint.h>

#define TUNNER_BINAURAL_DELAY_SAMPLES 64u
#define TUNNER_BINAURAL_COMMAND_ID 34u

typedef struct TunnerBinauralRamp {
    float current;
    float target;
    float step;
    uint32_t remaining;
} TunnerBinauralRamp;

typedef struct TunnerBinauralPanner {
    uint32_t write_index;
    float left_delay_buffer[TUNNER_BINAURAL_DELAY_SAMPLES];
    float right_delay_buffer[TUNNER_BINAURAL_DELAY_SAMPLES];
    float left_filter_state;
    float right_filter_state;
    TunnerBinauralRamp mix;
    TunnerBinauralRamp left_delay;
    TunnerBinauralRamp right_delay;
    TunnerBinauralRamp left_alpha;
    TunnerBinauralRamp right_alpha;
    TunnerBinauralRamp left_gain;
    TunnerBinauralRamp right_gain;
} TunnerBinauralPanner;

void tunner_binaural_panner_init(TunnerBinauralPanner* panner);
void tunner_binaural_panner_set(
    TunnerBinauralPanner* panner,
    uint32_t enabled,
    float azimuth_degrees,
    float ramp_ms,
    uint32_t sample_rate
);
void tunner_binaural_panner_process_stereo(
    TunnerBinauralPanner* panner,
    float* left,
    float* right,
    uint32_t frame_count
);

#endif
