# ADR 0228: Parser de Cifrado de Acordes (ChordSymbol) y Números Romanos

- **Estado:** `Approved`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** Fase 3 (Teoría Musical y Armonía Avanzada)
- **Documento Técnico de Referencia:** `docs/03_technical_specifications/DOC_A2_US_3_3_chord_symbol_and_roman_numerals.md`

---

## 1. Contexto y Problema
La plataforma Tunner requiere la capacidad robusta de parsear, representar y analizar cifrados de acordes modernos (ej. `Cmaj7/E`, `F#m7b5`, `Bb13#11`, `CmMaj7`, `7sus4`) y análisis harmónico basado en números romanos con soporte para acordes diatónicos, dominantes secundarios (`V7/ii`), disminuidos (`ii°`, `vii°7`) e intercambio modal (`bVII`, `bVI`, `iv`).

## 2. Decisión Arquitectónica
Se implementan las entidades puras en Dart `ChordSymbol` y `RomanNumeral` dentro de `lib/core/domain/theory/`, manteniendo estricto aislamiento de cualquier framework de UI o plugins de infraestructura. 
- `ChordSymbol` descompone la raíz (`SpelledPitch`), calidad, extensiones, alteraciones y bajo opcional, calculando con precisión las notas deletreadas mediante intervalos diatonicos.
- `RomanNumeral` resuelve grados tonales y alteraciones sobre la tonalidad de referencia (`Key`), manejando acordes secundarios y préstamos modales con ortografía tonal exacta.

## 3. Consecuencias
- **Positivas:** Capacidad completa de análisis armónico y cifrado sin dependencias externas, asegurando subtipo estricto y pruebas deterministas.
- **Negativas:** Ninguna.
