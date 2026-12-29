#ifndef TUNNER_DJ_FX_H
#define TUNNER_DJ_FX_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32) || defined(_WIN64)
    #define TUNNER_FX_EXPORT __declspec(dllexport)
#else
    #define TUNNER_FX_EXPORT __attribute__((visibility("default")))
#endif

/**
 * Constantes DSP documentadas (AGENTS.md 5.3):
 * - TUNNER_FX_EQ_LOW_HZ: 250.0 Hz cruce inferior Linkwitz-Riley de 4to orden (24 dB/oct).
 * - TUNNER_FX_EQ_HIGH_HZ: 2500.0 Hz cruce superior Linkwitz-Riley de 4to orden (24 dB/oct).
 * - TUNNER_FX_BUTTERWORTH_Q: 1 / sqrt(2) ~= 0.7071067811865475 para respuesta plana LR4.
 * - TUNNER_FX_DEFAULT_BYPASS_RAMP_MS: 5.0 ms de crossfade lineal por muestra al conmutar bypass.
 * - TUNNER_FX_SINC_HALF_WIDTH: 16 cruces por cero (nucleo windowed-sinc de 32 taps).
 * - TUNNER_FX_WSOLA_WIN_SIZE: 1024 muestras (~21.3 ms a 48 kHz) con salto 512 (50% Hann COLA).
 * - TUNNER_FX_FREEVERB_NUM_COMBS: 8 filtros peine paralelos por canal (topologia Jezar/Freeverb).
 * - TUNNER_FX_FREEVERB_NUM_ALLPASS: 4 filtros paso-todo de Schroeder en serie por canal.
 */
#define TUNNER_FX_EQ_LOW_HZ (250.0f)
#define TUNNER_FX_EQ_HIGH_HZ (2500.0f)
#define TUNNER_FX_STEM_SUB_HZ (160.0f)
#define TUNNER_FX_STEM_LOWMID_HZ (340.0f)
#define TUNNER_FX_STEM_HIGH_HZ (4200.0f)
#define TUNNER_FX_BUTTERWORTH_Q (0.7071067811865475f)
#define TUNNER_FX_DEFAULT_BYPASS_RAMP_MS (5.0f)
#define TUNNER_FX_DELAY_MAX_FRAMES 65536u
#define TUNNER_FX_SINC_HALF_WIDTH 16u
#define TUNNER_FX_SINC_HIST_LEN 4096u
#define TUNNER_FX_WSOLA_WIN_SIZE 1024u
#define TUNNER_FX_WSOLA_HOP_SYNTH 512u
#define TUNNER_FX_WSOLA_TOLERANCE 256u
#define TUNNER_FX_WSOLA_BUF_LEN 8192u
/* La cadena de los platos estira tempo / tono: tempo 0,5 a 2 combinado con
 * +-12 semitonos (tono 0,5 a 2) da de 0,25 a 4. */
#define TUNNER_FX_WSOLA_MIN_RATIO 0.25
#define TUNNER_FX_WSOLA_MAX_RATIO 4.0
#define TUNNER_FX_FREEVERB_NUM_COMBS 8u
#define TUNNER_FX_FREEVERB_NUM_ALLPASS 4u
#define TUNNER_FX_FREEVERB_MAX_COMB_LEN 4096u
#define TUNNER_FX_FREEVERB_MAX_ALLPASS_LEN 1536u

typedef enum TunnerBiquadType {
    TUNNER_BIQUAD_LOWPASS = 0,
    TUNNER_BIQUAD_HIGHPASS = 1,
    TUNNER_BIQUAD_BANDPASS = 2,
    TUNNER_BIQUAD_NOTCH = 3,
    TUNNER_BIQUAD_LOWSHELF = 4,
    TUNNER_BIQUAD_PEAKING = 5,
    TUNNER_BIQUAD_HIGHSHELF = 6,
    TUNNER_BIQUAD_ALLPASS = 7
} TunnerBiquadType;

typedef struct TunnerFxRamp {
    float current;
    float target;
    float step;
    uint32_t remaining;
} TunnerFxRamp;

/**
 * Filtro Biquad estereo Direct Form II Transposed con estado persistente L/R.
 */
typedef struct TunnerBiquad {
    float b0;
    float b1;
    float b2;
    float a1;
    float a2;
    float z1_l;
    float z2_l;
    float z1_r;
    float z2_r;
} TunnerBiquad;

/**
 * Ecualizador aislador de 3 bandas por deck basado en red Linkwitz-Riley de 4to orden
 * (24 dB/oct) con compensacion all-pass en banda grave y rampas por muestra.
 */
typedef struct TunnerDjDeckEq {
    uint32_t sample_rate;
    uint32_t bypassed;
    uint32_t kill_low;
    uint32_t kill_mid;
    uint32_t kill_high;
    float target_low;
    float target_mid;
    float target_high;
    TunnerFxRamp low_ramp;
    TunnerFxRamp mid_ramp;
    TunnerFxRamp high_ramp;
    TunnerFxRamp active_ramp; /* 1.0 = procesado activo, 0.0 = bypass */
    TunnerBiquad lp1_a;
    TunnerBiquad lp1_b;
    TunnerBiquad hp1_a;
    TunnerBiquad hp1_b;
    TunnerBiquad lp2_a;
    TunnerBiquad lp2_b;
    TunnerBiquad hp2_a;
    TunnerBiquad hp2_b;
    TunnerBiquad low_ap2;
} TunnerDjDeckEq;

/**
 * Filtro bipolar resonante de canal (LPF < 0, HPF > 0) con estado persistente y bypass suave.
 */
typedef struct TunnerBipolarFilter {
    uint32_t sample_rate;
    uint32_t bypassed;
    float position;
    TunnerFxRamp wet_ramp; /* 1.0 = filtro activo, 0.0 = bypass */
    TunnerBiquad biquad;
} TunnerBipolarFilter;

/**
 * Punto de lectura de un eco. Al cambiar la distancia se mezclan la lectura
 * vieja y la nueva durante fade_frames muestras. current == 0: sin fijar.
 */
typedef struct TunnerFxDelayTap {
    uint32_t current;
    uint32_t previous;
    uint32_t fade_left;
    uint32_t fade_frames;
} TunnerFxDelayTap;

/**
 * Linea de retardo estereo sincronizable al beat con feedback acotado y crossfade suave.
 */
typedef struct TunnerStereoDelay {
    uint32_t active;
    uint32_t delay_samples;
    uint32_t write_idx;
    float feedback;
    TunnerFxRamp wet_ramp;
    TunnerFxDelayTap tap;
    float buf_l[TUNNER_FX_DELAY_MAX_FRAMES];
    float buf_r[TUNNER_FX_DELAY_MAX_FRAMES];
} TunnerStereoDelay;

/**
 * Remuestreador Windowed-Sinc de banda limitada (Blackman-Harris 32 taps)
 * con filtro anti-aliasing adaptativo para razones > 1.0 y estado continuo entre bloques.
 */
typedef struct TunnerSincResampler {
    uint32_t write_idx;
    uint64_t total_written;
    double read_pos;
    float hist_l[TUNNER_FX_SINC_HIST_LEN];
    float hist_r[TUNNER_FX_SINC_HIST_LEN];
} TunnerSincResampler;

/**
 * Estirador temporal WSOLA (Waveform Similarity Overlap-Add) estereo
 * que modifica tempo conservando pitch y continuidad entre tramas.
 */
typedef struct TunnerWsolaStretcher {
    uint32_t sample_rate;
    uint32_t in_count;
    uint32_t out_read_idx;
    uint32_t out_avail;
    double next_analysis_pos;
    int initialized;
    float hann[TUNNER_FX_WSOLA_WIN_SIZE];
    float in_l[TUNNER_FX_WSOLA_BUF_LEN];
    float in_r[TUNNER_FX_WSOLA_BUF_LEN];
    float ref_l[TUNNER_FX_WSOLA_HOP_SYNTH];
    float ref_r[TUNNER_FX_WSOLA_HOP_SYNTH];
    float ola_l[TUNNER_FX_WSOLA_HOP_SYNTH];
    float ola_r[TUNNER_FX_WSOLA_HOP_SYNTH];
    float out_l[TUNNER_FX_WSOLA_BUF_LEN];
    float out_r[TUNNER_FX_WSOLA_BUF_LEN];
} TunnerWsolaStretcher;

/**
 * Reverberador estereo Freeverb / Schroeder de 8 filtros peine paralelos
 * y 4 filtros paso-todo en serie por canal, con crossfade de bypass sin clics.
 */
typedef struct TunnerFreeverb {
    uint32_t sample_rate;
    uint32_t bypassed;
    float room_size;
    float damping;
    float wet;
    float dry;
    float width;
    TunnerFxRamp active_ramp; /* 1.0 = wet+dry activo, 0.0 = bypass puro */
    uint32_t comb_len_l[TUNNER_FX_FREEVERB_NUM_COMBS];
    uint32_t comb_len_r[TUNNER_FX_FREEVERB_NUM_COMBS];
    uint32_t comb_idx_l[TUNNER_FX_FREEVERB_NUM_COMBS];
    uint32_t comb_idx_r[TUNNER_FX_FREEVERB_NUM_COMBS];
    float comb_store_l[TUNNER_FX_FREEVERB_NUM_COMBS];
    float comb_store_r[TUNNER_FX_FREEVERB_NUM_COMBS];
    float comb_buf_l[TUNNER_FX_FREEVERB_NUM_COMBS][TUNNER_FX_FREEVERB_MAX_COMB_LEN];
    float comb_buf_r[TUNNER_FX_FREEVERB_NUM_COMBS][TUNNER_FX_FREEVERB_MAX_COMB_LEN];
    uint32_t ap_len_l[TUNNER_FX_FREEVERB_NUM_ALLPASS];
    uint32_t ap_len_r[TUNNER_FX_FREEVERB_NUM_ALLPASS];
    uint32_t ap_idx_l[TUNNER_FX_FREEVERB_NUM_ALLPASS];
    uint32_t ap_idx_r[TUNNER_FX_FREEVERB_NUM_ALLPASS];
    float ap_buf_l[TUNNER_FX_FREEVERB_NUM_ALLPASS][TUNNER_FX_FREEVERB_MAX_ALLPASS_LEN];
    float ap_buf_r[TUNNER_FX_FREEVERB_NUM_ALLPASS][TUNNER_FX_FREEVERB_MAX_ALLPASS_LEN];
} TunnerFreeverb;

typedef struct TunnerFftConvolver TunnerFftConvolver;

/* --- API de Rampas y Biquad --- */
TUNNER_FX_EXPORT void tunner_fx_ramp_init(TunnerFxRamp* r, float value);
TUNNER_FX_EXPORT void tunner_fx_ramp_set(
    TunnerFxRamp* r,
    float target,
    float ramp_ms,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT float tunner_fx_ramp_next(TunnerFxRamp* r);

TUNNER_FX_EXPORT void tunner_biquad_init(TunnerBiquad* bq);
TUNNER_FX_EXPORT void tunner_biquad_set_params(
    TunnerBiquad* bq,
    TunnerBiquadType type,
    float frequency_hz,
    float q,
    float gain_db,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT void tunner_biquad_process_stereo(
    TunnerBiquad* bq,
    float* left,
    float* right,
    uint32_t frames
);

/* --- API de EQ Isolator y Filtro Bipolar --- */
TUNNER_FX_EXPORT void tunner_dj_eq_init(TunnerDjDeckEq* eq, uint32_t sample_rate);
TUNNER_FX_EXPORT void tunner_dj_eq_set_band(
    TunnerDjDeckEq* eq,
    uint32_t band,
    float gain_linear,
    uint32_t kill,
    float ramp_ms
);
TUNNER_FX_EXPORT void tunner_dj_eq_set_bypass(
    TunnerDjDeckEq* eq,
    uint32_t bypassed,
    float ramp_ms
);
TUNNER_FX_EXPORT void tunner_dj_eq_process_stereo(
    TunnerDjDeckEq* eq,
    float* left,
    float* right,
    uint32_t frames
);

TUNNER_FX_EXPORT void tunner_bipolar_filter_init(
    TunnerBipolarFilter* f,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT void tunner_bipolar_filter_set(
    TunnerBipolarFilter* f,
    float position,
    uint32_t bypassed,
    float ramp_ms
);
TUNNER_FX_EXPORT void tunner_bipolar_filter_process_stereo(
    TunnerBipolarFilter* f,
    float* left,
    float* right,
    uint32_t frames
);

/* --- API de Stereo Delay --- */
TUNNER_FX_EXPORT void tunner_stereo_delay_init(TunnerStereoDelay* d);
TUNNER_FX_EXPORT void tunner_stereo_delay_set(
    TunnerStereoDelay* d,
    uint32_t active,
    uint32_t delay_samples,
    float feedback,
    float dry_wet,
    float ramp_ms,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT void tunner_stereo_delay_process_stereo(
    TunnerStereoDelay* d,
    float* left,
    float* right,
    uint32_t frames
);

/* --- API de Remuestreo Sinc Bandlimited --- */
TUNNER_FX_EXPORT TunnerSincResampler* tunner_sinc_create(void);
TUNNER_FX_EXPORT void tunner_sinc_destroy(TunnerSincResampler* r);
TUNNER_FX_EXPORT void tunner_sinc_init(TunnerSincResampler* r);
/* Vacia posiciones y contadores sin tocar el historial: apto para audio. */
TUNNER_FX_EXPORT void tunner_sinc_reset(TunnerSincResampler* r);
/* Vacia y deja hasta TUNNER_FX_SINC_HALF_WIDTH muestras como historial, con la
 * lectura justo detras de ellas. */
TUNNER_FX_EXPORT void tunner_sinc_prime(
    TunnerSincResampler* r,
    const float* history_l,
    const float* history_r,
    uint32_t frames
);
/* Muestras de entrada que faltan para producir out_frames. */
TUNNER_FX_EXPORT uint32_t tunner_sinc_input_needed(
    const TunnerSincResampler* r,
    uint32_t out_frames,
    double rate_ratio
);
TUNNER_FX_EXPORT uint32_t tunner_sinc_process_stereo(
    TunnerSincResampler* r,
    const float* in_l,
    const float* in_r,
    uint32_t in_frames,
    float* out_l,
    float* out_r,
    uint32_t max_out_frames,
    double rate_ratio
);
TUNNER_FX_EXPORT uint32_t tunner_sinc_resample_mono(
    const float* in_samples,
    uint32_t in_frames,
    float* out_samples,
    uint32_t max_out_frames,
    double rate_ratio
);

/* --- API de Time-Stretch WSOLA --- */
TUNNER_FX_EXPORT TunnerWsolaStretcher* tunner_wsola_create(uint32_t sample_rate);
TUNNER_FX_EXPORT void tunner_wsola_destroy(TunnerWsolaStretcher* w);
TUNNER_FX_EXPORT void tunner_wsola_init(
    TunnerWsolaStretcher* w,
    uint32_t sample_rate
);
/* Vacia posiciones y contadores sin tocar los buferes: apto para audio. */
TUNNER_FX_EXPORT void tunner_wsola_reset(TunnerWsolaStretcher* w);
/* Muestras de entrada que faltan para producir out_frames. */
TUNNER_FX_EXPORT uint32_t tunner_wsola_input_needed(
    const TunnerWsolaStretcher* w,
    uint32_t out_frames,
    double tempo_ratio
);
TUNNER_FX_EXPORT uint32_t tunner_wsola_process_stereo(
    TunnerWsolaStretcher* w,
    const float* in_l,
    const float* in_r,
    uint32_t in_frames,
    float* out_l,
    float* out_r,
    uint32_t max_out_frames,
    double tempo_ratio
);
TUNNER_FX_EXPORT uint32_t tunner_wsola_stretch_mono(
    const float* in_samples,
    uint32_t in_frames,
    float* out_samples,
    uint32_t max_out_frames,
    double tempo_ratio,
    uint32_t sample_rate
);

/* --- API de Freeverb / Schroeder 8 Combs + 4 All-Pass --- */
TUNNER_FX_EXPORT TunnerFreeverb* tunner_freeverb_create(uint32_t sample_rate);
TUNNER_FX_EXPORT void tunner_freeverb_destroy(TunnerFreeverb* rev);
TUNNER_FX_EXPORT void tunner_freeverb_init(
    TunnerFreeverb* rev,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT void tunner_freeverb_set_params(
    TunnerFreeverb* rev,
    float room_size,
    float damping,
    float wet,
    float dry,
    float width,
    uint32_t bypassed,
    float ramp_ms
);
TUNNER_FX_EXPORT void tunner_freeverb_process_stereo(
    TunnerFreeverb* rev,
    const float* in_l,
    const float* in_r,
    float* out_l,
    float* out_r,
    uint32_t frames
);
TUNNER_FX_EXPORT uint32_t tunner_freeverb_get_comb_count(void);
TUNNER_FX_EXPORT uint32_t tunner_freeverb_get_allpass_count(void);

/* --- API de FFT Radix-2 y Convolucion Particionada O(N log M) --- */
TUNNER_FX_EXPORT void tunner_fft_radix2(
    float* re,
    float* im,
    uint32_t n,
    int32_t inverse
);
TUNNER_FX_EXPORT TunnerFftConvolver* tunner_fft_convolver_create(
    const float* ir,
    uint32_t ir_len,
    uint32_t partition_size
);
TUNNER_FX_EXPORT void tunner_fft_convolver_destroy(TunnerFftConvolver* conv);
TUNNER_FX_EXPORT void tunner_fft_convolver_set_bypass(
    TunnerFftConvolver* conv,
    uint32_t bypassed,
    float ramp_ms,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT void tunner_fft_convolver_process(
    TunnerFftConvolver* conv,
    const float* in_samples,
    float* out_samples,
    uint32_t frames
);
TUNNER_FX_EXPORT uint32_t tunner_fft_convolve_mono(
    const float* signal,
    uint32_t signal_len,
    const float* ir,
    uint32_t ir_len,
    float* out_samples,
    uint32_t max_out_len
);

/**
 * Aislador 4-Stems en tiempo real (Vocals, Drums, Bass, Other) con cruces LR4 de 4 bandas,
 * compensacion all-pass, detector transitorio/armonico y enfoque Mid-Side vocal.
 */
typedef struct TunnerDjStemsIsolator {
    uint32_t sample_rate;
    uint32_t bypassed;
    float target_vocals;
    float target_drums;
    float target_bass;
    float target_other;
    TunnerFxRamp vocals_ramp;
    TunnerFxRamp drums_ramp;
    TunnerFxRamp bass_ramp;
    TunnerFxRamp other_ramp;
    TunnerFxRamp active_ramp;

    /* Red LR4 de 4 bandas (160 Hz, 340 Hz, 4200 Hz) con estado estereo persistente */
    TunnerBiquad sub_lp_a;
    TunnerBiquad sub_lp_b;
    TunnerBiquad sub_hp_a;
    TunnerBiquad sub_hp_b;
    TunnerBiquad lowmid_lp_a;
    TunnerBiquad lowmid_lp_b;
    TunnerBiquad lowmid_hp_a;
    TunnerBiquad lowmid_hp_b;
    TunnerBiquad high_lp_a;
    TunnerBiquad high_lp_b;
    TunnerBiquad high_hp_a;
    TunnerBiquad high_hp_b;

    /* Compensadores all-pass para suma plana 0 dB sin artefactos de fase */
    TunnerBiquad ap_sub_to_lowmid;
    TunnerBiquad ap_sub_to_high;
    TunnerBiquad ap_lowmid_to_high;

    /* Seguidores de envolvente para transitorios percusivos y dominancia Mid-Side */
    float fast_env;
    float slow_env;
    float transient_mask;
    float fast_sub_env;
    float slow_sub_env;
    float sub_transient_mask;
    float fast_high_env;
    float slow_high_env;
    float high_transient_mask;
    float mid_env;
    float side_env;
} TunnerDjStemsIsolator;

/* --- API de Aislamiento 4-Stems (Vocals, Drums, Bass, Other) --- */
TUNNER_FX_EXPORT void tunner_dj_stems_init(
    TunnerDjStemsIsolator* stems,
    uint32_t sample_rate
);
TUNNER_FX_EXPORT void tunner_dj_stems_set_gains(
    TunnerDjStemsIsolator* stems,
    float vocals,
    float drums,
    float bass,
    float other,
    float ramp_ms
);
TUNNER_FX_EXPORT void tunner_dj_stems_set_bypass(
    TunnerDjStemsIsolator* stems,
    uint32_t bypassed,
    float ramp_ms
);
TUNNER_FX_EXPORT void tunner_dj_stems_process_stereo(
    TunnerDjStemsIsolator* stems,
    float* left,
    float* right,
    uint32_t frames
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_DJ_FX_H */
