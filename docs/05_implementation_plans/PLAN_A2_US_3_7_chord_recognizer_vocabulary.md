# Plan de Implementación: A2-US-3.7 - Reconocedor de Acordes con Vocabulario Ampliado, Bajo e Inversiones

- **ID del Plan:** `PLAN-FASE3-CHORD-2026-A2-US-3-7`
- **Título de la Implementación:** Ampliación del Vocabulario del Reconocedor de Acordes, Detección de Bajo e Inversiones
- **Fase del Proyecto:** Fase 3 (Análisis Armónico Avanzado y Teoría Musical)
- **Estado:** En Progreso
- **ADR Relacionado:** `docs/04_adrs/0232_chord_recognizer_expanded_vocabulary_and_inversions.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_3_7_chord_recognizer_vocabulary.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Extender el motor polifónico de reconocimiento de acordes para soportar el vocabulario completo de acordes (`m7b5`, `dim7`, `mMaj7`, `6`, `9`, `11`, `13`, `add9`, `7sus4`, `5`), detección de inversiones (`/bajo`), y enarmonía estricta sin `D#` cuando corresponde `Eb`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Modificación de `ChordQuality`, `ChordEntity` y `PolyphonicChordRecognizer`.
  - Creación del archivo de test unitario de regresión y cobertura `test/features/chord_analyzer/a2_us_3_7_chord_recognizer_vocabulary_test.dart`.
  - Redacción de documentación técnica, plan y ADR.
- **Excluido (Out-of-Scope):**
  - Modificaciones en la interfaz gráfica principal más allá de los bindings ya existentes en el ViewModel.

---

## 2. Análisis de Dependencias y Tecnologías
- **Versiones de Librerías / SDKs:** Dart 3.11+, Flutter stable.
- **Riesgo Tecnológico:** Cero dependencias nativas nuevas; uso de matemáticas puras en Dart.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Test Unitario de Reproducción de Defectos
- [x] Crear `test/features/chord_analyzer/a2_us_3_7_chord_recognizer_vocabulary_test.dart` cubriendo los casos de fallo reportados (`Eb` en vez de `D#`, inversiones con `/bajo`, extensiones `m7b5`, `dim7`, `9`, `13`, `add9`, `7sus4`, `5`).

### Paso 2: Dominio y Reconocedor
- [x] Extender `ChordQuality` con nuevos tipos y sufijos.
- [x] Actualizar `ChordEntity` para soportar `bassNoteIndex` y formato de inversiones en `symbol`.
- [x] Actualizar plantillas en `PolyphonicChordRecognizer`.

### Paso 3: Verificación
- [x] Ejecutar pruebas unitarias y verificar tasa de acierto >= 95%.
