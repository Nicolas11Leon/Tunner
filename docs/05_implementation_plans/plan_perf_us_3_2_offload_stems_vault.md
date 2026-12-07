# Plan de Implementación: PERF-US-3.2 Offload Stems Export, Media Import, and Vault Persistence to Isolate

- **ID del Plan:** `PLAN-PERF-US-3.2-2026-01`
- **Título de la Implementación:** `Offload Heavy Synchronous Operations to Isolate`
- **Fase del Proyecto:** `Fase de Rendimiento y Optimización (Phase 3)`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `docs/04_adrs/0001_in_process_isolate_clock_and_dsp_pipeline.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_PERF_US_3_2_offload_stems_vault.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Eliminar bloqueos del hilo principal (UI Isolate) en operaciones de E/S pesadas y procesamiento síncrono de audio/archivos (exportación de stems, importación de bytes multimedia, y persistencia/restauración del catálogo del Media Vault) delegándolas a `Isolate.run` con un indicador inyectable `runInIsolate` (por defecto `true`, desactivado en tests con `FakeAsync` para evitar conflictos con timers/zones de tests).

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `ScoreEditorController.exportStemsAndMidi()` (`lib/features/score_editor/presentation/score_editor_controller.dart`).
  - `UniversalMediaIoService.importBytes()` (`lib/features/media_vault/data/universal_media_io_service.dart`).
  - `MediaVaultViewModel._restoreCatalogFromDisk()` y `persistCatalogToDisk()` (`lib/features/media_vault/presentation/media_vault_viewmodel.dart`).
- **Excluido (Out-of-Scope):**
  - Otras pantallas o viewmodels fuera del alcance explícito de PERF-US-3.2.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Versión estable.
- **Riesgo Tecnológico:**
  - Uso de `Isolate.run` requiere que los argumentos y tipos de retorno sean transferibles entre isolates (sendable types / primitives / serializable objects).

---

## 3. Plan Paso a Paso de Ejecución

### Paso 1: ScoreEditorController.exportStemsAndMidi()
- Agregar parámetro `bool runInIsolate = true`.
- Envolver la lógica pesada de exportación de stems y MIDI en `Isolate.run` si `runInIsolate` es verdadero (cuidando de no usar `FLUTTER_TEST` en `lib/`).

### Paso 2: UniversalMediaIoService.importBytes()
- Agregar parámetro `bool runInIsolate = true`.
- Desplazar la decodificación/escritura de bytes pesados a `Isolate.run`.

### Paso 3: MediaVaultViewModel persistencia y restauración
- Actualizar `_restoreCatalogFromDisk()` y `persistCatalogToDisk()` para delegar la serialización/deserialización de JSON y E/S de disco a `Isolate.run` con `runInIsolate` inyectable.

### Paso 4: Pruebas y Verificación
- Ejecutar análisis estático (`flutter analyze --no-pub`), `dart format`, y pruebas unitarias/de widgets para `score_editor` y `media_vault`.

---

## 4. Criterios de Aceptación (Definition of Done)
- [x] Código adaptado a `Isolate.run` sin usar `FLUTTER_TEST` en `lib/`.
- [x] `flutter analyze --no-pub` pasa sin errores.
- [x] Pruebas de `score_editor` y `media_vault` pasando correctamente.
- [x] Documentación técnica y plan redactados.
