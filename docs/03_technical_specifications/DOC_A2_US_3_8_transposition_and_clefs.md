# Documentación Técnica: Transposición por Intervalo, Armaduras Transpuestas y Claves Completas (A2-US-3.8)

- **ID del Documento:** `DOC-INSTRUMENT-2026-38`
- **Título Oficial:** `Transposición por Intervalo, Armaduras Transpuestas y Claves Completas`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Fase Asociada:** `Fase 3`
- **Autor / Revisor Principal:** `Equipo de Ingeniería Tunner`

---

## 1. Resumen Ejecutivo

Esta especificación detalla la solución arquitectónica e implementación para la historia **A2-US-3.8** (Issue #338). Se corrigen deficiencias críticas en la transposición instrumental (como el clarinete en Si bemol devolviendo `Bb4` en lugar de `La#4`), la sincronización de armaduras transpuestas utilizando objetos `Interval` y `Key.transpose` de `package:tunner/core/domain/theory/theory.dart`, el soporte completo de claves avanzadas (Do en 3a/alto, Do en 4a/tenor y Sol-8/treble 8va alta/baja), la transposición robusta basada en intervalos en el editor de partituras (evitando aritmética de punto flotante inexacta), y la división automática de notas que cruzan barras de compás utilizando ligaduras (`tie`).

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
1. **Defecto en Notación y Deletreo Diatónico:** El cálculo previo de transposición utilizaba offsets numéricos planos (`semitones`) sin respetar la dirección diatónica ni las alteraciones reales de las armaduras transpuestas, convirtiendo notas como `Bb4` en `La#4` enarmónicamente incorrectas para instrumentos como el clarinete en Si bemol.
2. **Armaduras Estáticas:** Al cambiar la transposición del instrumento o visualizar la partitura transpuesta, la armadura de clave no se recalculaba usando `Key.transpose`.
3. **Claves Incompletas:** Las claves de Do en 3a (alto), Do en 4a (tenor) y Sol-8 carecían de correspondencia exacta en el pintor de partituras (`RealSheetMusicPainter`) y el árbol de partituras (`ScoreTree`).
4. **Editor de Partituras Inexacto:** La transposición en `ScoreEditorController` empleaba divisiones de punto flotante propensas a errores de redondeo de centésimas. Asimismo, las notas largas divididas por barras de compás no insertaban ligaduras automáticas (`tie`).

### 2.2 Fundamento Teórico y Musical
La transposición instrumental correcta se define en el dominio puro mediante la aplicación de un intervalo diatónico y cromático (`Interval`) sobre la nota escrita (`SpelledPitch`), recalculando la armadura de clave mediante `Key.transpose`.
$$\text{SoundingPitch} = \text{WrittenPitch} \oplus \text{Interval}_{\text{transposition}}$$

---

## 3. Especificación Funcional Detallada

- **REQ-01:** `InstrumentTranspositionService` utiliza exclusivamente `Interval`, `SpelledPitch` y `Key.transpose` para resolver transposiciones exactas en 8 familias de instrumentos transpositores (Clarinete Sib, Saxofón Alto Mib, Saxofón Tenor Sib, Trompeta Sib, Corno Francés Fa, Corno Inglés Fa, Piccolo, Guitarra/Contrabajo).
- **REQ-02:** Soporte completo de claves musicales: Clave de Sol (treble), Clave de Fa (bass), Clave de Do en 3a (alto), Clave de Do en 4a (tenor) y Clave de Sol octavada (Sol-8 / treble 8va alta/baja).
- **REQ-03:** El editor de partituras realiza transposición exacta por intervalos y gestiona correctamente la ligadura de notas divididas entre compases.

---

## 4. Diseño Técnico y Arquitectura de la Solución

- **Capa de Dominio (`lib/features/instrument/domain/`, `lib/features/sheet_music/`, `lib/features/score_editor/`):** Modelos puros que integran `theory.dart`.
- **Capa de Presentación (`RealSheetMusicPainter`, `ScoreEditorController`):** Renderizado vectorial SMuFL y control reactivo sin dependencias de red ni bloqueos de hilo principal.

---

## 5. Plan de Pruebas y Validación

- Cobertura de pruebas unitarias y de integración en `test/features/instrument/a2_us_3_8_transposition_and_clefs_test.dart` abarcando los 8 instrumentos transpositores y los casos de borde de claves y ligaduras.
