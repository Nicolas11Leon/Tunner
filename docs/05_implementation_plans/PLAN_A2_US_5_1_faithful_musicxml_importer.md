# Plan de Implementación: Importador MusicXML Fiel (Ortografía, Transposición, Tuplas y Tempo)

- **ID del Plan:** `PLAN-A2-US-5-1-FAITHFUL-MUSICXML-IMPORTER`
- **Título de la Implementación:** Importador MusicXML Fiel (Ortografía, Transposición, Tuplas y Tempo)
- **Fase del Proyecto:** Fase 2 / Auditoría 2 (A2-US-5.1)
- **Estado:** En Progreso
- **ADR Relacionado:** `docs/04_adrs/0252_faithful_musicxml_importer_spelling_transpose_tuplets.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_5_1_faithful_musicxml_importer.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Elevar el importador MusicXML de Tunner (`MusicXmlScoreParser` y `CompressedMusicXmlParser`) para lograr fidelidad total en cuatro dimensiones críticas:
1. **Ortografía estricta de alturas (`SpelledPitch`):** Derivación directa desde `<step>`, `<alter>` y `<octave>` preservando la distinción enarmónica (ej. `Bb4` vs `A#4`, `Cb4` vs `B3`) sin colapsar a enteros MIDI genéricos durante el parseo inicial.
2. **Transposición concertada (`<transpose>`):** Interpretación exacta de elementos `<diatonic>`, `<chromatic>` y `<octave-change>` para convertir notas transportadas a altura de concierto real.
3. **Tuplas precisas y compases complejos (`<time-modification>`, `<attributes>/<time>`):** Resolución matemática robusta sobre la rejilla canónica de alta precisión `PPQ = 960` sin deriva acumulativa, y soporte para compases complejos como `3/32` sin colapsar a cero o `3/4`.
4. **Mapa de tiempos completo y archivos comprimidos (`TempoMap`, `<sound tempo="...">`, `<mode>` en `<key>`, `.mxl`):** Construcción de un `TempoMap` con soporte para el primer `<sound tempo="...">` y metadatos modales completos, incluyendo descompresión ZIP segura en memoria para archivos `.mxl`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Modificación y robustecimiento de `MusicXmlScoreParser`, `CompressedMusicXmlParser` y sus llamadas asociadas.
  - Creación de pruebas unitarias exhaustivas en `test/features/universal_importer/a2_us_5_1_faithful_musicxml_importer_test.dart`.
  - Documentación técnica, ADR, caso de uso y plan de implementación.
- **Excluido (Out-of-Scope):**
  - Modificación de `canonical_musicxml_exporter.dart` (reservado estrictamente para la historia #351 para evitar conflictos de concurrencia).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable oficial.
  - Paquete `xml` (v6.x) y `archive` (v3.x para `.mxl`).
- **Riesgo Tecnológico:**
  - Cero dependencias nativas o FFI adicionales; procesamiento totalmente asíncrono y síncrono en Dart puro.
  - Cero bucles de espera activa (busy-waiting) en el importador.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Redacción de Documentación Canónica y ADR
- [x] Crear `docs/05_implementation_plans/PLAN_A2_US_5_1_faithful_musicxml_importer.md`
- [x] Crear `docs/03_technical_specifications/DOC_A2_US_5_1_faithful_musicxml_importer.md`
- [x] Crear `docs/04_adrs/0252_faithful_musicxml_importer_spelling_transpose_tuplets.md`
- [x] Crear `docs/02_use_cases/237_uc_faithful_musicxml_importer.md`

### Paso 2: Escritura del Test Unitario Canónico
- [x] Crear `test/features/universal_importer/a2_us_5_1_faithful_musicxml_importer_test.dart` validando:
  - Alturas deletreadas (`SpelledPitch`) sin pérdida enarmónica.
  - Transposición de instrumentos transpositores (`<transpose>`).
  - Tuplas con `PPQ = 960` y compases como `3/32`.
  - `TempoMap`, `<mode>` en `<key>` y archivos comprimidos `.mxl`.

### Paso 3: Refactorización e Implementación en el Importador MusicXML
- [x] Actualizar `MusicXmlScoreParser` para usar `SpelledPitch.fromParts` o equivalentes de teoría musical con alteración exacta.
- [x] Integrar la lógica de transposición por `<transpose>` (`diatonic`, `chromatic`, `octave-change`).
- [x] Resolver tuplas mediante `<time-modification>` (`actual-notes`, `normal-notes`) ajustando duraciones de manera exacta sobre `PPQ = 960`.
- [x] Asegurar soporte para compases con denominador de alta división (`3/32`) y metadatos de tempo y modo.

### Paso 4: Verificación y Pruebas
- [x] Ejecutar pruebas unitarias y verificar el 100% de éxito.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Rama base `origin/qa`.
- **Mitigación Inmediata:** Reversión de los archivos modificados bajo `lib/features/universal_importer/data/` en caso de discrepancias en la importación de partituras heredadas.

---

## 5. Criterios de Aceptación (Definition of Done)
- [x] Código estrictamente conforme a `AGENTS.md` (cero emojis).
- [x] Pruebas unitarias pasando exitosamente.
- [x] Documentación técnica y ADR redactados y completos.
