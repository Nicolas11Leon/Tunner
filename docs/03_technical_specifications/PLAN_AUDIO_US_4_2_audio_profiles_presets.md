# Plan de Implementación: AUDIO-US-4.2 Perfiles de Audio y Presets Profesionales

- **ID del Plan:** `PLAN-AUDIO-2026-4.2`
- **Título de la Implementación:** `Implementación de AudioProfilePresetEntity, 5 Presets Pro, Calibración por Canal y Aplicación Atómica con Rollback`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `0090_core_audio_full_duplex_io_and_device_matrix.md`
- **Documento Técnico Base:** `DOC-AUDIO-2026-4.2`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Implementar la entidad inmutable `AudioProfilePresetEntity` (`lib/core/audio/domain/audio_profile_preset_entity.dart`) con 5 presets Pro integrados (*Low-Latency Live*, *Studio Mastering 48kHz*, *Club DJ Dual-Output*, *Headphone Binaural Practice*, *Power Saver*), calibración detallada por canal (trim, pan, stereoWidth, latencyOffsetMs), serialización JSON bidireccional, y el mecanismo de aplicación atómica con rollback en `StudioAudioDeviceMatrixService`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Creación de `AudioProfilePresetEntity` y `ChannelCalibrationEntity`.
  - Definición formal de los 5 presets incorporados.
  - Métodos `toJson()` y `fromJson()`.
  - Métodos `applyAudioProfilePreset()` y `rollbackAudioProfilePreset()` con atomicidad en `StudioAudioDeviceMatrixService`.
  - Pruebas unitarias completas en `test/core/audio/`.
- **Excluido (Out-of-Scope):**
  - Modificación de la UI de ajustes de presets (se deja la base de dominio y servicio lista para la UI).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable
- **Riesgo Tecnológico:**
  - Sin dependencias externas nuevas; uso estricto de Dart puro y estructuras inmutables.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Documentación Técnica y Plan de Implementación
- [x] Redacción de `PLAN_AUDIO_US_4_2_audio_profiles_presets.md` y `DOC_AUDIO_US_4_2_audio_profiles_presets.md`.

### Paso 2: Creación de `AudioProfilePresetEntity`
- [x] Implementación de `ChannelCalibrationEntity` y `AudioProfilePresetEntity` en `lib/core/audio/domain/audio_profile_preset_entity.dart`.
- [x] Definición de los 5 presets Pro y serialización JSON.

### Paso 3: Ampliación de `StudioAudioDeviceMatrixService`
- [x] Actualización de la interfaz `IStudioAudioDeviceMatrixService`.
- [x] Implementación de `applyAudioProfilePreset()` y `rollbackAudioProfilePreset()` con manejo de errores y restauración de estado previo.

### Paso 4: Pruebas y Verificación
- [x] Creación de pruebas unitarias cubriendo los 5 presets, roundtrip JSON y rollback atómico.
- [x] Ejecución de `dart format`, `flutter analyze --no-pub`, y `test/core/audio/`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)
En caso de fallo en la aplicación de un preset, `StudioAudioDeviceMatrixService` captura la excepción, restaura el estado previo (`_previousMatrixState`), reinicializa el DSP y emite eventos mediante `notifyListeners()`.
