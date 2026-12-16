#ifndef TUNNER_DSP_H
#define TUNNER_DSP_H

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32) || defined(_WIN64)
    #define TUNNER_EXPORT __declspec(dllexport)
#else
    #define TUNNER_EXPORT __attribute__((visibility("default")))
#endif

/**
 * Aplica una ganancia lineal uniforme al búfer de audio en punto flotante de 32 bits.
 * Optimizado para vectorización SIMD desenrollando el bucle en bloques de 4 elementos.
 *
 * @param buffer Puntero a las muestras continuas de audio.
 * @param length Numero total de muestras en el bufer.
 * @param gain Factor multiplicador de ganancia lineal.
 */
TUNNER_EXPORT void tunner_apply_gain(float* buffer, int length, float gain);

/**
 * Calcula la suma vectorial lineal de dos senales de audio de 32 bits (out = a + b).
 * Optimizado para vectorización SIMD desenrollando el bucle en bloques de 4 elementos.
 *
 * @param a Puntero al primer bufer de entrada.
 * @param b Puntero al segundo bufer de entrada.
 * @param out Puntero al bufer de salida preasignado.
 * @param length Numero total de elementos a procesar.
 */
TUNNER_EXPORT void tunner_vector_sum(const float* a, const float* b, float* out, int length);

/**
 * Realiza la autocorrelación directa en el dominio temporal para estimación de pitch.
 * Suma acumulada de productos cruzados optimizada para operaciones vectoriales.
 *
 * @param input Puntero a la senal de audio de entrada.
 * @param input_length Tamano del bufer de entrada.
 * @param output Puntero al bufer de salida que almacenara los coeficientes de correlacion.
 * @param output_length Cantidad de retardos (lags) a calcular.
 */
TUNNER_EXPORT void tunner_autocorrelate(const float* input, int input_length, float* output, int output_length);

/**
 * Devuelve la cantidad minima de elementos `double` requeridos en el buffer
 * `scratch` para ejecutar `tunner_nsdf_fft` sin asignaciones dinamicas.
 *
 * @param input_length Cantidad de muestras de la ventana de entrada N.
 * @param max_lag Retardo maximo solicitado (clamped a N - 2).
 * @return Tamano requerido de `scratch` en elementos `double` (0 si invalido).
 */
TUNNER_EXPORT int tunner_nsdf_fft_scratch_size(int input_length, int max_lag);

/**
 * Calcula la Funcion de Diferencia Cuadrada Normalizada (NSDF) en O(N log N)
 * mediante el teorema de Wiener-Khinchin usando FFT real empaquetada en doble
 * precision y sumas prefijo de energia en O(1) por retardo.
 *
 * @param input Puntero a la senal de entrada en doble precision (longitud N).
 * @param input_length Longitud N de `input`.
 * @param nsdf_out Buffer de salida preasignado de longitud al menos `min(max_lag, N-2) + 1`.
 * @param max_lag Retardo maximo tau a evaluar.
 * @param scratch Buffer de trabajo reutilizable en `double` (ver `tunner_nsdf_fft_scratch_size`).
 * @param scratch_doubles Capacidad del buffer `scratch` en elementos `double`.
 * @return 1 si el calculo fue exitoso, 0 si los parametros o el scratch son invalidos.
 */
TUNNER_EXPORT int tunner_nsdf_fft(
    const double* input,
    int input_length,
    double* nsdf_out,
    int max_lag,
    double* scratch,
    int scratch_doubles
);

/** Opaque bounded FFT worker. The worker owns its thread and all scratch. */
typedef struct TunnerSpectrumWorker TunnerSpectrumWorker;

/**
 * Create a native background spectrum worker. `fft_size` must be a power of
 * two in [4096, 8192], sample_rate must be positive, and the analysis window
 * is symmetric Hann with coherent-peak magnitude scaling matching Dart.
 * Returns NULL when the platform does not provide a supported worker backend.
 */
TUNNER_EXPORT TunnerSpectrumWorker* tunner_spectrum_worker_create(
    int fft_size,
    int sample_rate
);

/**
 * Nonblocking SPSC submission of one complete mono window. Returns 1 when
 * queued, 0 when invalid or the two-window queue is full.
 */
TUNNER_EXPORT int tunner_spectrum_worker_submit(
    TunnerSpectrumWorker* worker,
    const double* samples,
    int sample_count
);

/**
 * Nonblocking read of the latest coherent magnitude snapshot. Returns 1 on
 * success, 0 when no snapshot is ready or publication races the read.
 */
TUNNER_EXPORT int tunner_spectrum_worker_read(
    TunnerSpectrumWorker* worker,
    double* magnitudes,
    int magnitude_capacity,
    int* magnitude_count,
    unsigned long long* generation,
    unsigned long long* processing_nanoseconds
);

/** Stop, join and free a worker created by `tunner_spectrum_worker_create`. */
TUNNER_EXPORT void tunner_spectrum_worker_destroy(TunnerSpectrumWorker* worker);

/** Return process CPU time in nanoseconds, or 0 when the C runtime cannot report it. */
TUNNER_EXPORT unsigned long long tunner_dsp_process_cpu_nanoseconds(void);

/** Return worker struct plus its explicitly allocated fixed buffers in bytes. */
TUNNER_EXPORT unsigned long long tunner_spectrum_worker_allocated_bytes(
    const TunnerSpectrumWorker* worker
);

#ifdef __cplusplus
}
#endif

#endif /* TUNNER_DSP_H */
