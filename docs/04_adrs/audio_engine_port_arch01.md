# ADR: Puerto de motor nativo de la matriz de audio

- **Estado:** Aceptado
- **Fecha:** 2026-12-11

## Contexto
La matriz del núcleo importa el motor FFI y el adaptador de salida de una funcionalidad, comprometiendo aislamiento y compilación headless.

## Decisión
Definir contratos de motor y proveedor en dominio. El motor FFI implementa el primero y el adaptador de salida expone el motor mediante el segundo. La inyección explícita tiene prioridad.

## Consecuencias
La matriz conserva detección automática y controles nativos sin conocer clases de features. Los implementadores de adaptadores deben satisfacer los contratos del núcleo.

## Evidencia de implementación

`StudioAudioDeviceMatrixService` importa `INativeAudioEnginePort` y `INativeAudioEngineProvider` del dominio y no importa adaptadores bajo `features/audio_synthesizer`. Por ello se retiraron del allowlist ARCH-01 las aristas a `native_audio_engine_ffi.dart` y `native_studio_audio_engine.dart`. Pasaron la prueba del grafo de imports, la prueba de wiring nativo y `flutter analyze` en los archivos relevantes.
