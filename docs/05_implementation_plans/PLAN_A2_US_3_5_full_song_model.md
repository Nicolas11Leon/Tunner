# Plan de Implementacion: PLAN-FASE3-2026-35 - Modelo de Cancion Completa

- **ID del Plan:** `PLAN-FASE3-2026-35`
- **Titulo de la Implementacion:** `Implementacion del Modelo de Cancion Completa (A2-US-3.5)`
- **Fase del Proyecto:** `Fase 3`
- **Estado:** `Completado`
- **ADR Relacionado:** `docs/04_adrs/0231_full_song_model_parts_expressive_notes_and_gm_percussion.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_3_5_full_song_model.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Implementar en Dart puro el modelo de canciones completas, partes, notas expresivas, validacion de compases por voz, estructura formal, pista de acordes y percusion GM.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):** Clases de dominio, validaciones, serializacion JSON y pruebas unitarias.
- **Excluido (Out-of-Scope):** Interfaz grafica de usuario o reproductor de audio en esta historia.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Dart SDK `^3.11.x`, `flutter_test`.
- **Riesgo Tecnológico:** Ninguno (cero dependencias externas de UI).

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

- [x] Paso 1: Redaccion de documentacion, ADR y plan de implementacion.
- [x] Paso 2: Creacion de la prueba unitaria que reproduce los requerimientos.
- [x] Paso 3: Implementacion de las entidades de dominio (`Part`, `ExpressiveNote`, `TheoryMeasure`, `SongForm`, `ChordTrack`, `SongMetadata`, `GmPercussionMap`, `FullSongScore`).
- [x] Paso 4: Exportacion en `lib/core/domain/theory/theory.dart` y verificacion de pruebas.

---

## 4. Estrategia de Rollback (Plan de Contingencia)
Reversion de commit en git en caso de fallo critico.

---

## 5. Criterios de Aceptación (Definition of Done)
- [x] Codigo puro en Dart sin imports de Flutter/UI.
- [x] Pruebas unitarias pasando al 100%.
- [x] Documentacion y ADR redactados sin emojis.
