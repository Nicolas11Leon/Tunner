# Plan de Implementacion: A2-US-1.9 Pipeline de captura sin copias y frecuencia de muestreo efectiva

## Metadatos del Plan

- **ID del Plan:** `PLAN-P1-AUDIO-2026-109`
- **Titulo de la Implementacion:** `Pipeline de captura sin copias redundantes, scratch preasignado y frecuencia de muestreo efectiva`
- **Fase del Proyecto:** `Fase P1 (Auditoria v2: estabilidad y rendimiento)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR 0218](../04_adrs/0218_zero_copy_capture_pipeline_and_effective_sample_rate.md)
- **Documento Funcional Base:** [DOC-AUDIO-2026-109](../03_technical_specifications/capture_pipeline_zero_copy_and_effective_sample_rate_specification.md)
- **Caso de Uso:** [UC-219](../02_use_cases/219_uc_capture_with_effective_sample_rate_and_zero_copy_pipeline.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Entregar realmente lo que describia el PR #402 (integrado sin codigo): propagar la frecuencia de muestreo efectiva de la plataforma hasta el worker DSP, reducir las copias de la ruta de captura a una por bloque y eliminar asignaciones $O(N)$ del estimador, documentando la derivacion de cada constante DSP.

### 1.2 Limites del Alcance
- **Incluido:** `IStudioAudioInputEngine`, `AudioPcmFrame`, `StudioAudioInputEngine`, `MemoryStudioAudioInputEngine`, `SampleRateEstimator`, `PitchDetectorService` (handshake, reinicio, transferencia), `PitchAnalysisPipeline`, `Pcm16ChunkDecoder`, `McleodScratch`, `SignalConditioningFilter.conditionInto`, `TunerDspConstants`, pruebas y documentacion.
- **Excluido:** mover el estimador a FFI nativo, ventana adaptativa por registro, cambios de UI, backends de `record` (no modificables).

## 2. Analisis de Dependencias y Tecnologias

- Dart SDK/Flutter: versiones estables vigentes del proyecto (Flutter 3.41.9). `TransferableTypedData` es parte de `dart:isolate`; sin dependencias nuevas.
- Plugin `record` 6.2.1: sin API de frecuencia efectiva; se usa negociacion mas medicion.
- Riesgo: sin FFI nuevo; afecta solo al Isolate DSP, no al bucle principal de Flutter.

## 3. Plan Paso a Paso de Ejecucion

### Paso 1: Capa de Dominio
- [x] `effectiveSampleRate` en `IStudioAudioInputEngine`; `AudioPcmFrame` perezoso.
- [x] `SampleRateEstimator`, `TunerDspConstants`, `Pcm16ChunkDecoder`, `PitchAnalysisPipeline`, `McleodScratch`, `conditionInto`.
- [x] Derivacion de constantes en la especificacion (sin numeros magicos).

### Paso 2: Capa de Infraestructura
- [x] `StudioAudioInputEngine`: negociacion por plataforma, medicion, cuadros con la efectiva, sin anillo muerto.
- [x] `PitchDetectorService`: handshake con la vigente, reenvio por cambio, `TransferableTypedData` en ambos sentidos, reinicio tras caida con la vigente.

### Paso 3: Capa de Presentacion
- [x] Sin cambios de widgets; `onAudioWindowCaptured` entrega `Float64List`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Pruebas nuevas descritas en la especificacion (seccion 6); dobles de prueba existentes actualizados.
- [x] `flutter analyze --no-fatal-infos` sin hallazgos.
- [x] `flutter test test/features/tuner test/core/audio test/golden_acoustic` en verde.

## 4. Estrategia de Rollback

- **Punto de Restauracion Git:** commit base `3c2bf8d` (`origin/qa`).
- **Mitigacion Inmediata:** revertir el PR; la interfaz publica nueva es aditiva salvo `effectiveSampleRate` en `IStudioAudioInputEngine`.

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido a [AGENTS.md](../../AGENTS.md).
- [x] Cero busy-waiting: el estimador se evalua por evento de bloque, sin temporizadores ni bucles.
- [x] Pruebas unitarias pasando.
- [x] Documentacion tecnica, ADR 0218 y caso de uso redactados; ADR de CI Linux renumerado a 0217 (colision con 0215) y ADR 0211 marcado como parcialmente reemplazado.
- [ ] Aprobacion explicita del mantenedor principal (pendiente de revision del PR).
