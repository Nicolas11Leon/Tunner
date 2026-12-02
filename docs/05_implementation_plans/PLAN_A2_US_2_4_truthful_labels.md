# Plan de Implementacion: A2-US-2.4 Etiquetar u Ocultar Funciones sin Motor Real

- **ID del Plan:** `PLAN-FASE2-US24-2026-328`
- **Título de la Implementación:** Etiquetado veraz y ocultamiento de controles sin motor real en Tunner
- **Fase del Proyecto:** Fase 2
- **Estado:** Aprobado
- **ADR Relacionado:** N/A
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_2_4_truthful_labels.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Eliminar placebos y etiquetar de forma veraz todas las funciones de audio, sintetizadores y consola que no posean un motor de procesamiento real ejecutándose, o bien ocultarlas/deshabilitarlas explícitamente hasta la Fase 4 (P4).

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Ocultar o deshabilitar con etiqueta explícita (Fase 4 / no disponible) los controles `REC master`, `EQ master` y `compresor master` en la consola maestra y mixer (`audio_device_matrix_panel` / `master_strip_panel` / `mastering_chain_panel`).
  - Etiquetar claramente EQ, kill, filtro, delay y stems en la consola de DJ como `"Solo grabacion"` o etiquetas veraces.
  - Renombrar los presets del banco acústico integrado en `tunner_acoustic_soundfont_bank.dart` con el prefijo `"Procedural ..."`.
  - Renombrar `"separación de 4 stems"` -> `"EQ de bandas"` y `"HRTF"` -> `"Panorama binaural simple"` en `dj_audio_processor.dart`, `binaural_panner_engine.dart` y vistas asociadas.
  - Eliminar el timer de simulación de VU que inventaba niveles falsos en `studio_audio_device_matrix_service.dart`.
  - Crear el test de regresión `test/features/mixer/a2_us_2_4_truthful_labels_and_hidden_controls_test.dart`.
- **Excluido (Out-of-Scope):**
  - Implementación de motores DSP reales de P4 para master compressor o stem separation avanzada.

---

## 2. Análisis de Dependencias y Tecnologías
- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable
- **Riesgo Tecnológico:** Ninguno. Sin dependencias externas ni cambios FFI.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)
- [x] Paso 1: Actualizar `tunner_acoustic_soundfont_bank.dart` con prefijo `"Procedural ..."`.
- [x] Paso 2: Eliminar el timer de simulación de VU en `studio_audio_device_matrix_service.dart`.
- [x] Paso 3: Actualizar etiquetas en `dj_audio_processor.dart`, `binaural_panner_engine.dart` y consola DJ (`"EQ de bandas"`, `"Panorama binaural simple"`, etiquetas de grabacion).
- [x] Paso 4: Marcar controles master (`REC master`, `EQ master`, `compresor master`) como Fase 4 o deshabilitados.
- [x] Paso 5: Escribir pruebas de regresión en `test/features/mixer/a2_us_2_4_truthful_labels_and_hidden_controls_test.dart`.
- [x] Paso 6: Validar con `flutter analyze`, `flutter test` y `dart format`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)
- **Punto de Restauración Git:** Commit base previo en rama `origin/qa`.
- **Mitigación Inmediata:** Reversión de los cambios en archivos afectados.

---

## 5. Criterios de Aceptación (Definition of Done)
- [x] Cero emojis en código, tests y documentación.
- [x] Pruebas unitarias y de regresión pasando al 100%.
- [x] Análisis estático limpio (`flutter analyze --no-pub`).
