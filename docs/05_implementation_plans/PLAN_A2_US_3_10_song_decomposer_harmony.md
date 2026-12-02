# Plan de Implementación: Descomposición de Canciones con Ajuste de Octava por Frase y Armonía Diatónica (US 3.10)

- **ID del Plan:** `PLAN-FASE3-SONG-DECOMPOSER-2026-310`
- **Título de la Implementación:** `Implementación de octava por frase, armonización diatónica y ratios de séptima ajustados`
- **Fase del Proyecto:** `Fase 3`
- **Estado:** `En Progreso`
- **ADR Relacionado:** `docs/04_adrs/0233_song_decomposer_phrase_octave_and_diatonic_harmony.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_3_10_song_decomposer_harmony.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Corregir los defectos reportados en el Issue #340: desplazamiento nota a nota erróneo, armonización ingenua, ratio de séptima fija de 7/4, `baseBpm` inconsistente y `hashCode` sin `Object.hash`.

### 1.2 Límites del Alcance
- **Incluido:** `SongDecomposerService`, tests asociados, documentación técnica, plan y ADR.
- **Excluido:** Módulos de síntesis de audio avanzados fuera del decomposer.

---

## 3. Plan Paso a Paso de Ejecución

- [x] Paso 1: Redacción de documentación técnica, plan y ADR.
- [ ] Paso 2: Escritura del test de reproducción de defectos en `test/features/song_library/a2_us_3_10_song_decomposer_harmony_test.dart`.
- [ ] Paso 3: Actualización y refactorización de `SongDecomposerService` y entidades relacionadas (`HierarchicalScore`, etc.) para cumplir con `Object.hash`, `baseBpm` y armonización diatónica por frase.
- [ ] Paso 4: Ejecución de pruebas y validación.
