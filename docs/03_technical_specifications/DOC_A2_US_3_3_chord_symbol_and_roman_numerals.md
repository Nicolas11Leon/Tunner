# Especificación Técnica: ChordSymbol y Números Romanos

- **ID del Documento:** `DOC-DOMINIO-2026-333`
- **Título Oficial:** Parser de Cifrado de Acordes (`ChordSymbol`) y Analizador de Números Romanos (`RomanNumeral`)
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Fase Asociada:** Fase 3

---

## 1. Resumen Ejecutivo
Este documento especifica el diseño de las entidades `ChordSymbol` y `RomanNumeral` para la representación y análisis armónico en el núcleo de teoría musical de Tunner.

## 2. Requerimientos Funcionales
- **REQ-01:** Parseo estricto de cifrados complejos (`Cmaj7/E`, `F#m7b5`, `Bb13#11`, `CmMaj7`, `7sus4`, `dim7`, `add9`, `5`).
- **REQ-02:** Análisis de números romanos diatónicos, secundarios (`V7/ii`), disminuidos (`ii°`, `vii°7`) e intercambio modal (`bVII`, `bVI`, `iv`) sobre `Key`.
- **REQ-03:** Cero dependencias de Flutter o UI (Pure Dart).

## 3. Arquitectura
- Ubicación: `lib/core/domain/theory/`
- Exportación: `lib/core/domain/theory/theory.dart`
