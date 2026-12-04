# Tunner: Studio Pitch, Real-Time Acoustic Lab and Sheet Music Engine

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE)
[![CI Pipeline](https://github.com/Nicolas11Leon/Tunner/actions/workflows/ci.yml/badge.svg)](https://github.com/Nicolas11Leon/Tunner/actions/workflows/ci.yml)
[![Tests: 3650+ Automated Passing](https://img.shields.io/badge/Tests-3650%2B%20Automated-brightgreen.svg)]()
[![Code Quality: 0 Errors / 0 Warnings](https://img.shields.io/badge/Analyze-0%20Errors%20%2F%200%20Warnings-success.svg)]()
[![Architecture: Clean Architecture](https://img.shields.io/badge/Architecture-Clean%20Architecture-informational.svg)]()
[![Privacy: 100% Offline--First](https://img.shields.io/badge/Privacy-100%25%20Offline--First-blueviolet.svg)]()
[![Latency: Sub--10ms Target](https://img.shields.io/badge/Latency-Sub--10ms%20Target-orange.svg)]()
[![Native FFI: C SIMD DSP](https://img.shields.io/badge/Native_FFI-C_SIMD_DSP-critical.svg)](native/dsp/)
[![MCP Server: 23 Modules](https://img.shields.io/badge/MCP_Server-23_Modules-9cf.svg)](lib/mcp/)
[![Framework: Flutter](https://img.shields.io/badge/Framework-Flutter-02569B.svg)]()
[![Platform: Linux | Android | macOS | Windows](https://img.shields.io/badge/Platform-Linux%20%7C%20Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Windows-lightgrey.svg)]()
[![Contributing: Welcome](https://img.shields.io/badge/Contributions-Welcome-brightgreen.svg)](CONTRIBUTING.md)

> **Tunner** es una estación de trabajo acústica, DAW modular, motor de notación vectorial SMuFL, consola DJ y suite pedagógica de código abierto de grado conservatorio. Ejecutable **100% offline-first** en un único binario local con aceleración nativa C SIMD (`dart:ffi`) y servidor MCP nativo en Dart (`23` módulos, `78` recursos, `192` herramientas y `44` prompts), reúne: afinación estroboscópica virtual de ultra precisión ($\pm 0.1\text{ cents}$), algoritmo McLeod Pitch Method (MPM con NSDF), reconocimiento tímbrico multivariado de instrumentos, suite vocal con Auto-Tune TD-PSOLA en tiempo real y modo Melodyne, motor vectorial de partituras SMuFL Bravura a 60/120 FPS con **Gran Pentagrama** (`brace` `0xE000`), *Ghost Note*, bucle A-B de compases y **descompositor polifónico FFT Radix-2**, **10 Estudios Simulables clase GarageBand** con Hub unificado (`GarageBandMultiInstrumentHubWidget`), **Alexandria Sequence Library** (`TALX`/`TSEQ` lossless), sintetizador SoundFont SF2 en memoria, **Rack de Estudio Modular** con *Smart Controls* bidireccionales y enrutamiento matricial (`StudioPatchbayRoutingService` / `SignalBus`), **Bóveda Multimedia** con timeline multipista y scrubbing, **Consola DJ Dual-Deck** con separación de stems y exportación por instrumento, **Tutor de Entonación Justa** (12 fundamentales cromáticas y comparador `12-TET vs. JI`), **Entrenador Auditivo Ebbinghaus**, **Tunner DSL + Terminal REPL**, contenedores de proyecto `.tun` con explorador estilo IDE, importador/exportador universal (MusicXML 4.0, MIDI SMF, ABC, PDF/OMR, WAV/MP3) y sistema de diseño multi-tema 100% tokenizado (`Obsidian Pro`, `Conservatory Ivory`, `OLED Monochrome`).

---

## 1. Filosofía y Principios Arquitectónicos

Tunner se distribuye como un bien público abierto bajo licencia **GNU AGPLv3** con una visión inquebrantable: **democratizar la educación musical de alto rendimiento y el software de audio profesional, eliminando barreras económicas, suscripciones forzosas y dependencia de servidores remotos.**

* **100% Offline-First:** Todo el procesamiento digital de señales (DSP), estimación de tono, decodificación y serialización binaria, síntesis procedural y SoundFont SF2, grabación, almacenamiento atómico y renderizado vectorial se ejecuta localmente en el dispositivo. Cero telemetría invasiva, cero latencia de red y cero dependencia de la nube.
* **Clean Architecture y Monolito Modular:** Separación estricta entre Dominio (Dart puro sin dependencias de interfaces gráficas ni plugins), Datos/Infraestructura (códecs binarios, streams PCM, Isolates, persistencia local) y Presentación (Flutter reactivo con ViewModels e Inversión de Dependencias).
* **Disciplina de Audio y Hardware:** Ausencia absoluta de bucles de espera activa (*zero busy-waiting*). Los hilos secundarios e Isolates ceden tiempo de CPU al sistema operativo mediante temporizadores de alta resolución. Latencia objetivo sub-10ms entre captura acústica y actualización visual.
* **Extensibilidad In-Process de Bajo Nivel:** La arquitectura modular monolítica prevé el uso de **`dart:ffi` con C, C++ o Rust** para cómputo DSP en bloque de bare-metal dentro del mismo binario local, rechazando microservicios sobre la red para preservar la latencia cero.

---

## 2. Mapa de Capacidades del Sistema

```mermaid
graph TD
    classDef core fill:#0D0D14,stroke:#00E676,stroke-width:2px,color:#fff;
    classDef tuner fill:#161622,stroke:#38BDF8,stroke-width:2px,color:#fff;
    classDef audio fill:#1A1024,stroke:#A855F7,stroke-width:2px,color:#fff;
    classDef sheet fill:#181310,stroke:#F59E0B,stroke-width:2px,color:#fff;
    classDef storage fill:#0C1E18,stroke:#10B981,stroke-width:2px,color:#fff;

    A["Tunner Studio Core"]:::core --> B["Laboratorio de Afinacion & Pitch"]:::tuner
    A --> C["Motor de Notacion SMuFL & Pentagrama"]:::sheet
    A --> D["Rack de Estudio Modular & Multitarea"]:::core
    A --> E["Taxonomia de Instrumentos & Sintesis SF2"]:::audio
    A --> F["Estudio Vocal & Grabacion Multipista"]:::audio
    A --> G["Importador & Exportador Universal"]:::sheet
    A --> H["Evaluacion Pedagogica 4D & TTC"]:::tuner
    A --> I["Consola Mezcladora de Stems"]:::audio
    A --> J["Persistencia Local Atomica Offline"]:::storage
    A --> K["Consola DJ Virtual & Performance FX"]:::audio
    A --> L["Tutor de Entonacion Armonica (Just Intonation)"]:::tuner

    B --> B1["Afinador Estroboscopico Virtual (±0.1 Cents)"]:::tuner
    B --> B2["Afinador Inteligente & Reconocimiento Timbrico"]:::tuner
    B --> B3["Estimador McLeod Pitch Method (NSDF)"]:::tuner
    B --> B4["Calibracion A4 (415-466 Hz) & 8 Temperamentos"]:::tuner

    C --> C1["Renderizado Vectorial SMuFL 60/120 FPS"]:::sheet
    C --> C2["Playhead en Tiempo Real por Sub-Ticks"]:::sheet
    C --> C3["Transcripcion de Microfono a Partitura en Vivo"]:::sheet
    C --> C4["Editor de Partituras con Historial Memento"]:::sheet

    D --> D1["Lienzo Modular Reordenable Drag and Drop"]:::core
    D --> D2["Consola Multitarea de Transporte Sincronizado"]:::core
    D --> D3["Bus de Senales y Ruteo por IDs (Punto a Punto / Broadcast)"]:::core

    E --> E1["Clasificacion Hornbostel-Sachs & General MIDI"]:::audio
    E --> E2["Sintetizador SoundFont SF2 & Procedural ADSR"]:::audio
    E --> E3["Desafinacion Microtonal por Tecla o Cuerda"]:::audio
    E --> E4["Teclado Maestro Universal & Secuenciador"]:::audio

    F --> F1["Suite Vocal con Auto-Tune en Tiempo Real"]:::audio
    F --> F2["Grabacion Multipista con Metadata Dual de Tono"]:::audio
    F --> F3["Edicion Microtonal en Pentagrama (Modo Melodyne)"]:::audio

    G --> G1["Parser & Exportador MusicXML 3.1 (W3C)"]:::sheet
    G --> G2["Parser & Serializador Binario MIDI SMF 0"]:::sheet

    H --> H1["Deteccion de Rushing vs Dragging"]:::tuner
    H --> H2["Catalogo de Tareas de Practica (TTC) & Salto 'J'"]:::tuner
    H --> H3["Reporte de Desempeno y Grados S, A, B, C, D"]:::tuner

    K --> K1["Mapeo Ergonomico QWERTY / MIDI"]:::audio
    K --> K2["Crossfader Curvo & Jog Wheels Vectoriales"]:::audio
    K --> K3["Filtro Bipolar Sweep & Delay Sincronizado"]:::audio
    K --> K4["Beat Tracker Onset & Grabador Master WAV"]:::audio

    L --> L1["Deteccion Dinamica de Rol Armonico"]:::tuner
    L --> L2["Calculo de Diana Pura (5-Limit & 7-Limit)"]:::tuner
    L --> L3["Medidor Vectorial de Batimiento Acustico"]:::tuner
    L --> L4["Dron Armonico de Ensamble Puro"]:::tuner
```

---

## 3. Especificación Técnica de Funcionalidades

### 3.1 Afinador Estroboscópico Virtual de Ultra Alta Precisión
* **Espectro Completo de Cobertura:** Soporta desde el sub-bajo $27.50\text{ Hz}$ ($A_0$) hasta el soprano extremo $4186.01\text{ Hz}$ ($C_8$).
* **Física Estroboscópica Real:** Bandas cilíndricas vectoriales cuya velocidad angular y dirección de rotación son matemáticamente proporcionales al error microtonal ($\pm 50.0\text{ cents}$).
* **Bloqueo Óptico de Conservatorio:** Indicador lumínico de tolerancia cuando la desviación entra en el rango milimétrico de $\pm 3.0\text{ cents}$.
* **Filtrado RMS y Puerta de Ruido:** Supresión inteligente de ruido ambiental (*Noise Gate*) que aísla la fundamental pura en instrumentos acústicos y voces.

### 3.2 Estimador de Tono McLeod (McLeod Pitch Method - MPM)
* **Función de Diferencia Cuadrada Normalizada (NSDF):** Resuelve los problemas de duplicación de octava inherentes a la autocorrelación estándar:
  $$r_t(\tau) = \frac{2 \sum_{j=t}^{t+W-1} x_j x_{j+\tau}}{\sum_{j=t}^{t+W-1} (x_j^2 + x_{j+\tau}^2)}$$
* **Selección de Pico con Umbral Dinámico:** Detecta el primer máximo relevante que supera el factor de claridad $k = 0.85 \cdot \text{maxPeak}$, garantizando fidelidad ante ataques rápidos y timbres complejos.
* **Interpolación Parabólica Sub-Muestral:** Corrección fraccional del lag $\delta$:
  $$\delta = \frac{\alpha - \gamma}{2(\alpha - 2\beta + \gamma)}$$
  proporcionando resolución centesimal sin sobrecargar el hilo de renderizado.

### 3.3 Afinador Inteligente con Reconocimiento Tímbrico Multivariado
* **Clasificador Acústico Cuatridimensional:** Combina rango de frecuencias fundamentales ($35\%$), similitud coseno de armónicos $H_1\dots H_8$ ($35\%$), fracción de armónicos impares ($15\%$) y centroide espectral ($15\%$).
* **Adaptación Automática de Filtros:** Ajusta en tiempo real los filtros de paso de banda del micrófono y selecciona el timbre SoundFont SF2 idéntico al instrumento identificado (Flauta, Clarinete, Guitarra, Violín, Trompeta, etc.).

### 3.4 Suite Vocal, Auto-Tune en Tiempo Real y Modo Melodyne
* **Corrección Tonal Instantánea:** Cuantiza la fundamental detectada hacia la escala musical seleccionada (Mayor, Menor, Pentatónica, Dórica, Maqam, etc.) con tiempo de retuning y tracking de formantes configurable.
* **Grabación Multipista con Metadata Dual:** Registra de manera simultánea el tono natural emitido (`rawPitchHz`) y el tono procesado (`correctedPitchHz`).
* **Edición de Afinación en Pentagrama:** Convierte tomas vocales en notas cuantizadas sobre el pentagrama vectorial SMuFL, permitiendo ajustes microtonales nota por nota o cuantización a escala con 1 toque (*Snap to Scale*).

### 3.5 Calibración de Concierto A4 y 8 Temperamentos Históricos
* **Calibración Fina de Tono:** Selector continuo de 415 a 466 Hz (440 Hz ISO 16, 442 Hz orquestal, 432 Hz Verdi, 415 Hz Barroco).
* **Recálculo Exponencial Integral:**
  $$f(n) = f_{\text{ref}} \cdot 2^{\frac{n - 69}{12}}$$
* **8 Temperamentos de Conservatorio:** Temperamento Igual (12-EDO), Pitagórico, Entonación Justa (5-Limit), Mesotónico de 1/4 de Coma, Werckmeister III, Kirnberger III, Vallotti y Young.

### 3.6 Motor Vectorial de Partituras SMuFL y Transcripción en Vivo
* **Pintor Vectorial SMuFL 60/120 FPS:** Renderizado de pentagramas, claves (Sol, Fa, Do), armaduras, figuras rítmicas, ligaduras y alteraciones bajo el estándar abierto Bravura.
* **Transcripción en Vivo (Mic-to-Score):** Cuantización rítmica automática de audio captado a notas de partitura.
* **Editor con Patrón Memento:** Deshacer/Rehacer ilimitado y de alto rendimiento basado en instantáneas inmutables.

### 3.7 Síntesis SoundFont SF2, Procedural ADSR y Luthería Virtual
* **Sintetizador SoundFont 2.04:** Parser binario de chunks RIFF en memoria para reproducción de instrumentos de muestra PCM con loops y filtros de articulación.
* **Síntesis Procedural ADSR:** Oscilador armónico con generador de envolvente de 4 etapas (Attack, Decay, Sustain, Release).
* **Desafinación Microtonal Individual:** Ajuste micrométrico por tecla o cuerda con curvas de Railsback, guitarras de 12 cuerdas y cuartos de tono orientales.

---

## 4. Estado Actual y Hoja de Ruta (Roadmap 2026-2027)

El desarrollo de Tunner se estructura en fases secuenciales e iteraciones de calidad (*Waves 1–7*) regidas por la constitución [AGENTS.md](AGENTS.md):

```mermaid
flowchart LR
    Fase1["Fase 1: Motor & Acustica\n(Completada)"] --> Fase2["Fase 2: Suites Sinergeticas & UX\n(Completada - Olas 1 a 7)"]
    Fase2 --> Fase3["Fase 3: FFI Nativo, Studios & Audio HD\n(Completada - P1 a P8)"]
    Fase3 --> Fase4["Fase 4: Endurecimiento, CI 4x & Release v1.0\n(En Curso - QA Hardware)"]
```

### 4.1 Fase 1: Motor Fundamental y Acústica de Precisión (Completada)
* [x] Algoritmo McLeod Pitch Method (MPM) con NSDF e interpolación parabólica.
* [x] Afinador estroboscópico virtual con visualización de armónicos $H_1\dots H_8$.
* [x] 8 Temperamentos históricos y calibración continua de $A_4$ (415–466 Hz).
* [x] Renderizador vectorial SMuFL y editor interactivo con patrón Memento.
* [x] Importador/Exportador MusicXML 3.1, MIDI SMF, ABC, WAV/MP3 y PDF/OMR.

### 4.2 Fase 2: Suites Sinergéticas, Hiperconectividad y Auditorías UX (Completada — Olas 1 a 7)
* [x] **Afinador Inteligente & Suite Vocal:** Detección tímbrica, Auto-Tune TD-PSOLA en vivo con bypass A/B (`US-UX-18`) y Modo Melodyne.
* [x] **Shell Pro-Studio Multi-Tema & Command Palette:** `MainAppShell` con Inspector Contextual Derecho dinámico por pestaña (`0..5`, `US-UX-13`), paleta universal (`Ctrl+K`) y skins sincronizados (`Obsidian Pro`, `Conservatory Ivory`, `OLED Monochrome`, `US-UX-11`).
* [x] **Partitura Táctil & Manipulación Directa:** *Ghost Note SMuFL* al pasar el cursor (`US-UX-12`), bucle A-B real de compases conectado a `ScorePlaybackCoordinator` (`US-HC-03`, `US-UX-11`), Popover estilo Dorico y barra inline de 5-Stems.
* [x] **Rack Modular & Hiperconectividad (`StudioPatchbayRoutingService` / `SignalBus`):** 6 macro-perillas *Smart Controls* con enlace DSP bidireccional (`US-HC-02`), mini-módulos vivos `djConsole` / `stemMixer` y perillas rotatorias tokenizadas (`US-UX-15`).
* [x] **Bóveda Multimedia (`MediaVault`) & Consola DJ Dual-Deck:** Timeline multipista con preescucha inline `Play/Stop` y scrubbing (`US-UX-17`), enrutamiento `MediaVault <-> DJ / Canal C` (`US-HC-01`), inyección real de `activePackage` (`US-HC-04`), presets 1-clic de Stems (`Acapella / Instrumental / Todos`) y quick-snap de Crossfader (`US-UX-16`).
* [x] **Tunner DSL, Contenedor `.tun` y Servidor MCP:** Intérprete `Tunner DSL` con Terminal REPL integrado, sistema de archivos estilo VS Code y servidor MCP nativo en Dart (`lib/mcp/`) con 23 módulos (`78` resources, `192` tools, `44` prompts).

### 4.3 Fase 3: Aceleración FFI Nativa, Estudios Simulables y Expansión Polifónica (Completada)
* [x] **Biblioteca Nativa C SIMD (`native/dsp/`):** `tunner_dsp.c` / `tunner_dsp.h` (`miniaudio` pull-graph, filtros biquad, autocorrelación, `tinysoundfont`) integrados vía `dart:ffi`.
* [x] **Reverberación & Audio Espacial 3D:** Reverberación Schroeder-Moorer y paneo binaural HRTF (ITD/ILD).
* [x] **10 Estudios Simulables Clase GarageBand & MCP:** `Guitar`, `Piano`, `Bass`, `Drums` y 6 estudios extendidos en `EnsembleInstrumentStudioEngine` (*Smart Strings*, *Brass Section*, *Woodwind Solo*, *Analog Synth Pad*, *World Plucked*, *Latin Percussion*) con `GarageBandMultiInstrumentHubWidget` y 5 módulos MCP dedicados.
* [x] **Alexandria Sequence Library & Descompositor Polifónico FFT:** Compresión lossless `TALX`/`TSEQ` (`AlexandriaLibraryMcpModule`), descompositor FFT Radix-2 (`FftPolyphonicInstrumentDecomposer`), **Gran Pentagrama SMuFL** (`InstrumentClef.grandStaff` + `brace` `0xE000`) y *Partituras Pregrabadas* de bajo/ritmo exportables a Decks A/B.

### 4.4 Fase 4: Endurecimiento Arquitectónico, CI Ágil y Certificación v1.0 (En Curso)
* [x] **Bucle Pedagógico Cerrado & Ebbinghaus:** Generación de ejercicios correctivos desde `PracticeReportModal` (`US-HC-06`), acoplamiento adaptativo de `BlindEarTrainerModal` con curva de olvido Ebbinghaus (`US-HC-07`), flujo de 3 etapas y puentes inline Acorde->Dron/Tutor (`US-UX-14`) y 12 fundamentales cromáticas con comparador `12-TET vs. JI` (`US-UX-18`).
* [x] **Certificación PDF con Integridad SHA-256** y catálogo canónico TTC.
* [x] **Auditoría Arquitectónica Completa (P1–P8, US-9, US-10):** Núcleo compartido `lib/core/music_domain/` sin ciclos SCC (`ARCH-07`), dominio 100% puro sin `dart:io` (`ARCH-09`), atomización de `TunerViewModel` en 12 controladores/mixins (`US-10`), migración integral de tokens y `StudioIcon` (`US-9`), `flutter analyze` con **0 issues** y CI con sharding paralelo `4x` + gate de cobertura $\ge 70\%$.
* [ ] **Pruebas manuales de campo en hardware físico:** Ejecutar los 10 escenarios de [01_v1_0_0_manual_qa_validation_protocol.md](docs/06_qa_and_manual_testing/01_v1_0_0_manual_qa_validation_protocol.md) y actualizar `docs/07_releases/release_notes_v1.0.0.md` + tag oficial `v1.0.0`.

---

## 5. Cómo Colaborar en Tunner (Call for Contributors)

Tunner es un proyecto impulsado por la comunidad para la comunidad musical y de ingeniería de audio. Creemos firmemente que la mejor tecnología acústica nace de la intersección entre músicos, científicos de DSP y artesanos del software.

### 5.1 Regla Cardinal de GitFlow: Protección de `main` y Base `qa`

> [!IMPORTANT]
> **Solo el Mantenedor Principal toca la rama `main`.**  
> Para preservar la estabilidad absoluta del proyecto y garantizar que la rama `main` contenga exclusivamente versiones canónicas etiquetadas y verificadas:
> 1. Todas las ramas de funcionalidad se bifurcan a partir de `qa` (`feature/*` o `fix/*`).
> 2. Todos los Pull Requests de colaboradores deben tener como rama base de destino `qa` (`base: qa`).
> 3. Los merges de `qa` a `main` son ejecutados de manera periódica y exclusiva por el Mantenedor Principal ([@Nicolas11Leon](https://github.com/Nicolas11Leon)) tras superar los ciclos de auditoría y QA.

```mermaid
gitGraph
    commit id: "v1.0.0 (main)"
    branch qa
    checkout qa
    commit id: "qa-init"
    branch feature/nueva-tarea
    checkout feature/nueva-tarea
    commit id: "feat: clean arch"
    commit id: "test: 100% pass"
    checkout qa
    merge feature/nueva-tarea id: "PR #X merge a qa"
    checkout main
    merge qa id: "Release Oficial (Solo Mantenedor)"
```

### 5.2 Tablero Kanban Centralizado (GitHub Projects)

Todas las iniciativas, épicas y tareas abiertas para la comunidad se gestionan públicamente en el **Tablero Kanban de GitHub Projects**:

* **Tablero Kanban Oficial:** [Tunner Project Board en GitHub](https://github.com/Nicolas11Leon/Tunner/projects)
* **Organización del Tablero:**
  - **Backlog / Disponibles:** Tareas priorizadas pendientes de asignación. Busca las etiquetas `good first issue` y `help wanted`.
  - **En Análisis y Diseño:** Tareas con redacción de Caso de Uso y ADR en curso.
  - **En Desarrollo:** Tareas asignadas con ramas de funcionalidad activas.
  - **En Revisión / QA:** Pull Requests abiertos contra la rama `qa` en proceso de code review y verificación de tests.
  - **Completado en QA:** Funcionalidades verificadas en `qa` listas para el próximo release.

### 5.3 ¿Cómo empezar a colaborar en 5 pasos?

1. **Revisa la Constitución y Guías Técnicas:**  
   Lee [AGENTS.md](AGENTS.md) (constitución de no-negociables) y la [Guía de Contribución](CONTRIBUTING.md).
2. **Selecciona y Reclama tu Tarea en GitHub Issues / Projects:**  
   Encuentra una tarea en el tablero Kanban o en los [Issues del repositorio](https://github.com/Nicolas11Leon/Tunner/issues). Deja un comentario formal indicando: *"Deseo tomar esta tarea"*. Un mantenedor te asignará formalmente el Issue para evitar duplicidad de esfuerzo.
3. **Prepara tu Entorno Local y bifurca desde `qa`:**  
   ```bash
   git clone https://github.com/TU_USUARIO/Tunner.git
   cd Tunner
   git remote add upstream https://github.com/Nicolas11Leon/Tunner.git
   git fetch upstream
   git checkout -b feature/nombre-de-la-tarea upstream/qa
   flutter pub get
   ```
4. **Desarrolla con Disciplina Técnica:**  
   - 100% Clean Architecture (capa de dominio pura en Dart, sin dependencias de Flutter UI).
   - Documentación previa (Caso de Uso formal o ADR si introduces cambios estructurales).
   - Pruebas unitarias acompañando cada nueva funcionalidad.
   - Política de Cero Emojis en código, commits, tests y documentación.
5. **Verifica y Abre tu Pull Request contra `qa`:**  
   ```bash
   flutter analyze --no-fatal-infos  # Debe reportar 0 issues
   flutter test                      # 100% de pruebas pasando
   git push origin feature/nombre-de-la-tarea
   ```
   Abre el Pull Request en GitHub seleccionando **`base: qa`** y vincula el número de issue (ej. `Closes #XX`).

### 5.4 Perfiles de Colaboración
| Perfil | Áreas de Impacto en Tunner |
| :--- | :--- |
| **Músicos y Educadores** | Diseñar ejercicios de estudio, afinar curvas de temperamentos históricos, validar instrumentos y proponer afinaciones alternativas. |
| **Ingenieros de Audio y DSP** | Investigar algoritmos de detección de tono polifónico, optimizar filtros acústicos digitales, crear scripts para Tunner DSL y expandir la síntesis SoundFont/SFZ. |
| **Desarrolladores Flutter y Dart** | Optimizar el rendimiento gráfico del lienzo SMuFL a 60/120 FPS, mejorar la interfaz y atajos DAW, y enriquecer el Rack Modular. |
| **Desarrolladores C++ y Rust** | Colaborar en el futuro motor DSP nativo de ultra baja latencia con `dart:ffi` y optimizaciones SIMD. |
| **Traductores y Diseñadores** | Traducir Tunner a más idiomas (i18n), diseñar temas accesibles de alto contraste y redactar guías técnicas de usuario. |

---

## 6. Arquitectura de Software y Estructura del Repositorio

El proyecto implementa la arquitectura **Monolito Modular Feature-First con Clean Architecture** ([ADR-0004](docs/04_adrs/0004_modular_monolith_feature_first_clean_architecture.md)):

```
tunner/
├── lib/                            # 727 archivos Dart (Clean Architecture modular, cero ciclos SCC)
│   ├── core/                       # Nucleo transversal del Studio OS
│   │   ├── audio/                  # Motor maestro I/O, captura, cadena DSP, reverb/binaural
│   │   ├── channels/               # StudioPatchbayRoutingService y matriz de canales
│   │   ├── design_system/          # Atomos, moleculas, StudioIcon y tokens multi-tema
│   │   ├── docking/                # Sistema profesional de ventanas acoplables (DAW docking)
│   │   ├── domain/                 # Primitivas musicales puras en Dart
│   │   ├── dsl/                    # Lexer, parser, AST e interprete de Tunner DSL
│   │   ├── file_system/            # Explorador estilo VS Code y gestion de activos locales
│   │   ├── logging/                # Telemetria estructurada local
│   │   ├── music_domain/           # Shared Kernel musical puro (ScoreTree, Clefs, SongPackage)
│   │   ├── packaging/              # Empaquetado multiplataforma
│   │   ├── terminal/               # Consola REPL integrada para Tunner DSL
│   │   └── theme/                  # Obsidian Pro, Conservatory Ivory y OLED Monochrome
│   ├── mcp/                        # Servidor MCP nativo en Dart (23 modulos, fachada headless)
│   ├── features/                   # 32 modulos feature-first
│   │   ├── acoustic_lab/           # Espectrograma de armonicos FFT y centroide timbrico
│   │   ├── audio_synthesizer/      # Sintetizador SoundFont SF2 y envolventes ADSR
│   │   ├── chord_analyzer/         # Analizador polifonico y visualizador armonico H1-H8
│   │   ├── customization/          # Perfiles de usuario, atajos y personalizacion
│   │   ├── dj_console/             # Consola DJ Dual-Deck, Stems, FX y grabador WAV
│   │   ├── drone/                  # Dron armonico continuo y referencia polifonica
│   │   ├── ear_training/           # Entrenador auditivo a ciegas + motor Ebbinghaus
│   │   ├── exercise_generator/     # Generador algoritmico y correctivo de ejercicios
│   │   ├── guided_lessons/         # Catalogo TTC, lecciones guiadas y salto rapido 'J'
│   │   ├── harmonic_tutor/         # Tutor de entonacion justa (12 raices y comparador 12-TET/JI)
│   │   ├── instrument/             # Taxonomia Hornbostel-Sachs, GM y lutheria microtonal
│   │   ├── media_vault/            # Boveda Multimedia, timeline multipista y scrubbing
│   │   ├── metronome/              # Reloj determinista en Isolate, sub-ticks y Tap Tempo
│   │   ├── mixer/                  # Consola mezcladora multicanal
│   │   ├── modular_rack/           # Rack drag-and-drop, SignalBus y Smart Controls
│   │   ├── navigation/             # MainAppShell, Inspector Contextual y Command Palette
│   │   ├── pedagogy/               # Orquestacion de sesiones y seguimiento pedagogico
│   │   ├── pedagogy_profiles/      # Perfiles adaptativos y scaffolding de dificultad
│   │   ├── pedagogy_report/        # Reportes y certificados PDF con hash SHA-256
│   │   ├── persistence/            # Persistencia atomica offline (.tmp + rename)
│   │   ├── practice_evaluator/     # Analitica pedagogica 4D (rushing, dragging, entonacion)
│   │   ├── practice_recorder/      # Grabador multipista AAC/WAV con puentes a AutoTune/Score
│   │   ├── project_format/         # Contenedor de proyecto .tun y serializacion lossless
│   │   ├── score_editor/           # Editor interactivo, paleta ritmica y patron Memento
│   │   ├── sheet_music/            # Renderizador SMuFL 60/120 FPS y Ghost Note hover
│   │   ├── song_library/           # Descompositor de canciones, stems y repertorio
│   │   ├── transcription/          # Transcripcion monofonica y polifonica en vivo
│   │   ├── tuner/                  # Estimador McLeod MPM (NSDF), estroboscopico y 8 temperamentos
│   │   ├── universal_importer/     # Codecs MusicXML 3.1, MIDI SMF, ABC, PDF/OMR y WAV/MP3
│   │   ├── vocal_autotune/         # Suite vocal TD-PSOLA, bypass A/B y modo Melodyne
│   │   └── workspaces/             # Espacios de trabajo unificados (Aprendizaje, Lab, Partitura)
│   └── main.dart                   # Punto de entrada de la aplicacion
├── native/dsp/                     # Biblioteca nativa C SIMD (tunner_dsp.c / tunner_dsp.h)
├── test/                           # 406 archivos de prueba (3,650+ casos unitarios, widget, E2E y arquitectura)
├── docs/                           # 267 Casos de Uso, 281 ADRs, Planes y Especificaciones
└── CONTRIBUTING.md                 # Guia detallada para colaboradores del proyecto
```

---

## 7. Compilación, Pruebas y Puesta en Marcha

### Requisitos Previos
* **Flutter SDK:** Canal estable (`^3.11.5` o superior).
* **Dart SDK:** (`^3.11.5` o superior).
* Micrófono habilitado en el sistema operativo.

### Instalación y Verificación
```bash
# 1. Clonar el repositorio
git clone https://github.com/Nicolas11Leon/Tunner.git
cd Tunner

# 2. Descargar dependencias locales (solo la primera vez o tras cambios en pubspec.yaml)
flutter pub get

# 3. Analisis estatico de codigo (0 errores / 0 advertencias)
flutter analyze --no-fatal-infos

# 4. Ejecucion de la suite completa de pruebas en modo offline (--no-pub)
flutter test --no-pub
```

### Ejecución en Plataformas Compatibles (100% Offline con `--no-pub`)
```bash
# Linux Desktop (Nativo)
flutter run -d linux --no-pub

# Android (Dispositivo fisico o emulador)
flutter run -d android --no-pub

# macOS Desktop
flutter run -d macos --no-pub

# Windows Desktop
flutter run -d windows --no-pub

# iOS (Requiere entorno macOS y Xcode)
flutter run -d ios --no-pub
```

---

## 8. Licencia y Créditos

### 8.1 Licencia de Software Libre y Garantía Copyleft
**Tunner** se distribuye como un bien público abierto bajo los términos de la **GNU Affero General Public License v3.0 (AGPLv3)**. Consultar el archivo [LICENSE](LICENSE) para la declaración legal completa.

Bajo los principios fundamentales de la licencia AGPLv3:
* **Libertad de Uso y Ejecución:** Cualquier músico, estudiante, docente, investigador o institución educativa puede utilizar Tunner de forma totalmente libre y sin restricciones comerciales o académicas.
* **Libertad de Inspección y Modificación:** El código fuente es 100% abierto y transparente para ser auditado, adaptado, optimizado y evolucionado.
* **Garantía Copyleft Fuerte:** Cualquier trabajo derivado, bifurcación (*fork*) o servicio alojado en red debe distribuirse bajo la misma licencia AGPLv3, garantizando que las mejoras de ingeniería reviertan permanentemente a la comunidad musical.
* **Compromiso Offline-First:** Tunner garantiza que el núcleo de procesamiento de señales, análisis espectral, afinación y pedagogía funcionará siempre de manera local y autónoma, sin telemetría invasiva, muros de pago ni dependencia de servidores remotos.

### 8.2 Autoría y Dirección de Arquitectura
* **Autor Original y Arquitecto del Sistema:** **Nicolás León** ([@Nicolas11Leon](https://github.com/Nicolas11Leon)).
* **Colaboración Destacada:** **Mateo** ([@mateolp2309-dotcom](https://github.com/mateolp2309-dotcom)) — Co-autor en la suite de 10 Estudios Simulables clase GarageBand, *Alexandria Sequence Library* (`TALX`/`TSEQ`), descompositor polifónico FFT y Gran Pentagrama.
* **Constitución de Desarrollo:** Toda la arquitectura, el diseño de clases y la disciplina de latencia sub-10ms se rigen estrictamente bajo los mandatos no negociables de [AGENTS.md](AGENTS.md).

### 8.3 Agradecimientos y Créditos Científicos y Tecnológicos
El desarrollo de Tunner se fundamenta en investigaciones acústicas seminales, estándares abiertos de la industria musical y tecnologías de sistemas de alto rendimiento:

1. **Estimación Fundamental de Tono (DSP & MPM):**
   * **Philip McLeod & Geoff Wyvill** (Universidad de Otago, Nueva Zelanda, 2005) por la formulación y publicación del algoritmo *McLeod Pitch Method (MPM)* y la función de diferencia cuadrada normalizada (*Normalized Square Difference Function - NSDF*), núcleo del detector monofónico de alta precisión de Tunner resistente a saltos de octava.
2. **Tipografía Musical y Notación Vectorial (SMuFL):**
   * **W3C Music Notation Community Group** por la especificación abierta **SMuFL** (*Standard Music Font Layout*) y a los diseñadores de la fuente abierta *Bravura* (Steinberg Media Technologies), cuyos mapas glíficos normalizados rigen el renderizado vectorial de cabezas de nota, plicas, silencios y armaduras en el lienzo a 60/120 FPS.
3. **Síntesis Acústica por Tablas de Ondas (SoundFont SF2):**
   * **Creative Technology Ltd. & E-mu Systems** por la especificación técnica abierta de **SoundFont 2.04**, estándar industrial implementado en el parser binario RIFF y sintetizador SF2 en memoria de Tunner para reproducir instrumentos acústicos de referencia con latencia determinista.
4. **Organología y Clasificación Universal de Instrumentos:**
   * **Erich Moritz von Hornbostel & Curt Sachs** (1914) por la clasificación taxonómica Hornbostel-Sachs (aerófonos, cordófonos, idiófonos, membranófonos y electrófonos).
   * **The MIDI Association (AMEI / MMA)** por las especificaciones de General MIDI Nivel 1 y 2, utilizadas para la asignación canónica de patches, controladores continuos (CC) y transposición orquestal.
5. **Metodología de Corrección Tonal y Edición Visual:**
   * A las tecnologías pioneras de **Antares Audio Technologies** (Auto-Tune) y **Celemony Software** (Melodyne), cuyas metodologías de cuantización a escalas modales y edición gráfica de notas sobre partitura inspiraron la Suite Vocal y el Melodyne Mode de Tunner.
6. **Ecosistema de Ejecución y Runtime:**
   * Al equipo de ingeniería de **Google Flutter & Dart** por proveer un runtime multiplataforma reactivo de ultra baja latencia con soporte nativo de Isolates multihilo y compilación AOT (Ahead-of-Time) hacia código de máquina nativo.
