# Especificación Técnica: Shared Kernel `core/music_domain` y Cero Ciclos Tarjan en Dominio (`ARCH-02`)

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-2026-257`
- **Título Oficial:** `Shared Kernel core/music_domain y Eliminación de Ciclos de Dependencias (ARCH-02)`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `Fase 8 (Arquitectura y Deuda Técnica - A2-US-8.1)`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Este documento especifica la creación del *Shared Kernel* puro de dominio musical en `lib/core/music_domain/` y la refactorización de dependencias necesaria para erradicar los ciclos fuertemente conexos (Tarjan SCC) a nivel de archivo y de capa de dominio (`ARCH-02`). Al centralizar las entidades musicales transversales (`NoteEntity`, `HierarchicalScore`/`ScoreTree`, `AudioTrack`, `SongPackage`, `TemperamentEngine` y `McleodPitchMethod`) bajo `core/music_domain/`, se desacoplan los módulos de dominio entre features (`tuner`, `sheet_music`, `song_library`, `mixer`, `project_format`, `acoustic_lab`, `transcription`, `instrument`, `guided_lessons`) manteniendo compatibilidad binaria y sintáctica con la base de código existente.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
El análisis estático mediante `ImportGraphAnalyzer` (algoritmo de Tarjan) evidenció dos clases de deuda estructural (`ARCH-02`):
1. **Ciclos de archivo (`fileSccs`):** Tres pares de interfaz-implementación en `ear_training/domain/`, `exercise_generator/domain/` y `pedagogy_profiles/domain/` se importaban mutuamente por alojar enums o DTOs de respuesta en la clase concreta.
2. **Ciclos inter-feature en `domain/`:** Entidades nucleares de dominio musical estaban ubicadas dentro de features específicos (`note_entity.dart` en `tuner`, `score_tree.dart` en `sheet_music`, `mixer_track_entity.dart` en `mixer`, `song_package_entity.dart` en `song_library`), provocando dependencias circulares cuando `tuner` importaba `song_library` o `sheet_music` y viceversa. Asimismo, `tunner_project_package_transfer.dart` residía en `features/tuner/domain/` pese a ser un caso de uso de transferencia de formato `.tunner` perteneciente a `features/project_format/`.

### 2.2 Fundamento Teórico / Físico / Musical
El *Shared Kernel* preserva intactos los invariantes matemáticos y musicales de la plataforma:
- **Relación frecuencia-MIDI-cents ($A_4 = 440\text{ Hz}$):**
  $$\text{cents} = 1200 \cdot \log_2\left(\frac{f}{f_{\text{ref}}}\right)$$
- **Resolución temporal canónica:** `ppq = 960` ticks por negra en `ScoreTree` (`TimeSignature` y `HierarchicalNote`).
- **Teoría de grafos:** Un grafo dirigido $G = (V, E)$ es un DAG (Grafo Acíclico Dirigido) si y solo si toda Componente Fuertemente Conexas (SCC) calculada mediante el algoritmo de Tarjan tiene cardinalidad $|C| = 1$ sin auto-bucles no triviales (`report.fileSccs.isEmpty` y `domainFeatureSccs.isEmpty`).

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** `lib/core/music_domain/` debe existir y exportar mediante `music_domain.dart` las entidades canónicas puras: `NoteEntity`, `ScoreTree` (`HierarchicalScore`, `HierarchicalNote`, `Measure`, `TimeSignature`), `AudioTrack`, `SongPackage`, `TemperamentEngine` y `McleodPitchMethod`.
- **REQ-02:** Ningún archivo bajo `lib/core/music_domain/` puede importar `package:flutter/*`, `dart:io`, `dart:isolate`, ni rutas bajo `lib/features/`, `lib/app/` o `lib/mcp/`.
- **REQ-03:** `tunner_project_package_transfer.dart` debe residir en `lib/features/project_format/domain/tunner_project_package_transfer.dart`, eliminando el archivo antiguo de `lib/features/tuner/domain/`.
- **REQ-04:** El grafo de archivos (`report.fileSccs`) debe tener **0 SCCs** en todo `lib/`.
- **REQ-05:** El subgrafo de dominio (`lib/**/domain/`) debe tener **0 SCCs** entre features.

### 3.2 Casos de Borde y Condiciones de Error
- **Compatibilidad de imports intra-feature y tests:** Los archivos originales en `features/tuner/domain/note_entity.dart`, `features/sheet_music/domain/score_tree.dart`, `features/mixer/domain/mixer_track_entity.dart` y `features/song_library/domain/song_package_entity.dart` pueden mantenerse como `export` hacia `core/music_domain/` únicamente para consumidores intra-feature o tests, mientras que todo consumidor inter-feature en `lib/` debe importar directamente desde `core/music_domain/` para no introducir aristas artificiales entre features en el grafo estático.
- **Prohibición de `part` / `part of`:** Toda modularización usa `import`/`export` explícitos.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- `lib/core/music_domain/`: Pure Dart. Depende exclusivamente de `dart:*` y `lib/core/domain/` / `lib/core/audio/domain/`.
- `lib/features/*/domain/`: Contratos (`IEarTrainerEngine`, `IExerciseGenerator`, `IAdaptiveScaffoldingEngine`) autocontenidos con sus propios enums/DTOs para evitar ciclos con sus implementaciones concretas.
- `lib/features/project_format/domain/tunner_project_package_transfer.dart`: Reubicado en su bounded context natural.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- Sin cambios en drivers de audio, codecs binarios ni I/O; únicamente actualización de rutas de import hacia `core/music_domain/` donde corresponda.

### 4.3 Capa de Presentación (Presentation Layer)
- `tuner_session_ports.dart` se ubica en `features/tuner/presentation/` al ser un puerto de sesión de presentación de `TunerViewModel`, evitando acoplar `tuner/domain/` con `guided_lessons/domain/` e `instrument/domain/`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** Cero impacto en tiempo de ejecución; refactorización puramente estática en tiempo de compilación.
- **Consumo de CPU / Memoria:** Idéntico al estado base (0 objetos adicionales, 0 indirecciones en bucles de audio).

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Prueba arquitectónica TDD `test/core/architecture/a2_us_8_1_shared_kernel_and_zero_scc_test.dart`.
- [x] Gate `test/core/architecture/import_graph/import_graph_architecture_test.dart` en verde con `kAllowlistedFileSccs` vacío.
- [x] Verificación `test/features/tuner/arch_2_viewmodel_decomposition_test.dart` (cero `part`/`part of`).
- [x] `flutter analyze --no-pub` con `No issues found!`.

---

## 7. Referencias Técnicas y Bibliografía

1. *Clean Architecture & Shared Kernel Pattern (Domain-Driven Design).*
2. *Tarjan's Strongly Connected Components Algorithm — Graph Theory.*
3. *Documento de Constitución del Proyecto: [AGENTS.md](../../AGENTS.md).*
