# Plan de Implementacion: A2-US-3.2 Interval, Key con Modos y Scale con Deletreo Diatonico

## Metadatos del Plan

- **ID del Plan:** `PLAN-P3-THEORY-2026-332`
- **Título de la Implementación:** Implementación de `Interval`, `Key` con modos y `Scale` con deletreo diatónico contextual en `lib/core/domain/theory/`
- **Fase del Proyecto:** `Fase 3 (P3)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR 0227](../04_adrs/0227_interval_key_modes_and_diatonic_scale_spelling.md)
- **Documento Funcional Base:** [DOC_A2_US_3_2_interval_key_scale.md](../03_technical_specifications/DOC_A2_US_3_2_interval_key_scale.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Implementar en Dart puro (`lib/core/domain/theory/`) las entidades `Interval`, `Key` y `Scale` sobre `SpelledPitch`, `PitchStep` y `KeyMode`, resolviendo el deletreo diatónico contextual en las 30 tonalidades estándar y los 9 modos (7 diatónicos + menor armónica + menor melódica) mediante aritmética modular documentada y sin tablas fijas de sostenidos.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):**
  - Documentación técnica (`DOC_A2_US_3_2_interval_key_scale.md`), plan de implementación (`PLAN_A2_US_3_2_interval_key_scale.md`) y ADR (`0227_interval_key_modes_and_diatonic_scale_spelling.md`).
  - Pruebas TDD en `test/core/domain/theory/a2_us_3_2_interval_key_scale_test.dart`, incluyendo reproducción de defectos y matriz completa de 30 tonalidades x 7 modos + menor armónica y menor melódica.
  - Implementación pura en `lib/core/domain/theory/` (`interval.dart`, `key.dart`, `scale.dart`), reutilización/extensión limpia de `key_map.dart` (`KeyMode`, `KeyChange.tonicName`) y exportación en `theory.dart`.
- **Excluido (Out-of-Scope):**
  - Construcción de símbolos de acordes (`ChordSymbol`) y progresiones funcionales (A2-US-3.3).
  - Refactorización de UI, parsers externos de MusicXML/ABC o motores DJ fuera de `lib/core/domain/theory/`.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x` (Pure Dart en `lib/core/domain/theory/`, cero imports de Flutter, `dart:io`, `dart:isolate` ni `features/`).
  - Flutter SDK: Canal estable del repositorio (`flutter analyze --no-pub`, `flutter test --no-pub`).
- **Riesgo Tecnológico:**
  - ¿Introduce dependencias nativas o FFI? No.
  - ¿Afecta el rendimiento del bucle principal de Flutter? No; todas las operaciones son puras y de complejidad $O(1)$ / $O(7)$.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Documentación, Planificación y Pruebas TDD
- [x] Lectura completa de `AGENTS.md`, `plantilla_documentacion.md`, `plantilla_plan_implementacion.md` y archivos existentes en `lib/core/domain/theory/`.
- [x] Redacción de `DOC_A2_US_3_2_interval_key_scale.md`, `PLAN_A2_US_3_2_interval_key_scale.md` y ADR `0227_interval_key_modes_and_diatonic_scale_spelling.md`.
- [x] Creación de `test/core/domain/theory/a2_us_3_2_interval_key_scale_test.dart` reproduciendo defectos de deletreo dependiente de tablas fijas y ausencia de `Interval`/`Key`/`Scale`, más matriz 30 x 9.

### Paso 2: Capa de Dominio Pura (`lib/core/domain/theory/`)
- [x] Implementar `Interval(diatonicSteps, semitones)` y `IntervalQuality` (`P`, `M`, `m`, `A`, `d`, `AA`, `dd`) con inversión, suma/resta y transposición de `SpelledPitch`.
- [x] Reutilizar `KeyMode` desde `key_mode.dart` / `key_map.dart` (agregando alias `ionian`/`aeolian` y delegando `KeyChange.tonicName` sin duplicar símbolos ni ciclos de importación).
- [x] Implementar `Key(tonic, mode)` con cálculo algebraico de `fifths`, `fromFifths`, `transpose(Interval)`, `spell(pitchClass)` y `spellMidi(midi)`.
- [x] Implementar `Scale` sobre `Key` / `SpelledPitch` con deletreo diatónico `letter = (tonicLetter + degree) mod 7` y `alter = semitones - naturalSemitones(letter)`.
- [x] Exportar `interval.dart`, `key.dart` y `scale.dart` en `lib/core/domain/theory/theory.dart` y desambiguar `hide Key` en vistas Flutter que importan `material.dart` y `theory.dart`.

### Paso 3: Pruebas, Verificación y Limpieza
- [x] Formatear exclusivamente archivos creados o modificados con `dart format`.
- [x] Ejecutar `flutter analyze --no-pub` verificando 0 issues.
- [x] Ejecutar `flutter test --no-pub test/core/domain/theory/ test/core/architecture/`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base de `origin/qa` (`c577c51`).
- **Mitigación Inmediata:** Reversión de la rama `audit2/p3/us-3-2-interval-key-con-modos-y-scale` o `git revert` del commit de merge sin impacto en persistencia ni dependencias externas.

---

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Código en `lib/core/domain/theory/` 100% Pure Dart adherido a [AGENTS.md](../../AGENTS.md).
- [ ] Fórmulas matemáticas documentadas conforme a AGENTS §5.3 sin números mágicos sin justificación.
- [ ] Matriz completa de 30 tonalidades x 7 modos + menor armónica + menor melódica validada en tests.
- [ ] `flutter analyze --no-pub` con 0 issues y suites `test/core/domain/theory/` y `test/core/architecture/` pasando al 100%.
- [ ] Documentación técnica, plan y ADR 0227 redactados sin emojis.
