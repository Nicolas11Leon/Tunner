# DSP-05: Worker nativo de espectro en tiempo real

## Metadatos
- **ID:** DOC-DSP-2026-05 | **Estado:** Draft | **Fecha:** 2026-12-13 | **Fase:** Fase 2

## 1. Resumen Ejecutivo
Tunner ya calcula FFT, croma, acordes y armónicos en un isolate Dart dedicado. DSP-05 se redefine como una ruta C11 opcional en worker nativo separado, con snapshots de espectro legibles por Dart y sin FFT en callback ni UI. Debe demostrar mejora medible frente al worker existente antes de convertirse en predeterminado. Se conserva fallback Dart.

## 2. Contexto y fundamento
El issue supone que no existe FFT espectral en tiempo real. El repositorio tiene `Radix2FftEngine`, análisis de armónicos/croma y `DspSpectralAnalysisFrame` en worker DSP. `Δf = fs / N` y el bin k representa `f_k = k·fs/N`; la ruta C debe mantener ventana y normalización equivalentes. N y hop son configuración explícita.

La geometría conserva el contrato de `TunerDspConstants`: `N = max(4096, analysisWindowSamples(fs))`, que da 4096 a 16/44.1/48 kHz y 8192 a 96 kHz; `H = clamp(analysisWindowSamples/4, 256, 512)`. La FFT de espectro se calcula en cada hop activo. La ventana es Hann simétrica `w[n] = 0.5(1-cos(2πn/(N-1)))`; la escala pico es `2/Σw[n]`, con factor 1/2 en DC y Nyquist. No se cambia el resultado de acordes ni el contrato de dominio.

## 3. Especificación funcional
- **REQ-01:** FFT C11 en worker dedicado, nunca en callback.
- **REQ-02:** buffers/planes preasignados; procesamiento sin asignar ni bloquear.
- **REQ-03:** lectura Dart de snapshot coherente sin mutex/espera activa; `no data` inmediato si cambia versión.
- **REQ-04:** N, tasa, hop, ventana y escala configurables explícitamente.
- **REQ-05:** equivalencia con referencia Dart dentro de tolerancia documentada.
- **REQ-06:** fallback Dart explícito si falta asset o se desactiva C.
- **REQ-07:** C predeterminado solo con mejora reproducible por plataforma.
- **REQ-08:** pérdidas en ring/snapshot separadas de XRUN de hardware.
- **REQ-09:** la integración permanece desactivada por defecto hasta demostrar ventaja en cada target habilitado; las plataformas sin worker C11 usan Dart.
- Configuración inválida falla antes de iniciar; cierre detiene/une antes de liberar; silencio/NaN/Inf producen estado determinista.

## 4. Diseño técnico
El contrato espectral es independiente de FFI; `Radix2FftEngine` sirve como referencia/fallback. Un hilo POSIX C11 consume ventanas completas por ring SPSC de dos entradas y publica magnitudes en tres slots versionados con pin atómico de lectores. La publicación/lectura no espera ni usa mutex; si cambia la versión, Dart descarta el snapshot. El hilo duerme en condición del sistema operativo cuando el ring está vacío; una espera temporizada de 2 ms cubre una señal concurrente que coincida con la transición a sleep. Las asignaciones se hacen al crear/configurar el worker. El backend C se puede cargar como biblioteca dinámica en Linux/Android/macOS y desde símbolos del proceso iOS si se enlaza el asset. Windows compila el stub y conserva Dart. La CI local todavía no cubre los assets/plataforma del worker. El build Android Release valida el fallback, no compila ni empaqueta `tunner_spectrum_worker.c`; ninguna plataforma activa C por defecto.

La llamada de submit copia una ventana y puede devolver `queue full`; no bloquea. La lectura copia el snapshot a memoria persistente de Dart y devuelve no-data ante carrera. El pipeline siempre calcula el espectro vigente con Dart. En modo experimental envía una copia al worker C y observa snapshots solo para instrumentación; no los usa como resultado de análisis porque el protocolo aún no etiqueta cada snapshot con el frame PCM de origen. El cierre normal espera confirmación del isolate después de `join`; el worker C no vive en el callback de audio.

## 5. Rendimiento
Comparar Dart/C11 por target que empaquete el worker: costo de cálculo por ventana, latencia de publicación p50/p95/p99, CPU de proceso, memoria fija reservada, delta RSS y snapshots perdidos. El benchmark CI compila un ejecutable AOT en Linux/macOS; mide CPU con el reloj C de proceso, tamaño exacto de buffers nativos más el struct del worker y delta RSS (métrica ruidosa y dependiente del SO). No representa audio real-time ni uso sostenido. Windows/Android/iOS continúan en fallback hasta que su asset se habilite y exista una matriz propia.

El prototipo Linux JIT previo se mantiene opt-in: en i5-10300H / GCC 13.3, 4096/44.1 kHz, Dart síncrono midió 85/89/124 µs p50/p95/p99; el trabajo interno del hilo C midió 344/478/526 µs. La latencia submit→snapshot fue 1.987/2.137/2.192 ms, incluyendo sondeo con timer de 1 ms. Esta medición no demuestra mejora de cómputo y no habilita C por defecto. El benchmark AOT Linux/macOS ampliará la evidencia; solo habilitar C por target si mejora costo y latencia sin elevar CPU/memoria ni perder snapshots.

CI #1127 midió 300 ventanas sintéticas por host, sin descartes: Linux AOT Dart p50/p95/p99 98/106/117 µs; C interno 84.6/87.6/93.0 µs; submit→snapshot 1999/2007/2025 µs; CPU de proceso 154 µs/ventana. macOS AOT Dart 84/103/107 µs; C interno 57/198/288 µs; submit→snapshot 3125/3527/3583 µs; CPU de proceso 176 µs/ventana. Buffers nativos: 246088 B Linux, 246112 B macOS. RSS varió +573440 B y +360448 B, respectivamente. El sondeo incluye timer de 1 ms; la amplia cola C en macOS y la entrega de varios milisegundos impiden concluir mejora de latencia real. Mantener opt-in y no consumir snapshots como análisis.

## 6. Validación
- [x] Tono compuesto y silencio contra Dart; las magnitudes por bin coinciden con tolerancia absoluta `1e-9`.
- [x] Integración de pipeline y cierre que espera el `join` antes de detener el isolate.
- [x] Benchmark Linux comparativo; resultado sin mejora de tiempo de cálculo para C11.
- [x] Analyze completo, tests focalizados, regresiones DSP-01.12/01.9 y build CMake Linux.
- [x] Android APK Release del fallback Dart compila.
- [x] CI remota completa #1123 en Linux, Android fallback, MCP AOT, Xvfb, shards y quality gate.
- [x] Decisión de esta evaluación: no ampliar assets Android/desktop; C11 no demuestra mejora end-to-end y no está activo por defecto. Las plataformas sin biblioteca usan fallback Dart.
- [x] Impulso y saturación acotada.
- [x] Sweep diferencial de bins 1, 7, 41, 255, N/4 y N/2−1 para N=4096/8192, más 400 ciclos de publicación/lectura que rechazan snapshots rasgados; CI #1123 y suite 7/7 pasan.
- [x] Estrés sostenido de 10 s con ráfagas y reconfiguración N=4096/8192 pasa en CI #1130. El valor predeterminado sigue en Dart.
- [x] CI #1127 ejecuta el benchmark AOT Linux/macOS: 300/300 snapshots y cero pérdidas por host; registra percentiles, CPU de proceso, memoria fija y RSS. La evidencia no habilita C por defecto.
- [ ] Saturación prolongada adicional; otros targets requieren assets y medidas propias.

## 7. Referencias
- [UC-286](../02_use_cases/286_uc_dsp05_native_spectrum_worker.md)
- [ADR-0310](../04_adrs/0310_dsp05_native_spectrum_worker.md)
- `lib/core/audio/domain/radix2_fft_engine.dart`
- `docs/03_technical_specifications/chord_and_chroma_dsp_isolate_fft_specification.md`
