# Documentacion Tecnica: A2-US-2.4 Etiquetar u Ocultar Funciones sin Motor Real

- **ID del Documento:** `DOC-AUDIO-2026-328`
- **Título Oficial:** Etiquetado veraz y ocultamiento de controles sin motor real en Tunner
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-02
- **Última Modificación:** 2026-12-02
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Equipo de Arquitectura Tunner

---

## 1. Resumen Ejecutivo (Executive Summary)
Esta especificación detalla las modificaciones introducidas para garantizar la veracidad absoluta en la interfaz de usuario y los motores de Tunner. Se eliminan simulaciones engañosas de vúmetros (placebos), se etiquetan claramente las funciones reservadas para la Fase 4 (P4), se renombran los bancos acústicos procedimentales y se ajustan nomenclaturas técnicas como `"HRTF"` a `"Panorama binaural simple"` y `"4-stems"` a `"EQ de bandas"`.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Diversos paneles de la consola de estudio y del reproductor DJ mostraban etiquetas comerciales o simulación artificial de vúmetros (`_vuMeterSimulationTimer`) que inducían a creer en la existencia de motores DSP avanzados de masterización o separación de pistas que aún no están activos hasta la Fase 4.

### 2.2 Principio de Veracidad
Cualquier control en la interfaz que no posea un motor de procesamiento subyacente activo debe estar explícitamente etiquetado como diferido a Fase 4 ("Fase 4" / "Solo grabacion") o deshabilitado, evitando expectativas falsas sobre capacidades de hardware o IA en tiempo real.

---

## 3. Especificación Funcional Detallada

- **REQ-01 (`SYN-17`):** Los controles `REC master`, `EQ master` y `compresor master` en la consola de estudio y mixer se presentan con etiquetas explícitas indicando su disponibilidad en Fase 4 o se desactivan preventivamente.
- **REQ-02 (`SYN-20`):** Los controles de EQ, kill, filtro, delay y stems en la consola DJ se etiquetan como `"Solo grabacion"`.
- **REQ-03 (`SYN-02`):** Los presets del banco acústico integrado llevan el prefijo `"Procedural ..."`.
- **REQ-04 (`SYN-32` & `SYN-44`):** Renombramiento estricto de `"separación de 4 stems"` a `"EQ de bandas"` y `"HRTF"` a `"Panorama binaural simple"`.
- **REQ-05 (`SYN-46`):** Eliminación del timer de simulación de VU en `StudioAudioDeviceMatrixService`.

---

## 4. Diseño Técnico y Arquitectura de la Solución
Modificaciones puras en servicios de infraestructura (`studio_audio_device_matrix_service.dart`), banco de soundfonts (`tunner_acoustic_soundfont_bank.dart`), procesadores DSP (`dj_audio_processor.dart`, `binaural_panner_engine.dart`) y paneles de presentación.

---

## 5. Criterios de Rendimiento y Benchmarking
- Cero uso de temporizadores artificiales de simulación de VU en reposo.
- Cobertura de pruebas de regresión en `test/features/mixer/a2_us_2_4_truthful_labels_and_hidden_controls_test.dart`.

---

## 6. Plan de Pruebas y Validación (QA)
- [x] Ejecución exitosa de pruebas unitarias y de integración.
- [x] Análisis estático limpio con `flutter analyze --no-pub`.
- [x] Verificación de formato con `dart format`.
