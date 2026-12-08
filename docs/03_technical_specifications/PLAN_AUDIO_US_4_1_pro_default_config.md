# Plan de Implementación: AUDIO-US-4.1 Unificación de Configuración Pro de Audio por Defecto

- **ID del Plan:** `PLAN-FASE4-AUDIO-2026-4.1`
- **Título de la Implementación:** `Unificación de Configuración Pro de Audio por Defecto (48 kHz / 256 frames / Limitador Maestro)`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `N/A`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_AUDIO_US_4_1_pro_default_config.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Unificar los valores predeterminados de audio a los estándares Pro (`48000 Hz`, `256 frames`, `masterLimiterEnabled: true`, `masterLimiterThresholdDb: -0.3`, `masterLimiterReleaseMs: 50.0`) en `AudioDeviceMatrixEntity` y `NativeAudioEngineFfi`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/core/audio/domain/audio_device_matrix_entity.dart`
  - `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`
  - Pruebas unitarias de audio asociadas.
- **Excluido (Out-of-Scope):**
  - Cambios en algoritmos DSP internos no relacionados con los valores por defecto.

---

## 2. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Actualización de `AudioDeviceMatrixEntity`
- Agregar propiedades de limitador maestro (`masterLimiterEnabled`, `masterLimiterThresholdDb`, `masterLimiterReleaseMs`).
- Actualizar constructor predeterminado, `defaultConfiguration()`, `copyWith()`, `toJson()`, y `fromJson()` con los valores Pro (`48000 Hz`, `256 frames`, `true`, `-0.3`, `50.0`).

### Paso 2: Actualización de `NativeAudioEngineFfi`
- Actualizar `blockSize` por defecto de `128` a `256`.
- Agregar parámetros de limitador maestro por defecto y llamar a `setMasterLimiter` durante la inicialización del motor nativo.

### Paso 3: Verificación y Calidad
- Ejecutar `dart format .`.
- Ejecutar `flutter analyze --no-pub`.
- Ejecutar `flutter test test/core/audio/`.

---

## 3. Criterios de Aceptación (Definition of Done)
- [x] Configuración por defecto unificada a Pro en ambas clases.
- [x] Análisis estático limpio (`flutter analyze --no-pub` sin errores).
- [x] Pruebas de audio pasando exitosamente.
