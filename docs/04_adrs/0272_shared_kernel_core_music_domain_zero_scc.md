# ADR 0272: Extracción del Shared Kernel `core/music_domain` y Eliminación de SCCs de Dominio (`ARCH-02`)

- **Estado:** Accepted
- **Fecha:** 2026-12-03
- **Fase:** Fase 8 (`A2-US-8.1`, `#374`)

---

## Contexto

El analizador de grafo de imports (`ImportGraphAnalyzer`) reportaba:
1. Tres ciclos fuertemente conexos (SCC) a nivel de archivo en `ear_training/domain/`, `exercise_generator/domain/` y `pedagogy_profiles/domain/`.
2. Un clúster cíclico entre features causado en la capa de dominio por entidades compartidas (`NoteEntity`, `ScoreTree`, `AudioTrack`, `SongPackage`, `TemperamentEngine`, `McleodPitchMethod`) alojadas dentro de features individuales, y por `tunner_project_package_transfer.dart` ubicado en `features/tuner/domain/` en lugar de `features/project_format/domain/`.

## Decisión

1. Crear el *Shared Kernel* puro de dominio `lib/core/music_domain/` conteniendo las definiciones canónicas de:
   - `note_entity.dart`
   - `score_tree.dart`
   - `mixer_track_entity.dart`
   - `song_package_entity.dart`
   - `temperament_engine.dart`
   - `mcleod_pitch_method.dart`
   - `music_domain.dart` (barrel export)
2. Mantener re-exports de compatibilidad en las rutas legacy de `features/*/domain/` para consumidores intra-feature y tests existentes, actualizando todas las importaciones inter-feature en `lib/` hacia `core/music_domain/`.
3. Mover `tunner_project_package_transfer.dart` a `lib/features/project_format/domain/tunner_project_package_transfer.dart`.
4. Romper los 3 ciclos de archivo moviendo los tipos/enums de contrato (`EarTrainingConfig`, `EarTrainingQuestion`, `EarTrainingAnswerResult`, `ExerciseType`, `ExerciseRhythm`, `PedagogicalDiagnosticResult`) fuera de las implementaciones concretas hacia sus interfaces o entidades dedicadas.
5. Reubicar `tuner_session_ports.dart` en `features/tuner/presentation/` y desacoplar `harmonic_series_analyzer.dart` de `offline_pitch_contour_analyzer.dart` (usando `McleodPitchMethod` del shared kernel), logrando **Tarjan SCC = 0** en toda la capa `domain/` y **0 `fileSccs`** en todo `lib/`.

## Consecuencias

- **Positivas:**
  - `kAllowlistedFileSccs` queda completamente vacío (`[]`).
  - La capa `lib/**/domain/` forma un DAG estricto (`SCC = 0`).
  - `core/music_domain` permanece 100% puro en Dart sin violar `coreIsolation` ni `domainPurity`.
- **Deuda remanente explícita:**
  - Los ciclos puramente de capa `presentation/` (centrados en `TunerViewModel` y los workspaces/modales) permanecen acotados para su atomización en `A2-US-8.4`.
