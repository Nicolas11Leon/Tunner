# Plan de Implementacion: Estimador de frecuencia efectiva con ventanas disjuntas (B-1) y retirada de AudioRingBuffer (I-4)

## Metadatos del Plan

- **ID del Plan:** `PLAN-P1-AUDIO-2026-B1`
- **Titulo de la Implementacion:** Ventanas disjuntas y calentamiento en `SampleRateEstimator`; eliminacion de `AudioRingBuffer`; benchmark de `PitchAnalysisPipeline`
- **Fase del Proyecto:** Fase P1 (Estabilidad y Rendimiento)
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR 0218](../04_adrs/0218_zero_copy_capture_pipeline_and_effective_sample_rate.md) (addendum)
- **Documento Funcional Base:** [DOC-AUDIO-2026-109](../03_technical_specifications/capture_pipeline_zero_copy_and_effective_sample_rate_specification.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Evitar que una unica anomalia de entrega (pre-buffer en rafaga al abrir la captura, o un atasco con perdida de muestras) fije de forma permanente una frecuencia efectiva erronea (hasta 146 cents de error).

### 1.2 Limites del Alcance
- **Incluido:** `SampleRateEstimator`; tests; retirada de `AudioRingBuffer` (solo lo usaba `MemoryStudioAudioInputEngine`); benchmark `tool/bench_pitch_pipeline.dart` y spike 005; addendum en ADR 0218 y especificacion.
- **Excluido:** implementacion del diezmado a 96 kHz (propuesto en el spike 005); persistir la correccion entre reinicios de captura.

## 2. Analisis de Dependencias y Tecnologias
Dart de dominio puro; sin dependencias nuevas ni FFI. No afecta al bucle principal: el estimador se detiene tras `maxCheckpoints`.

## 3. Plan Paso a Paso

### Paso 1: Dominio
- [x] Ventanas disjuntas: tasa por punto de control = muestras / tiempo desde el punto anterior; dos confirmaciones provienen de ventanas sin solape, cada una de al menos 2 s.
- [x] Calentamiento `warmupMicros` = 500 ms (2 x pre-buffer maximo de 250 ms), derivado en la documentacion de la clase.
- [x] Un bloque con elapsed >= 2 puntos de control evalua uno solo y reancla.

### Paso 2: Infraestructura
- [x] `AudioRingBuffer` eliminado (sin lectores); `MemoryStudioAudioInputEngine` ya no copia por cuadro.
- [x] Reevaluacion tras `setInputDevice`/reinicio: cada `startCapture` crea un estimador nuevo; el lapso de ~4.5 s con la frecuencia negociada queda documentado (no se hereda la medida de otro dispositivo).

### Paso 3: Presentacion
Sin cambios.

### Paso 4: Pruebas
- [x] Casos B (pre-buffer), A/G (atasco con perdida), bloque tardio, rafagas a 16000, nominal 24000, jitter a 44100, estancamiento que cruza el segundo punto. Fallan con la implementacion anterior; con `requiredConsecutiveAgreements = 1` fallan los de atasco.
- [x] `flutter analyze --no-fatal-infos`; `flutter test test/core/audio test/features/tuner test/golden_acoustic`.

## 4. Estrategia de Rollback
Revertir el commit del estimador restaura el comportamiento anterior; el contrato publico (`addSamples`, `effectiveRate`, `isSettled`) no cambia.

## 5. Criterios de Aceptacion
- [x] Reglas de AGENTS.md; sin busy-waiting.
- [x] Pruebas en verde; ADR 0218 y especificacion actualizados.
- [ ] Aprobacion del mantenedor.
