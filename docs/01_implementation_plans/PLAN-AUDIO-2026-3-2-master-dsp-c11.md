# Implementation Plan: AUDIO-US-3.2 Master EQ, Compressor, and Mono Collapse in C11 FFI

- **ID del Plan:** `PLAN-AUDIO-2026-3-2-master-dsp-c11`
- **Título de la Implementación:** Cableado de EQ de Master de 3 bandas, Compresor Dinámico y Colapso Mono en C11 (`tunner_audio_engine.c`) y FFI (`NativeAudioEngineFfi`)
- **Fase del Proyecto:** Fase 3 (Audio Engine & Native DSP Acceleration)
- **Estado:** En Progreso
- **ADR Relacionado:** `docs/04_adrs/0103_native_dsp_ffi_bridge_and_bare_metal_acceleration.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_AUDIO_US_3_2_master_dsp_c11.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Conectar los parámetros de la cadena de masterización de `StudioAudioDeviceMatrixService` (EQ de 3 bandas `eqLowDb`, `eqMidDb`, `eqHighDb`, `isEqBypassed`, compresor de dinámica `compThresholdDb`, `compRatio`, `isCompBypassed`, y colapso monoaural `isMono`) hacia `NativeAudioEngineFfi` y el motor nativo en C11 (`native/engine/tunner_audio_engine.c`), asegurando procesamiento determinista en tiempo real sin asignaciones de memoria (`malloc`) en el bucle de audio.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Nuevos comandos SPSC en C11 y `NativeAudioEngineFfi` para EQ master, compresor master y mono.
  - Implementación de procesamiento de EQ de 3 bandas (Low Shelf, Peaking, High Shelf) y compresor dinámico de picos en `tunner_audio_engine.c`.
  - Integración en `StudioAudioDeviceMatrixService` para propagar cambios de master DSP a C11.
  - Pruebas unitarias de integración FFI y DSP.
- **Excluido (Out-of-Scope):**
  - Modificación de efectos por pista (ya existentes en decks).
  - Cambios en vúmetros no relacionados con el bus maestro.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable
  - FFI / C11: miniaudio y Toolchain GCC/Clang vía `./scripts/build_native_dsp.sh`.
- **Riesgo Tecnológico:**
  - Cero loops de espera activa (`busy-waiting`). Operación en tiempo real determinista.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Definición de Comandos y Estructuras C11
- [x] Añadir constantes de comandos SPSC en `tunner_audio_engine.h` y `native_audio_engine_ffi.dart`.
- [x] Extender `TunnerAudioEngine` con estructuras de EQ y Compresor master.

### Paso 2: Procesamiento DSP en `tunner_audio_engine.c`
- [x] Implementar colapso monoaural, ecualización maestra de 3 bandas y compresor dinámico en el bloque master de C11.

### Paso 3: Métodos FFI y Enlace en Dart
- [x] Añadir métodos en `NativeAudioEngineFfi` para encolar comandos de EQ, Compresor y Mono.
- [x] Conectar `StudioAudioDeviceMatrixService` para invocar métodos FFI correspondientes en cambios de UI/estado.

### Paso 4: Pruebas y Validación
- [x] Ejecutar `dart format`, `flutter analyze --no-pub`, `./scripts/build_native_dsp.sh`, y `test/core/audio/`.
- [x] Abrir PR hacia `qa`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)
- **Punto de Restauración Git:** Rama `qa` previa al commit de esta tarea.
- **Mitigación Inmediata:** Reversión de commit en caso de fallo en compilación nativa CI.

---

## 5. Criterios de Aceptación (Definition of Done)
- [x] Cero busy-waiting loops.
- [x] Pruebas unitarias pasando al 100%.
- [x] Documentación técnica y ADR respetados.
