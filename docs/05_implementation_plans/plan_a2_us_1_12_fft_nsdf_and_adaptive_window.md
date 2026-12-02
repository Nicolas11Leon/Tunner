# Plan de Implementacion: A2-US-1.12 NSDF por FFT, Ventana Adaptativa y Spike de Latencia por Plataforma

## Metadatos del Plan

- **ID del Plan:** `PLAN-P1-AUDIO-2026-112`
- **Titulo de la Implementacion:** `NSDF por teorema de Wiener-Khinchin via FFT (C FFI + fallback Pure Dart), ventana adaptativa por instrumento, descarte de backlog y refinamiento espectral > 2 kHz`
- **Fase del Proyecto:** `Fase P1 (Auditoria v2: estabilidad y rendimiento)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR 0222](../04_adrs/0222_fft_nsdf_and_adaptive_window.md)
- **Documento Funcional Base:** [DOC-AUDIO-2026-112](../03_technical_specifications/fft_nsdf_adaptive_window_and_backlog_specification.md)
- **Caso de Uso:** [UC-220](../02_use_cases/220_uc_fft_nsdf_adaptive_window_and_backlog_drop.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Reducir la complejidad computacional de la funcion NSDF en `McleodPitchMethod` de $O(N \cdot L)$ a $O(N \log N)$ mediante el teorema de Wiener-Khinchin (FFT real empaquetada en C99 dentro de `libtunner_dsp` y fallback equivalente en Dart puro), conectar `NativeDspFfiBridge` dentro del Isolate DSP en tiempo real (`PitchDetectorService`), reducir la latencia de analisis mediante ventana adaptativa por instrumento (e.g. `2048` para guitarra/voz, `4096` para instrumentos graves bajo `55 Hz`), hop `256-512` y politica de descarte de backlog, resolver el sesgo espectral $> 2\text{ kHz}$ (`DSP-02`), y documentar mediciones reales de latencia en el Spike 002.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `native/dsp/tunner_dsp.h` y `native/dsp/tunner_dsp.c`: implementacion C99 en doble precision de FFT real empaquetada y `tunner_nsdf_fft` con scratch preasignado por el llamador (sin `malloc`/`free` por hop).
  - `lib/core/audio/domain/ffi/i_native_dsp_bridge.dart`, `native_dsp_bridge_fallback.dart`, `lib/core/audio/infrastructure/ffi/native_dsp_ffi_bridge_native.dart` y `native_dsp_ffi_bridge_stub.dart`: exposicion segura de `computeNsdf`.
  - `lib/features/tuner/domain/mcleod_pitch_method.dart`: NSDF por FFT en Dart puro (teorema de Wiener-Khinchin con FFT real empaquetada radix-2), delegacion a `INativeDspBridge.computeNsdf`, buffers en `McleodScratch`, y refinamiento espectral por encima de `2 kHz`.
  - `lib/features/tuner/domain/tuner_dsp_constants.dart`, `instrument_acoustic_filter.dart`, `pitch_analysis_pipeline.dart`: ventana adaptativa por frecuencia minima del instrumento (`55 Hz` umbral sub-grave) y hop en tiempo real en `[256, 512]`.
  - `lib/features/tuner/data/pitch_detector_service.dart` y `lib/features/tuner/presentation/tuner_viewmodel.dart`: instanciacion de `NativeDspFfiBridge` dentro del Isolate DSP, propagacion de frecuencia minima del instrumento (incluyendo voz), y politica de descarte de frames obsoletos en cola (backlog drop).
  - `test/golden_acoustic/pitch_truth_corpus_test.dart`: verificacion y reactivacion de casos `DSP-02` $> 2\text{ kHz}$.
  - `docs/spikes/002_pitch_latency_by_platform.md` y `docs/04_adrs/0222_fft_nsdf_and_adaptive_window.md` con benchmarks reales en AOT sobre esta maquina.
- **Excluido (Out-of-Scope):**
  - Modificacion de archivos Xcode de macOS/iOS para compilar `libtunner_dsp` (se documenta el estado real por plataforma en el Spike 002).
  - Eliminacion de `tunner_autocorrelate` C existente (se conserva por compatibilidad de ABI y pruebas unitarias existentes).
  - Cambios en `lib/` que agreguen ciclos de importacion o dependencias `domain -> data/infrastructure/flutter`.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK `3.11.x` / Flutter `3.41.9`.
  - Compilacion nativa C99 (`cmake`, `gcc`/`clang` con `-O3 -fPIC`) via `scripts/build_native_dsp.sh` hacia `build/native/libtunner_dsp.so` (nunca en la raiz del repositorio, respetando A2-US-0.8).
  - Cero nuevas dependencias externas en `pubspec.yaml`.
- **Riesgo Tecnologico:**
  - Introduce nueva funcion C FFI (`tunner_nsdf_fft`) con gestion determinista de memoria en `_NativeScratchPool` dentro del Isolate DSP.
  - No bloquea el hilo principal de Flutter: todo el calculo FFT/NSDF corre en el worker Isolate y los buffers se preasignan en `McleodScratch` y `_NativeScratchPool`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Modelos Matemáticos y Entidades Puras)
- [x] Extender `INativeDspBridge` con `computeNsdf` manteniendo compatibilidad con `NativeDspBridgeFallback`.
- [x] Implementar en `McleodPitchMethod` el calculo de NSDF $O(N \log N)$ por Wiener-Khinchin mediante FFT real empaquetada en Dart puro con buffers preasignados en `McleodScratch`.
- [x] Implementar refinamiento espectral por encima de `2000 Hz` usando DTFT/FFT con ventana de Hann alrededor del candidato MPM.
- [x] Incorporar en `TunerDspConstants`, `InstrumentAcousticFilterConfig` y `PitchAnalysisPipeline` la ventana adaptativa por instrumento (`< 55 Hz` -> `4096`; `>= 55 Hz` -> `2048` a 44.1/48 kHz) y hop en tiempo real `[256, 512]`.

### Paso 2: Capa Nativa C99 e Infraestructura / Datos
- [x] Implementar FFT real empaquetada y `tunner_nsdf_fft` en `native/dsp/tunner_dsp.h` y `native/dsp/tunner_dsp.c`; compilar `build/native/libtunner_dsp.so`.
- [x] Conectar `tunner_nsdf_fft` en `NativeDspFfiBridge` (`native_dsp_ffi_bridge_native.dart`) con scratch nativo reutilizable y paridad con fallback Dart.
- [x] Instanciar `NativeDspFfiBridge` dentro de `PitchDetectorService._dspWorkerEntryPointWithConfig` con liberacion determinista y politica de descarte de backlog (frames con antiguedad > presupuesto de latencia).

### Paso 3: Capa de Presentacion
- [x] Asegurar en `TunerViewModel._syncInstrumentAcousticFilter` que la configuracion de ventana adaptativa de voz e instrumentos se propague al servicio sin romper aislamiento ni rangos universales.

### Paso 4: Pruebas, Benchmarking Real y Documentacion
- [x] Crear benchmark reproducible (`tool/bench_pitch_latency_by_platform.dart`) y medir en AOT `O(N*L)` vs Wiener-Khinchin FFT (Dart y C FFI) y ventanas `2048`/`4096`.
- [x] Escribir `docs/spikes/002_pitch_latency_by_platform.md` con mediciones reales y notas por plataforma, y `docs/04_adrs/0222_fft_nsdf_and_adaptive_window.md`.
- [x] Verificar `test/golden_acoustic/pitch_truth_corpus_test.dart` y reactivar los casos `DSP-02` $> 2\text{ kHz}$ corregidos.
- [x] Anadir suite integral de pruebas unitarias y de integracion para A2-US-1.12.
- [x] Ejecutar `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-pub`, y `flutter test --no-pub` en verde.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** commit base en `origin/qa` previo a la rama `audit2/p1/us-1-12-nsdf-por-fft-ventana-adaptativa-y`.
- **Mitigacion Inmediata:** si la libreria nativa fallara en tiempo de ejecucion, `NativeDspFfiBridge` y `McleodPitchMethod` conmutan automaticamente al fallback FFT en Dart puro sin caida de servicio; si la politica de backlog o refinamiento requiriera ajuste, los umbrales estan parametrizados en `TunerDspConstants` y `McleodPitchMethod`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a [AGENTS.md](../../AGENTS.md) (sin emojis, sin ciclos ni violaciones ARCH-07).
- [ ] Cero busy-waiting y cero asignaciones $O(N)$ en regimen estacionario.
- [ ] `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-pub`, y `flutter test --no-pub` (`test/features/tuner/`, `test/golden_acoustic/pitch_truth_corpus_test.dart`, `test/core/audio/`, `test/core/architecture/`) en verde.
- [ ] Spike 002 con datos reales medidos, ADR 0222, especificacion tecnica y caso de uso completos.
