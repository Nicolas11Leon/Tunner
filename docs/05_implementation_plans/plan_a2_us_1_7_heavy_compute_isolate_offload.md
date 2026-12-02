# Plan de Implementacion - A2-US-1.7: Computo Pesado a Isolate (PDF, Unzip, SF2, Comparador Espectral y Timeline)

## Metadatos del Plan

- **ID del Plan:** `PLAN-P1-PERF-2026-107`
- **Titulo de la Implementacion:** `Descarga de Computo Pesado a Isolates (PDF, Unzip/SHA-256, SoundFont SF2, Comparador Espectral y Timeline WAV)`
- **Fase del Proyecto:** `Fase P1 (Estabilidad y Rendimiento - Auditoria v2 / Issue #316)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR-0215](../04_adrs/0215_heavy_compute_isolate_offload_and_render_caching.md)
- **Documento Funcional Base:** [Especificacion de Offload a Isolates y Cache de Renderizado](../03_technical_specifications/heavy_compute_isolate_offload_specification.md) y [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Eliminar bloqueos del hilo de UI (jank/ANR) y recalculaciones redundantes causados por operaciones CPU-intensivas sincronas en exportacion PDF, descompresion y validacion SHA-256 de paquetes `.tunner`, parseo de bancos SoundFont SF2, comparacion espectral de tomas y renderizado WAV del timeline multimedia, respetando estrictamente Clean Architecture (`ARCH-1` / `ARCH-09`).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `UI-11`: Exportacion asincrona de PDF pedagogico y de partitura via `Isolate.run` (`PedagogicalReportPdfIsolateHelper`, `ScoreEditorController`, `TunerViewModel`) y migracion de `context.watch<TunerViewModel>()` a `context.select(...)` en `PedagogicalReportModal`.
  - `SEC-06`: Metodo `decodePackageAsync` en `TunnerPackageCodecService` y `importProjectFromTunnerBytesAsync` en `TunerViewModel` usando `Isolate.run` para contenedores `.tunner` de hasta 250 MB sin bloquear el bucle de eventos principal.
  - `SYN-36`: Lectura vectorizada rapida en `Sf2Parser._parseSdtaList` mediante `Int16List.view` en offset alineado a 2 bytes con fallback seguro por copia alineada en offsets impares (100% Pure Dart, sin `dart:isolate`), y carga asincrona `loadSoundFontFromBytesAsync` en `SoundFontSynthesizerService` via `Isolate.run`.
  - `UI-07`: Igualdad estructural (`==` / `hashCode`) en `SpectralComparisonPoint` y `SpectralComparisonResult`, memoizacion por par de IDs `(takeA.id, takeB.id)` y firma de pistas con computo en `Isolate.run` fuera de `build()` en `SpectralComparatorModal`, y `shouldRepaint` efectivo en `SpectralComparatorPainter`.
  - `SYN-27`: Helper de mixdown/slicing WAV en `lib/features/media_vault/data/` con `Isolate.run` y cache en `MediaVaultViewModel` invalidada unicamente al mutar pistas, estados mute/solo o clips (nunca en `play` o `seekPlayheadMs`).
  - Pruebas Test-First en `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart`.
- **Excluido (Out-of-Scope):**
  - Modificaciones a `main_app_shell.dart`, `score_editor_modal.dart`, `tuner_screen.dart`, `pitch_detector_service.dart`, `studio_audio_input_engine.dart` y `dj_console_view_model.dart`.
  - Cambios en `lib/**/domain/` que introduzcan `dart:isolate`, `dart:io` o `package:flutter/`.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x` (`dart:isolate` con `Isolate.run`, `dart:typed_data` con `Int16List.view`).
  - Flutter SDK: Canal estable oficial (`provider` con `context.select`).
  - `archive` y `crypto`: existentes en `pubspec.yaml`, sin nuevas dependencias.
- **Riesgo Tecnologico:**
  - **Introduce dependencias nativas o FFI?** No.
  - **Afecta el rendimiento del bucle principal de Flutter?** Reduce drásticamente la latencia del hilo UI al delegar operaciones pesadas a Isolates secundarios y evitar trabajo repetido por frame/tick.
  - **Restriccion de envio entre Isolates:** Los argumentos y valores de retorno hacia `Isolate.run` deben ser entidades inmutables o estructuras primitivas/listas tipadas sin closures ni handles nativos no enviables.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Pureza Estricta y Optimizacion Determinista)
- [x] Optimizar `Sf2Parser._parseSdtaList` en `lib/features/audio_synthesizer/domain/sf2/sf2_parser.dart` usando `Int16List.view` en offset par y copia alineada segura en offset impar, manteniendo paridad bit-exacta y cero imports de `dart:isolate`.
- [x] Implementar `operator ==` y `hashCode` estructurales en `SpectralComparisonPoint` y `SpectralComparisonResult` dentro de `lib/features/practice_recorder/domain/spectral_comparator_service.dart`.

### Paso 2: Capa de Infraestructura / Datos (Offload a Isolate)
- [x] Agregar `decodePackageAsync` con `Isolate.run` en `lib/core/packaging/infrastructure/tunner_package_codec_service.dart`.
- [x] Agregar `loadSoundFontFromBytesAsync` con `Isolate.run` en `lib/features/audio_synthesizer/data/soundfont_synthesizer_service.dart`.
- [x] Crear helper de renderizado WAV de timeline en `lib/features/media_vault/data/timeline_mixdown_isolate_helper.dart` y conectarlo con `Isolate.run`.

### Paso 3: Capa de Presentacion (Selectores, Cache y Despacho Asincrono)
- [x] Crear `lib/features/pedagogy_report/presentation/pedagogical_report_pdf_isolate_helper.dart` y migrar `PedagogicalReportModal` a `context.select` + `exportPedagogicalReportPdfAsync`.
- [x] Agregar `exportActiveScoreToPdfAsync` y `exportPedagogicalReportPdfAsync` en `ScoreEditorController`.
- [x] Agregar `importProjectFromTunnerBytesAsync` y `exportPedagogicalReportPdfAsync` en `TunerViewModel`.
- [x] Actualizar `SpectralComparatorModal` con cache memoizada por `(takeA.id, takeB.id)` y calculo en `Isolate.run` fuera de `build()`, verificando `SpectralComparatorPainter.shouldRepaint`.
- [x] Implementar cache de mixdown WAV y slicing asincrono en `MediaVaultViewModel` invalidado solo por cambios de pistas/clips.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Redactar pruebas Test-First en `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart`.
- [x] Ejecutar `dart format`, `flutter analyze --no-pub` y suites de prueba objetivo.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de `origin/qa` (`1c450f8`).
- **Mitigacion Inmediata:** Los metodos sincronos preexistentes (`loadSoundFontFromBytes`, `decodePackage`, `importProjectFromTunnerBytes`, `exportPedagogicalReportPdf`, `exportActiveScoreToPdf`) permanecen intactos para compatibilidad regresiva; en caso de incidencia, la rama puede revertirse atomicamente sin afectar otras historias P1.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] `Sf2Parser` con lectura rapida `Int16List.view` en alineacion par y fallback seguro en offset impar (paridad bit-exacta y < 16 ms en banco mediano) + `loadSoundFontFromBytesAsync`.
- [ ] `decodePackageAsync` e `importProjectFromTunnerBytesAsync` ejecutados en `Isolate.run` sin bloquear el event loop principal (< 16 ms de latencia de ticker).
- [ ] PDF pedagogico generado en `Isolate.run` y `PedagogicalReportModal` suscrito con `context.select`.
- [ ] `SpectralComparatorModal` memoiza `compareTakes` por `(takeA.id, takeB.id)` (0 recalculaciones al avanzar playhead) y `SpectralComparatorPainter.shouldRepaint` retorna `false` cuando no hay cambios.
- [ ] `MediaVaultViewModel` cachea el mixdown WAV en `Isolate.run` y no resintetiza en `play`/`seek` cuando los clips/pistas no cambiaron.
- [ ] Cero imports prohibidos en `/domain/` (`arch_1_clean_architecture_boundaries_test.dart` en verde), `flutter analyze --no-pub` limpio y `dart format --output=none --set-exit-if-changed` limpio.
