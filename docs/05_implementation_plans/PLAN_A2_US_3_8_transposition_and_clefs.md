# Plan de Implementación: Transposición por Intervalo, Armaduras Transpuestas y Claves Completas (A2-US-3.8)

- **ID del Plan:** `PLAN-INSTRUMENT-2026-38`
- **Título de la Implementación:** `Transposición por Intervalo, Armaduras Transpuestas y Claves Completas`
- **Fase del Proyecto:** `Fase 3`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `docs/04_adrs/0230_interval_transposition_and_full_clefs.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_3_8_transposition_and_clefs.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Implementar la transposición musical basada en `Interval` y `Key.transpose`, corregir el deletreo enarmónico (ej. Clarinete Sib devolviendo `Bb4` en lugar de `La#4`), incorporar claves completas (Do en 3a, Do en 4a, Sol-8), transposición por intervalo en el editor de partituras y división automática de notas con ligadura (`tie`).

### 1.2 Límites del Alcance
- **Incluido:** `InstrumentTranspositionService`, `RealSheetMusicPainter`, `ScoreEditorController`, soporte para 8 instrumentos transpositores, pruebas en `test/features/instrument/a2_us_3_8_transposition_and_clefs_test.dart`.
- **Excluido:** Módulos de síntesis de audio avanzados externos a la especificación de partituras.

---

## 2. Plan Paso a Paso de Ejecución

1. Redactar especificación técnica, plan de implementación y ADR sin emojis.
2. Escribir pruebas unitarias e integración en `test/features/instrument/a2_us_3_8_transposition_and_clefs_test.dart` reproduciendo los defectos reportados.
3. Actualizar `InstrumentTranspositionService` y componentes de partitura/editor utilizando `Interval`, `SpelledPitch` y `Key.transpose`.
4. Verificar con pruebas unitarias y análisis estático.
