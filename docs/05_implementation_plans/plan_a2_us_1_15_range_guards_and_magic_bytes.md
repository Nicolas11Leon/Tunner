# Implementation Plan: Range Guards and .tunner Magic Bytes Dispatcher

- **ID del Plan:** PLAN-A2-US-1-15-2026-0324
- **Título de la Implementación:** Guardas de fallos alcanzables y apertura de .tunner por magic bytes
- **Fase del Proyecto:** Fase 2 (Auditoría y Hardening)
- **Estado:** En Progreso
- **ADR Relacionado:** `docs/04_adrs/0223_ui_range_guards_and_tunner_magic_bytes.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/doc_a2_us_1_15_range_guards_and_magic_bytes.md`

## 1. Alcance y Objetivos
Implementar guardas de rango, correcciones de ciclo de vida de UI, validación de magic bytes para archivos `.tunner`, acotación de benchmarks DSP y pruebas unitarias/de widget asociadas.

## 2. Plan Paso a Paso
- [x] Redacción de documentación técnica y ADR.
- [ ] Aplicación de guardas en `tuner_viewmodel.dart`, `score_editor_modal.dart`, `harmonic_beat_gauge.dart`, `practice_recorder_dock.dart`, `pitch_contour_blob_strip_widget.dart`, `main_app_shell.dart`, `studio_command_catalog_builder.dart`, y `studio_desktop_app_shell.dart`.
- [ ] Implementación del dispatcher de magic bytes (`PK\x03\x04` vs `TUNP`) para `.tunner`.
- [ ] Acotación y aislamiento en Isolate de `dsp bench` (`audio_dsp_command_handler.dart` / `tunner_os_kernel.dart`).
- [ ] Creación de tests unitarios y de widgets para reproducir y verificar cada defecto.
- [ ] Ejecución de `dart format`, `flutter analyze` y `flutter test`.

## 3. Criterios de Aceptación
- Cobertura de tests en verde.
- Análisis estático sin advertencias.
- Cero emojis en archivos modificados o creados.
