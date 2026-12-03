# Caso de Uso 257: Shared Kernel `core/music_domain` y Ruptura de Ciclos de Dependencias (`ARCH-02`)

- **ID:** `UC-257`
- **Historia Asociada:** `A2-US-8.1` (`#374`)
- **Fase:** Fase 8 — Arquitectura y Deuda Técnica (`ARCH-02`)
- **Actores:** Arquitecto / Desarrollador, Analizador de Grafo de Imports (`ImportGraphAnalyzer`), Suite de Pruebas de Arquitectura (`import_graph_architecture_test.dart`).

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart LR
  Dev["Arquitecto / Desarrollador"]
  CI["CI / Gate de Arquitectura"]

  subgraph TunnerArch["Sistema de Arquitectura Modular Tunner"]
    UC1(["UC-257.1: Extraer entidades compartidas a core/music_domain"])
    UC2(["UC-257.2: Reubicar TunnerProjectPackageTransfer a project_format"])
    UC3(["UC-257.3: Romper SCCs de archivos y de capa domain/"])
    UC4(["UC-257.4: Validar Tarjan SCC = 0 en domain/ y fileSccs"])
  end

  Dev --> UC1
  Dev --> UC2
  Dev --> UC3
  CI --> UC4
  UC1 --> UC4
  UC2 --> UC4
  UC3 --> UC4
```

---

## 2. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
  autonumber
  participant Caller as "Feature Consumer (e.g. score_editor, transcription, practice_evaluator)"
  participant Kernel as "lib/core/music_domain/"
  participant Theory as "lib/core/domain/theory/"
  participant PF as "lib/features/project_format/domain/"
  participant Gate as "ImportGraphAnalyzer (Tarjan SCC)"

  Caller->>Kernel: Importa NoteEntity, ScoreTree, AudioTrack, SongPackage
  Kernel->>Theory: Depende únicamente de teoría musical pura (sin features/)
  PF->>Kernel: TunnerProjectPackageTransfer importa SongPackage desde core/music_domain
  Gate->>Kernel: Verifica coreIsolation = 0 y domainPurity = 0
  Gate->>PF: Verifica ausencia de ciclos file-level y domain-level (SCC = 0)
  Gate-->>Caller: Grafo acíclico validado (0 regresiones)
```

---

## 3. Especificación del Caso de Uso

### 3.1 Precondiciones
1. El grafo de imports de `lib/` presenta ciclos fuertemente conexos (SCCs) a nivel de archivo en `features/ear_training/domain/`, `features/exercise_generator/domain/` y `features/pedagogy_profiles/domain/`.
2. Las entidades transversales `NoteEntity`, `ScoreTree` (`HierarchicalScore`, `TimeSignature`, `HierarchicalNote`, `Measure`), `AudioTrack` y `SongPackage` residen dentro de features concretos (`tuner`, `sheet_music`, `mixer`, `song_library`), generando ciclos cruzados.
3. `tunner_project_package_transfer.dart` reside en `lib/features/tuner/domain/`, acoplando `tuner` con `song_library` y `audio_synthesizer`.

### 3.2 Flujo Principal
1. Se crea el shared kernel puro `lib/core/music_domain/` con las definiciones canónicas de:
   - `note_entity.dart` (`NoteEntity`)
   - `score_tree.dart` (`TimeSignature`, `HierarchicalNote`, `Measure`, `HierarchicalScore`, etc.)
   - `mixer_track_entity.dart` (`AudioTrack`, etc.)
   - `song_package_entity.dart` (`SongPackage`, `MusicGenre`, `SongDifficulty`)
   - `temperament_engine.dart` y `mcleod_pitch_method.dart` (primitivos matemáticos/DSP puros compartidos)
   - `music_domain.dart` (archivo barrel unificado)
2. Se mantienen re-exports de compatibilidad en los archivos originales de `features/*/domain/` cuando no introducen ciclos, y se actualizan los imports inter-feature en `lib/` hacia `core/music_domain/`.
3. Se mueve `tunner_project_package_transfer.dart` a `lib/features/project_format/domain/tunner_project_package_transfer.dart` y se actualiza su caller en `tuner_viewmodel.dart`.
4. Se rompen los 3 ciclos de archivo (`i_ear_trainer_engine.dart`, `i_exercise_generator.dart`, `i_adaptive_scaffolding_engine.dart`) moviendo los tipos compartidos al contrato o entidad dedicada.
5. Se eliminan las dependencias inversas en `domain/` (`tuner_session_ports.dart` hacia `presentation/`, y desacople de `harmonic_series_analyzer.dart` respecto a `tuner/domain/`).
6. Se limpia `kAllowlistedFileSccs` en `test/core/architecture/import_graph/architecture_debt_allowlist.dart` y se valida `SCC = 0` en `domain/` y en `fileSccs`.

### 3.3 Postcondiciones
- `lib/core/music_domain/` es 100% puro en Dart (sin dependencias de Flutter ni de `features/`).
- `report.fileSccs` es vacío (`0` ciclos de archivo en todo `lib/`).
- El subgrafo de `lib/**/domain/` tiene **Tarjan SCC = 0**.
- `flutter analyze --no-pub` y la suite de arquitectura pasan sin errores.

### 3.4 Flujos Alternativos y de Error
- **Violación de `coreIsolation`:** Si un archivo en `lib/core/music_domain/` importa cualquier ruta bajo `features/`, `mcp/` o `app/`, `ImportGraphAnalyzer` falla inmediatamente el gate de arquitectura.
- **Uso de `part` / `part of`:** Prohibido por `arch_2_viewmodel_decomposition_test.dart`; toda exposición se realiza mediante `import` / `export` estándar.
