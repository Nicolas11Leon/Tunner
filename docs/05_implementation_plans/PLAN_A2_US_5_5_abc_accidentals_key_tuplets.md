# Plan de Implementacion: ABC con Alteraciones por Compas, Armadura y Grupos Irregulares (A2-US-5.5)

- **ID del Plan:** `PLAN-P5-ABC-2026-A2US55`
- **Titulo de la Implementacion:** Maquina de Estados de Alteraciones por Compas, Armadura Modal y Tuplas PPQ 960 en ABC
- **Fase del Proyecto:** `Fase 5 (Epica P5 - A2-US-5.5 / Issue #354)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR 0247](../04_adrs/0247_abc_parser_exporter_accidentals_and_tuplets.md)
- **Documento Funcional Base:** [DOC_A2_US_5_5_abc_accidentals_key_tuplets.md](../03_technical_specifications/DOC_A2_US_5_5_abc_accidentals_key_tuplets.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Garantizar la fidelidad semantica bidireccional (importacion y exportacion) de partituras ABC respecto a alteraciones por compas con persistencia por `(step, octave)` y becuadros `=`, armaduras y modos en `K:` / `[K:...]`, y grupos irregulares `(3`, `(3:2:3`, `(5` sobre `PPQ = 960`.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/universal_importer/data/abc_score_parser.dart`
  - `lib/features/universal_importer/domain/canonical_abc_exporter.dart`
  - `test/features/universal_importer/a2_us_5_5_abc_accidentals_key_tuplets_test.dart`
  - `test/golden_notation/notation_roundtrip_corpus_test.dart` (habilitacion de pruebas ABC de `P01..P08`, `P10`, `P18..P20` y comparacion de ticks parametrizada por `ticksPerQuarter` del compas).
- **Excluido (Out-of-Scope):**
  - Ligaduras ABC `-` (`P11..P13`), multiples voces `[V:...]` (`P21`, `P23`), `transpose=` (`P24..P26`), cambios de tempo `[Q:...]` (`P27`), dinamicas `!pp!` (`P28`) y percusion (`P29`), que pertenecen a historias posteriores.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x` (Pure Dart en dominio y parser).
  - Reutilizacion de `lib/core/domain/theory/theory.dart` (`ppq`, `KeyMode`, `KeyChange`, `KeyMap`, `PitchStep`) y `CanonicalPitchNotationCodec`.
- **Riesgo Tecnologico:**
  - No introduce dependencias nativas ni paquetes externos.
  - Riesgo de regresion en tests legacy que esperan `ticksPerQuarter = 4`: mitigado manteniendo `ticksPerQuarter = 4` cuando la partitura ABC no requiere subdivisiones finas de `PPQ = 960`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Canonica Previa
- [x] Lectura de `AGENTS.md` y plantillas de documentacion e implementacion.
- [x] Redaccion de `PLAN_A2_US_5_5`, `DOC_A2_US_5_5`, `ADR 0247` y `UC-232`.

### Paso 2: Pruebas Unitarias y de Corpus (Test-First)
- [x] Crear `test/features/universal_importer/a2_us_5_5_abc_accidentals_key_tuplets_test.dart` cubriendo becuadros `=`, persistencia `(step, octave)`, modos (`K:Am`, `K:Ddor`, `K:F`, `K:Bb`, etc.) y tuplas `(3`, `(3:2:3`, `(5`.
- [x] Habilitar en `test/golden_notation/notation_roundtrip_corpus_test.dart` los casos ABC `P01..P08`, `P10`, `P18..P20`.

### Paso 3: Implementacion en Parser y Exportador ABC
- [x] Actualizar `AbcScoreParser` con resolucion de `fifths`/`KeyMode`, persistencia de alteraciones por `(step, octave)` en compas, y escaner racional de tuplas sobre `PPQ = 960`.
- [x] Actualizar `CanonicalAbcExporter` con estado de alteraciones por compas (emision de `=` y omision de redundantes), preservacion de modos desde `keyMap`, y serializacion de tuplas y duraciones desde `ticksPerQuarter` 4 o 960.

### Paso 4: Verificacion y Limpieza
- [x] Ejecutar `dart format --output=none --set-exit-if-changed` sobre archivos modificados.
- [x] Ejecutar `flutter analyze --no-fatal-infos`.
- [x] Ejecutar `flutter test test/features/universal_importer/ test/golden_notation/`.
- [x] Realizar commit limpio sin emojis en `audit2/p5/us-5-5-abc-con-alteraciones-por-compas-armadura`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de `origin/qa` (`08d3832`).
- **Mitigacion Inmediata:** Reversion atomica de los archivos de `lib/features/universal_importer/` en la rama de la historia sin afectar otras ramas ni `origin/qa`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido estrictamente a `AGENTS.md` (Pure Dart, cero emojis, sin numeros magicos sin documentar).
- [x] `a2_us_5_5_abc_accidentals_key_tuplets_test.dart` y todas las pruebas de `universal_importer` y `golden_notation` (excepto los skips explicitos ajenos a US-5.5) pasando al 100%.
- [x] `dart format` y `flutter analyze --no-fatal-infos` sin errores ni advertencias nuevas.
- [x] Documentacion tecnica, plan, caso de uso y ADR 0247 completos.
