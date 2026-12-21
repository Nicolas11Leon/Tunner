# Implementation Plan & Super UI/UX Backlog: Tunner Intuitive Studio (`Simple | Pro`)

> [!IMPORTANT]
> **Audit Basis:** 100% grounded in a full static audit of all **300 Dart presentation files** across **34 core & feature modules** on `origin/main` (`edd1419b`). Zero speculative or generic filler stories — every single Epic and User Story maps to verified files, real UX bugs, silent failures, orphaned widgets, or progressive-disclosure gaps.

---

## Metadatos del Plan

- **ID del Plan:** `PLAN-UX-SUPER-2026-01`
- **Título de la Implementación:** `Super UI/UX Overhaul: Universal Simple / Advanced Mode, Zero Silent Failures & Per-Feature Usability`
- **Fase del Proyecto:** `Fase 4 — Product Polish, Progressive Disclosure & Studio Ergonomics`
- **Estado:** `Propuesto` (Awaiting Creator Approval before GitHub Backlog Upload & PR Execution)
- **ADR Relacionado:** `ADR-UX-SIMPLE-PRO` (to be authored in `docs/04_adrs/` in Wave 0)
- **Documento Funcional Base:** `docs/templates/plantilla_plan_implementacion.md` & `AGENTS.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Transform **Tunner** from a dense, developer-centric, conservatory-first power-user tool into an **effortlessly intuitive, zero-silent-failure musical workstation** where **every single module** adheres to one universal progressive-disclosure contract:

1. **Simple Mode (Default):** Clean, plain-language Spanish UI with sensible defaults, 1-tap presets, direct visual/audio confirmation on every action, and visible file destinations (`Saved to <folder>` + **`Abrir carpeta`**).
2. **Advanced / Pro Mode (Opt-In Toggle — global + per-module expandable drawer):** Full access to all DSP sliders, historical temperaments, multi-voice/staff notation, MIDI learn, patchbay routing, OMR tuning, and studio mastering without sacrificing a single existing capability.
3. **Zero Silent Failures & Zero Orphaned Features:** Fix critical live UX regressions discovered during the 300-file audit (e.g., silent `PracticeRecorderService` failure under `NativeAudioEngine`, silent no-op AutoTune `"Afinar"` when live switch is OFF, frozen Master VU / Player scrubbers, false-positive green `LOCK` in `HarmonicTutorModal`, 163 px Media Vault playhead drift, `.sf2` modal overflow crash, and 20+ already-built but unmounted UI widgets).

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - All 34 presentation/UI areas across `lib/core/` and `lib/features/` organized into **32 Epics (`UX-E01` – `UX-E32`)** and **184 atomic User Stories (`UX-001` – `UX-184`)**.
  - Presentation-layer reactivity fixes, controller error surfacing, file-destination confirmation UX, and wiring of existing tested domain/presentation components that are currently orphaned.
  - Strictly preserving Clean Architecture (`domain/` pure Dart, `<= 700 LOC` per `.dart` file, zero `FLUTTER_TEST` in `lib/`, zero `Color(0x...)` or raw `Icons.*` regressions, zero Tarjan SCC cycles).
- **Excluido (Out-of-Scope):**
  - Rewriting core C11 DSP kernels (`tunner_audio_engine.c`, `tunner_dsp.c`) except minor FFI status/error hooks already exposed.
  - Removing any existing musical or DSP capability (every advanced control moves cleanly into **Advanced Mode**, never deleted).
  - Cloud accounts, telemetry servers, or online dependencies (**100% Offline-First** per `AGENTS.md`).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - **Dart SDK:** `^3.11.x` (stable)
  - **Flutter SDK:** `3.41.9` (`stable` channel, pinned in CI/release workflows)
  - **Audio / UI Plugins:** Existing locked stack (`provider`, `audioplayers`, `record`, `file_picker`, `path_provider`, `desktop_drop`, native `miniaudio` via `dart:ffi` & Native Assets) — **zero new third-party dependencies required**.
- **Riesgo Tecnológico:**
  - **¿Introduce dependencias nativas o FFI?** No (uses existing native bridges and `StudioDesignTokens`).
  - **¿Afecta el rendimiento del bucle principal de Flutter?** Positive impact: fixing broken `context.select` identity traps (e.g., `PracticeRecorderDock`), switching `MasterStripPanel`/`MasteringChainPanel` to `masterMeterStream`, and offloading synchronous SoundFont/PDF preview calls off the UI thread directly improves 60/120 FPS fluidity.

---

## 3. Universal Progressive Disclosure Architecture (`Simple | Pro`)

```mermaid
flowchart TD
    User["Musician / Student / Producer"] --> ModeGate{"Global Studio Experience Mode\n(Default: Simple Mode)"}
    ModeGate -->|"Simple Mode (Default)"| SimpleShell["Clean 4-Tab Shell\n(Home · Practice/Tuner · Scores · Tools)"]
    ModeGate -->|"Pro / Studio Mode"| ProShell["Full 6-Tab DAW Shell\n(+ Modular Rack · DJ Pro · Inspector · Patchbay)"]

    SimpleShell --> SharedContract["Universal Module UX Contract"]
    ProShell --> SharedContract

    SharedContract --> C1["1. One-Tap Presets & Plain Language\n(Zero raw DSP/Jira jargon upfront)"]
    SharedContract --> C2["2. Truthful Feedback & Save Confirmation\n(File path + 'Abrir carpeta' + real errors)"]
    SharedContract --> C3["3. Local 'Ajustes Avanzados' Drawer\n(Expandable per-tool without switching global mode)"]
    SharedContract --> C4["4. Semantic Icons & WCAG Legibility\n(>= 10px font, >= 40px touch, dark & light safe)"]
    SharedContract --> C5["5. Reactive Streams & Non-Blocking IO\n(Zero frozen meters/scrubbers, zero UI-thread stalls)"]
```

### Top 10 Critical Live UX Bugs Discovered in the 300-File Audit (P0 Priorities)
1. **Silent Recording Failure (`UX-037`):** `PracticeRecorderService` throws `StateError` when `NativeAudioEngine` is active, and `PracticeRecorderController.startPracticeRecording()` swallows it silently (`studio_composition_root.dart:361-364`, `practice_recorder_controller.dart:250-271`).
2. **Silent No-Op AutoTune Export (`UX-045`):** Tapping `Afinar` in `VocalAutoTuneModal` while Live AutoTune is OFF saves 100% raw untouched audio and still displays `"Toma afinada creada"` (`vocal_autotune_processor.dart:147-149`).
3. **Frozen Playback & Master Meters (`UX-039`, `UX-053`):** `PracticeRecordingPlayerModal` (`context.read` on position/playing) and `MasterStripPanel` / `MasteringChainPanel` (sync read instead of `masterMeterStream`) never update live.
4. **False-Positive Green `LOCK` During Silence (`UX-104`):** `HarmonicTutorModal` falls back to `rootFrequency` when `activeAnalysis == null`, showing green `"Consonancia Pura (Lock)"` and `"0.0 Hz • LOCK"` before any note is played.
5. **163 px Media Vault Playhead Drift (`UX-117`):** `TimelinePlayheadPainter` draws at `x = 0` directly over the `163 px` track header, and the scrub ruler sits outside the horizontal scroll view.
6. **SoundFont Modal Overflow Crash (`UX-065`):** `InstrumentSoundFontSelectorModal` puts a non-scrollable `ListView` inside a non-scrollable `Column`, crashing/overflowing on any real 128-preset `.sf2` bank, and hardcodes `Colors.white`.
7. **Broken `"Cancelar"` in Channel Inspector (`UX-061`):** `StudioRenameChannelModal` mutates live gain/mute/plugs immediately; clicking `"Cancelar"` leaves all audio/routing edits applied.
8. **Live DJ Stems & File-Backed Recording Gaps (`UX-111`, `UX-112`):** `DjVmHardwareInputController` never calls `syncDeckEffects` on stem changes, and DJ recording silently writes empty audio for file-backed local tracks.
9. **OMR Dropdown Snap-Back & Alexandria Tap Bugs (`UX-140`, `UX-143`):** `OmrReviewDialog` reads `original.measures` instead of `_correctedScore.measures`; tapping Alexandria songs leaves the dummy melody in `SongDecomposerModal`.
10. **Non-Reactive Patchbay & Broken Exercise Handoff (`UX-162`, `UX-174`):** `StudioPatchbayModal` is a `StatelessWidget` that never repaints when ports connect/disconnect; `ExerciseGeneratorModal` closes into thin air because callers never pass `onNavigateToTab`.

---

## 4. Master Epic Index (32 Epics · 184 User Stories)

| Wave | Epic ID | Feature / Module | Stories | P0 | P1 | P2/P3 | Pts | Lead Agent |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **W0** | `UX-E01` | Global Progressive Disclosure (`Simple \| Pro`) & Design System | 6 | 2 | 3 | 1 | 26 | `agent:flutter-ux-120fps` |
| **W0** | `UX-E02` | Navigation, Home Hub, Unified Search & Shell Parity | 8 | 1 | 4 | 3 | 34 | `agent:flutter-ux-120fps` |
| **W0** | `UX-E03` | Audio Onboarding & First-Run Hardware Wizard | 5 | 0 | 4 | 1 | 17 | `agent:flutter-ux-120fps` |
| **W0** | `UX-E04` | Workspaces & Unlockable Docking Layout System | 6 | 0 | 3 | 3 | 24 | `agent:clean-architect` |
| **W0** | `UX-E05` | Drag & Drop, File Explorer & Studio Terminal | 6 | 0 | 3 | 3 | 21 | `agent:media-storage-engineer` |
| **W0** | `UX-E06` | Theme & Visual Customization | 5 | 0 | 3 | 2 | 16 | `agent:flutter-ux-120fps` |
| **W1** | `UX-E07` | **Practice Recorder & Takes Library** *(Creator Priority)* | 8 | 3 | 4 | 1 | 33 | `agent:media-storage-engineer` |
| **W1** | `UX-E08` | **Vocal AutoTune** *(Creator Priority)* | 8 | 2 | 4 | 2 | 32 | `agent:acoustics-pitch-scientist` |
| **W1** | `UX-E09` | Core Audio Hardware Matrix & Master Console | 7 | 2 | 3 | 2 | 29 | `agent:c11-dsp-engineer` |
| **W1** | `UX-E10` | Modular Channels & Patchbay Routing | 5 | 1 | 2 | 2 | 19 | `agent:modular-synth-engineer` |
| **W1** | `UX-E11` | Audio Synthesizer, SoundFont Selector & Stems Export | 6 | 1 | 3 | 2 | 23 | `agent:modular-synth-engineer` |
| **W1** | `UX-E12` | Unified Stem Mixer (`lib/features/mixer/presentation/`) | 6 | 1 | 3 | 2 | 22 | `agent:clean-architect` |
| **W2** | `UX-E13` | Chromatic & Pro Tuner | 7 | 1 | 4 | 2 | 28 | `agent:acoustics-pitch-scientist` |
| **W2** | `UX-E14` | Metronome & Tap Tempo | 5 | 0 | 4 | 1 | 18 | `agent:flutter-ux-120fps` |
| **W2** | `UX-E15` | Harmonic Drone | 5 | 0 | 2 | 3 | 15 | `agent:acoustics-pitch-scientist` |
| **W2** | `UX-E16` | Acoustic Lab & Harmonic Spectrogram | 5 | 0 | 3 | 2 | 16 | `agent:acoustics-pitch-scientist` |
| **W2** | `UX-E17` | Polyphonic Chord Analyzer | 5 | 0 | 3 | 2 | 19 | `agent:acoustics-pitch-scientist` |
| **W2** | `UX-E18` | Harmonic Tutor (Just Intonation) | 5 | 1 | 3 | 1 | 18 | `agent:pedagogy-musicologist` |
| **W3** | `UX-E19` | DJ Console Pro | 8 | 2 | 4 | 2 | 38 | `agent:dj-audio-specialist` |
| **W3** | `UX-E20` | Media Vault & Multi-Track Timeline | 8 | 2 | 4 | 2 | 38 | `agent:media-storage-engineer` |
| **W4** | `UX-E21` | Sheet Music Viewer & Engraving Canvas | 6 | 0 | 4 | 2 | 26 | `agent:smufl-notation-architect` |
| **W4** | `UX-E22` | Score Editor & Unified Score Export | 6 | 0 | 4 | 2 | 27 | `agent:smufl-notation-architect` |
| **W4** | `UX-E23` | Universal Importer & OMR Review | 5 | 1 | 2 | 2 | 19 | `agent:smufl-notation-architect` |
| **W4** | `UX-E24` | Song Library & Song Decomposer | 6 | 1 | 3 | 2 | 23 | `agent:smufl-notation-architect` |
| **W4** | `UX-E25` | Audio-to-Score & Live Transcription | 5 | 0 | 4 | 1 | 22 | `agent:acoustics-pitch-scientist` |
| **W5** | `UX-E26` | Virtual Instruments & Interactive Studios | 6 | 0 | 4 | 2 | 26 | `agent:modular-synth-engineer` |
| **W5** | `UX-E27` | Modular Studio Rack & Visual Patchbay | 6 | 1 | 3 | 2 | 26 | `agent:modular-synth-engineer` |
| **W5** | `UX-E28` | Guided Lessons & Learning Path | 4 | 1 | 2 | 1 | 15 | `agent:pedagogy-musicologist` |
| **W5** | `UX-E29` | Ear Training (Intervals & Harmony) | 4 | 0 | 3 | 1 | 15 | `agent:pedagogy-musicologist` |
| **W5** | `UX-E30` | Algorithmic Exercise Generator | 3 | 1 | 1 | 1 | 10 | `agent:pedagogy-musicologist` |
| **W5** | `UX-E31` | Learner Profiles, Practice Evaluator & PDF Reports | 5 | 0 | 3 | 2 | 18 | `agent:pedagogy-musicologist` |
| **W5** | `UX-E32` | Unified Pedagogy Hub & Unwired Pedagogy Engines | 4 | 0 | 2 | 2 | 21 | `agent:pedagogy-musicologist` |
| **TOTAL** | **32 Epics** | **All 34 Presentation Modules** | **184** | **24** | **101** | **59** | **734** | **9 Specialist Agents** |

---

## 5. Detailed Backlog by Wave & Epic

---

### WAVE 0 — Global Foundations, Shell, Onboarding, Workspaces & Themes (`UX-E01` – `UX-E06`)

#### Epic `UX-E01` — Global Progressive Disclosure (`Simple | Pro`) & Unified Design System
*Modules:* `lib/core/design_system/presentation/`, `lib/core/design_system/`, `lib/features/persistence/domain/app_user_settings_entity.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-001** | `P0` | 5 | `agent:clean-architect` | **Default app experience to `Simple Mode` (`AppDisplayMode.essential`) + reusable `StudioExperienceModeToggle` & `StudioAdvancedSection` widget** (`tuner_vm_context.dart:206`, `app_user_settings_entity.dart:74`) | **Simple:** Fresh installs start in `essential` mode; every tool renders a clean collapsible `"Ajustes avanzados"` drawer persisted per module. **Advanced:** One-tap `Simple \| Pro` toggle reveals full studio chrome globally without restart. Widget tests verify persistence & default state. |
| **UX-002** | `P0` | 5 | `agent:flutter-ux-120fps` | **Fix broken `StudioIconId` semantic mappings globally** (`uiLock` used as checkmark, `uiAddRemove` used identically for `-` and `+`, `uiCloseConfirm` used for both close and check, `uiPower` used for refresh/reset/delete) | Add distinct semantic icons (`uiMinus`, `uiPlus`, `uiCheck`, `uiRefresh`, `uiTrash`, `uiMoreVert`, `uiChevronDown`, `uiUndo`, `uiRedo`, `uiVolumeMute`, `uiCablePlug`) and migrate every offending button; add static regression test preventing `uiAddRemove` on paired +/- buttons. |
| **UX-003** | `P1` | 5 | `agent:flutter-ux-120fps` | **Unify `StudioThemeScope` (`StudioDesignTokens`) and legacy `TunnerThemePalette` into a single source of truth** (`main_shell_body.dart`, `quick_action_dock_widget.dart`, `theme_customization_modal.dart`, `pro_command_palette_modal.dart`) | Changing theme updates desktop shell, modals, footer, and legacy tuner views simultaneously; remove hardcoded `foregroundColor: Colors.black` on `tokens.accentPrimary` in favor of `tokens.textOnAccent`. |
| **UX-004** | `P1` | 3 | `agent:flutter-ux-120fps` | **Fix light-mode bug in `StudioTypographyLegibilityGuard` & enforce `>= 10 px` minimum font size** (`studio_typography_legibility_guard.dart:22`, `studio_theme_visual_audit.dart`) | Make `ensureLegible` luminance-aware (lerp toward white on dark surfaces, toward near-black on light surfaces), include `DaylightHighContrastTokens.sunlightStudio` in `coreThemes`, and raise `7.5–9.5 px` micro-labels to `>= 10 px`. |
| **UX-005** | `P1` | 5 | `agent:flutter-ux-120fps` | **Wire `ResponsiveStudioBreakpoint` & `StudioUiScaleScope` at app root** (`responsive_studio_breakpoint.dart`, `studio_ui_scale_scope.dart`, `main_shell_body.dart`, `home_dashboard_screen.dart`) | Replace ad-hoc `>= 720` / `>= 900` / `>= 960` checks with `ResponsiveStudioBreakpoint` (`600` / `1024`). **Simple:** 100% / 115% / 130% readability presets. **Advanced:** Continuous 80%–150% UI scale slider. |
| **UX-006** | `P2` | 3 | `agent:flutter-ux-120fps` | **Wire `StudioResourceStatusPill` as opt-in Pro status bar telemetry & deduplicate `StudioDragGhostPreview`** (`studio_resource_status_pill.dart`, `studio_drag_ghost_preview.dart`, `studio_drag_ghost_overlay.dart`) | **Simple:** Hidden. **Advanced:** Toggleable CPU/RAM/Latency status pill in desktop footer. Consolidate the two duplicate drag-ghost overlays into one `StudioThemeScope`-aware widget. |

#### Epic `UX-E02` — Navigation, Home Hub, Unified Search & Mobile/Desktop Shell
*Modules:* `lib/features/navigation/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-007** | `P0` | 5 | `agent:flutter-ux-120fps` | **Redesign `HomeDashboardScreen` (999 LOC -> split <= 700) into a clean task-first Spanish Hub** (`home_dashboard_screen.dart`) | **Simple:** Remove engineering jargon (`WORKBENCH MODULES`, `RingBuffer 16k`, `MPM/FFI`, `Ebbinghaus`, `SignalBus`, mobile `TERMINAL (CTRL+~)`), fix `.split(' ').first` truncation, lead with `"¿Qué quieres hacer hoy?"` (Afinar, Grabar, Partituras, Aprender, AutoTune) + active instrument pill. **Advanced:** Reveal Pro DAW quick tiles & live DSP telemetry strip. |
| **UX-008** | `P1` | 5 | `agent:flutter-ux-120fps` | **Consolidate mobile/desktop shell navigation & fix mobile Settings/Tools parity** (`main_shell_body.dart`, `main_app_shell.dart`) | **Simple:** 4 crisp bottom tabs on mobile (`Inicio · Afinador · Partituras · Más`), expose Settings, Theme, Audio Setup, and Files cleanly on `< 900 px`, and prevent silent `() {}` no-ops in `MainAppShell` when audio services are null. **Advanced:** Full 6-tab DAW shell + right inspector + dual split view. |
| **UX-009** | `P1` | 3 | `agent:flutter-ux-120fps` | **Fix `QuickActionDockWidget` overlap, wrong icon, and silent pinned-tool taps** (`quick_action_dock_widget.dart`, `main_shell_body.dart`) | Collapse dock by default (or dock above `NavigationBar` without covering FABs), wire `onPinnedToolTap`, replace gear icon on Shortcuts with a keyboard icon, and remove dead `isPulsing` flag. |
| **UX-010** | `P1` | 5 | `agent:flutter-ux-120fps` | **Unify `ToolSearchModal` & `ProCommandPaletteModal` into one consistent Search/Command experience** (`tool_search_modal.dart`, `pro_command_palette_modal.dart`, `studio_command_catalog_builder.dart`) | **Simple:** Single search bar searching tools, songs, and settings in plain Spanish. **Advanced:** `Ctrl+K` / `Ctrl+P` command palette with `/slash` prompts; fix narrow-viewport header squeeze and bind `Ctrl+P` in `MainShellShortcuts`. |
| **UX-011** | `P1` | 5 | `agent:qa-ci-security-lead` | **Reconcile contradictory keyboard shortcuts, fix `PanicMuteIntent` (`0`), and wire `ContextualHelpSheet`** (`main_shell_shortcuts.dart`, `keyboard_shortcuts_modal.dart`, `contextual_help_sheet.dart`) | Fix `F1`, `T`, and `C` collisions so cheat sheet matches actual handlers 100%; guard bare `Enter` from resetting songs unexpectedly; make `PanicMuteIntent` silence drone, synth voice pool, and DJ decks; wire `onOpenHelp` to a scrollable, up-to-date `ContextualHelpSheet`. |
| **UX-012** | `P2` | 5 | `agent:flutter-ux-120fps` | **Unify `StudioSettingsModal`, `StudioCustomizationsModal` & `StudioAutomationsModal` into one tabbed Settings dialog** (`modals/studio_settings_modal.dart`, `studio_customizations_modal.dart`, `studio_automations_modal.dart`) | **Simple Tab ("Básico"):** Audio Setup, Instrument, A4=440/442, Simple/Pro mode, Theme. **Advanced Tab ("Motor y Automatización"):** Historical temperaments, FPS, cents precision, remove non-functional disabled YIN radio button, keep automations dialog stateful with configurable BPM/bar increments. |
| **UX-013** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix `MainShellNavigationTree` recording state check & WAV tap behavior** (`widgets/main_shell_navigation_tree.dart`) | Check `viewModel.isAudioRecording` (not `isRecording` mic tuner) for practice recording toggle; tapping a saved recording opens it in the Recorder Player instead of jumping to DJ Deck A; return failure when `_movePayloadIntoFolder` moves 0 items. |
| **UX-014** | `P3` | 3 | `agent:flutter-ux-120fps` | **Polish `MainShellInspector` typography & active reference-pitch highlight** (`widgets/main_shell_inspector.dart`) | Raise `9.5 px` monospace copy to `>= 11 px`, highlight active `A4=440`/`A4=442` pill, and hide inspector completely in Simple Mode. |

#### Epic `UX-E03` — Audio Onboarding & First-Run Hardware Wizard
*Modules:* `lib/features/audio_onboarding/presentation/audio_onboarding.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-015** | `P1` | 5 | `agent:flutter-ux-120fps` | **Add live microphone VU level meter & permission status to Onboarding Step 1** (`AudioOnboardingDialog`) | **Simple:** Users immediately see a live green signal bar when speaking/playing + clear `"Permiso denegado — Abrir ajustes"` CTA instead of picking a mic blindly. |
| **UX-016** | `P1` | 3 | `agent:c11-dsp-engineer` | **Add `"Probar sonido"` (440 Hz chime test tone) button to Onboarding Step 2** (`AudioOnboardingDialog`) | **Simple:** 1-tap test chime through the selected output device with audible confirmation question (`"¿Escuchaste el tono?"`) and troubleshooting link if silent. |
| **UX-017** | `P1` | 3 | `agent:flutter-ux-120fps` | **Add hot-plug `"Refrescar dispositivos"` button for newly connected USB interfaces/headsets** (`AudioOnboardingDialog`) | Re-enumerates input & output devices in place without closing the wizard, preserving current valid selection. |
| **UX-018** | `P1` | 3 | `agent:flutter-ux-120fps` | **Replace opaque English preset names with plain-Spanish goal cards + expandable engine specs** (`AudioOnboardingDialog`, `AudioProfilePresetEntity`) | **Simple:** Plain-Spanish cards (*Práctica diaria*, *Baja latencia en vivo*, *Ahorro de batería*) with 1-line explanations. **Advanced:** Expandable `"Ver detalles del motor"` showing sample rate, buffer frames, estimated ms, and current `"Actual"` values. |
| **UX-019** | `P2` | 3 | `agent:flutter-ux-120fps` | **Style `AudioOnboardingDialog` with `StudioThemeScope` tokens, danger error banner & post-setup hint** (`AudioOnboardingDialog`) | Replace raw Material `AlertDialog`/`DropdownButton`; style `_error` with danger icon/background; add footer note showing where to change audio devices later (*Ajustes → Audio*). |

#### Epic `UX-E04` — Workspaces & Unlockable Docking Layout System
*Modules:* `lib/features/workspaces/presentation/`, `lib/core/docking/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-020** | `P1` | 5 | `agent:clean-architect` | **Eliminate duplicate nested `WorkspaceSwitchBar` & surface `ProductionAcousticLabWorkspaceView` cleanly** (`workspace_switch_bar.dart`, `tuner_screen.dart`, `main_shell_body.dart`) | Remove the 2-level nested Learning/Composition duplication inside Tab 1; give Production Lab a first-class entry under Tools/Pro navigation so users never get lost across duplicate workspaces. |
| **UX-021** | `P1` | 5 | `agent:flutter-ux-120fps` | **Declutter `LearningPracticeWorkspaceView` (924 LOC -> split <= 700): fix `-`/`+` BPM icons, duplicate Mic CTAs & false stage affordances** (`learning_practice_workspace_view.dart`) | Fix identical `uiAddRemove` BPM buttons; unify duplicate Mic buttons into 1 consistent CTA; remove raw `feedbackStyle.name` leak; make 3-stage bar clearly interactive or passive; replace `"Smart Wait"` jargon with `"Espera inteligente (espera tu nota)"`. **Simple:** Note hero + clean Metronome + 3 primary actions. **Advanced:** Full 8-tool chip bar. |
| **UX-022** | `P1` | 5 | `agent:flutter-ux-120fps` | **Fix `ProductionAcousticLabWorkspaceView` (937 LOC -> split <= 700) contrast/overflow bugs & `PolyphonicSynthModal` live sync** (`production_acoustic_lab_workspace_view.dart`, `polyphonic_synth_modal.dart`) | Replace hardcoded `Colors.black` on `accentDanger`; wrap chord header in `Flexible`; disable chord-to-drone/tutor CTAs when no chord is detected; make `PolyphonicSynthModal` notify `TunerViewModel`, play edited synth parameters on audition, and provide Simple sound presets (*Piano, Cuerdas, Órgano, Pad*) before raw ADSR/PWM sliders. |
| **UX-023** | `P2` | 3 | `agent:flutter-ux-120fps` | **Lock `StudioWorkspaceDockingContainer` (792 LOC -> split <= 700) by default in Simple Mode & add `"Desbloquear diseño"` Pro toggle** (`studio_workspace_docking_container.dart`) | **Simple:** Clean preset layouts with Maximize/Restore only (hide persistent 34 px `DISPOSICIÓN DAW` strip and 8-icon card headers). **Advanced:** Unlock drag docking, highlight active layout preset, and honor `panel.isDetachable` / `panel.isClosable`. |
| **UX-024** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix floating-panel gesture hijacking, mid-drag layout jump & 8-icon header clutter in `StudioDockableWindowCard`** (`studio_dockable_window_card.dart`, `studio_dock_drop_zone_target.dart`) | Restrict floating `onPanUpdate` to header bar only (stop stealing slider/scroll gestures); render directional dock drop zones as translucent overlays without reflowing the layout mid-drag; collapse 4 dock arrows + menu into a single `⋮` menu with `>= 36 px` touch targets. |
| **UX-025** | `P3` | 3 | `agent:flutter-ux-120fps` | **Add accessibility, double-click reset & keyboard resize to `StudioSplitterDivider`** (`studio_splitter_divider.dart`) | Increase hit area to `14 px` (visual `4 px`), add `Semantics`, support double-tap reset to 50/50, and allow arrow-key resizing when focused. |

#### Epic `UX-E05` — Drag & Drop, File Explorer & Studio Terminal
*Modules:* `lib/core/drag_drop/presentation/`, `lib/core/file_system/presentation/`, `lib/core/terminal/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-026** | `P1` | 5 | `agent:flutter-ux-120fps` | **Mount `StudioKeyboardDndNavigator` & `StudioDropUndoToastBanner` at app shell root** (`studio_keyboard_dnd_navigator.dart` 986 LOC -> split <= 700, `main_app_shell.dart`) | Wire `Ctrl+Shift+M` keyboard transfer modal and live Undo toast (`Ctrl+Z`/`Ctrl+Y`) so accessibility and DnD undo actually work in production; auto-enable `useLongPress: true` on `StudioDraggableCard` for touch viewports. |
| **UX-027** | `P1` | 3 | `agent:flutter-ux-120fps` | **Upgrade `DesktopFileDropRegion` with clear full-canvas drop overlay, queuing & friendly errors** (`desktop_file_drop_region.dart`) | Show translucent drop banner (`"Suelta audio (WAV/MP3/FLAC) o partitura (MusicXML/MIDI/ABC/PDF) aquí"`) on hover; queue or notify instead of silently dropping files while `_processing == true`; display human-readable error SnackBars. |
| **UX-028** | `P1` | 5 | `agent:media-storage-engineer` | **Create Simple `"Mis Archivos"` view vs. Advanced `StudioVsCodeExplorerWidget` & fix explorer bugs** (`studio_vscode_explorer_widget.dart`, `studio_explorer_action_header.dart`, `studio_folder_tree_tile.dart`, `studio_file_tree_tile.dart`) | **Simple:** Flat categorized list (*Partituras · Grabaciones · Presets*) with 2 buttons (`Importar`, `Nuevo`), hover-only `⋮` menu, no `ZLIB BINARY` footer. **Advanced:** Full recursive tree with fixed distinct icons, right-click parity on folders, and explicit feedback if external import returns empty bytes. |
| **UX-029** | `P2` | 3 | `agent:media-storage-engineer` | **Add inline validation & contrast-safe buttons to File System CRUD modals** (`studio_file_system_node_modals.dart`, `studio_file_system_modals.dart`) | Show clear inline validation messages for empty, duplicate, or invalid file/folder names; replace `Colors.black` with `tokens.textOnAccent`; replace `uiPower` on delete dialog with `uiTrash`. |
| **UX-030** | `P2` | 3 | `agent:flutter-ux-120fps` | **Hide `TunnerOsTerminalDrawer` in Simple Mode & fix horizontal overflow + resizing in Advanced Mode** (`tunner_os_terminal_drawer.dart`) | **Simple:** Hidden behind opt-in `"Herramientas de Desarrollador / CLI"`. **Advanced:** Scrollable header quick-chips (zero overflow `< 560 px`), vertical resize drag handle, `Limpiar` button, and `>= 11 px` typography. |
| **UX-031** | `P3` | 2 | `agent:flutter-ux-120fps` | **Mount `StudioDslTerminalPanelWidget` as Advanced CLI tab & fix error coloring + unsaved overwrite guard** (`studio_dsl_terminal_panel_widget.dart`) | Color output using `result.isSuccess` (not Spanish substring checks); prompt before overwriting unsaved DSL edits when clicking `Quick Jam` or catalog templates. |

#### Epic `UX-E06` — Theme & Visual Customization
*Modules:* `lib/features/customization/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-032** | `P1` | 5 | `agent:flutter-ux-120fps` | **Sync `ThemeCustomizationModal` directly to `StudioThemeScope` & build Simple curated palette picker** (`theme_customization_modal.dart`) | **Simple:** 5 curated palettes (*Studio Dark, OLED, Madera Acústica, Luz de Día, Alto Contraste Solar*) with live visual swatches applying across 100% of shell + modals simultaneously. |
| **UX-033** | `P1` | 2 | `agent:flutter-ux-120fps` | **Move misplaced `"Métrica de Compás"` out of `ThemeCustomizationModal` to Metronome/Score transport** (`theme_customization_modal.dart:641-687`) | Remove musical time-signature chips from visual appearance settings so Theme Settings stays 100% focused on visual styling. |
| **UX-034** | `P1` | 3 | `agent:flutter-ux-120fps` | **Add delete confirmation, semantic icons & scrollable Export JSON dialog to `ThemeCustomizationModal`** (`theme_customization_modal.dart`) | Prompt before `deleteCustomPalette(p.id)`; replace `uiLock`/`uiAddRemove`/`fileExportPdf` with semantic radio/check/share icons; wrap `SelectableText` export preview in `SingleChildScrollView`; raise `8 px` `CUSTOM` badge to `>= 10 px`. |
| **UX-035** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix `ThemeEditorDialog` contrast luminance bug, narrow-screen sizing & swatch accessibility** (`theme_editor_dialog.dart`) | Compute check/button foreground from `_primaryAccent.computeLuminance()` (not `preview.brightness`), show live WCAG contrast check via `StudioThemeVisualAudit`, replace fixed `width: 440` with responsive `ConstrainedBox`, and wrap swatches in `Semantics` + `InkWell` with color names. |
| **UX-036** | `P2` | 3 | `agent:flutter-ux-120fps` | **Move custom color editor & JSON Import/Export behind expandable `"Personalizar y Compartir"` Advanced drawer** (`theme_customization_modal.dart`) | Keeps the default theme sheet clean and scannable while preserving full custom theme authoring & sharing for power users. |

---

### WAVE 1 — Recording, Vocal AutoTune, Core Audio, Channels, Synth & Mixer (`UX-E07` – `UX-E12`)

> [!IMPORTANT]
> **Creator Priority Wave:** Directly solves the exact issues reported during live testing ("when I record I don't know where the recordings are or if they were saved" and "AutoTune has to be easier to use with simple & advanced settings").

#### Epic `UX-E07` — Practice Recorder & Takes Library *(Creator Priority #1)*
*Modules:* `lib/features/practice_recorder/presentation/`, `lib/features/practice_recorder/data/practice_recorder_service.dart`, `lib/app/studio_composition_root.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-037** | `P0` | 5 | `agent:c11-dsp-engineer` | **Fix CRITICAL silent recording failure when `NativeAudioEngine` is active + surface capture errors in UI** (`studio_composition_root.dart:361-364`, `practice_recorder_service.dart:21-25`, `practice_recorder_controller.dart:250-271`) | Allow real microphone WAV recording seamlessly while `NativeAudioEngine` handles playback (capture via dedicated input stream / native capture ring without throwing `StateError`), and expose `lastRecordingError` as a visible dismissible banner with retry / mic permission fix CTA. |
| **UX-038** | `P0` | 5 | `agent:media-storage-engineer` | **Save takes into dedicated `Documentos/Tunner/Grabaciones/` folder & display immediate save confirmation bar with `[Escuchar]` + `[Abrir carpeta]`** (`practice_recorder_controller.dart:200-227,312-346`, `practice_recorder_dock.dart`) | **Simple:** Stopping a recording immediately displays `"Guardada: <nombre>.wav (0:14) · Documentos/Tunner/Grabaciones"` with 1-tap `[Escuchar]` and `[Abrir carpeta]` actions. Takes `< 500 ms` show an explicit warning (`"Grabación muy corta (< 0.5 s) — no se guardó"`) and clean up temp WAVs instead of failing silently. |
| **UX-039** | `P0` | 3 | `agent:flutter-ux-120fps` | **Fix CRITICAL frozen playback scrubber, elapsed time, Play/Pause icon & speed pills in `PracticeRecordingPlayerModal`** (`practice_recording_player_modal.dart:32-55,213-328`) | Subscribe via `context.select` to `isPlayingAudio`, `playbackPosition`, `playbackDuration`, and `playbackSpeed` so playhead, waveform progress, time readout, Play/Pause button, and `0.75x/1.0x/1.25x` pills update live at 60 FPS; surface playback errors instead of swallowing them. |
| **UX-040** | `P1` | 5 | `agent:media-storage-engineer` | **Build in-recorder `"Mis Tomas (N)"` Library drawer with Play, Rename, Export/Share & Copy Path** (`practice_recorder_dock.dart`, `practice_recording_player_modal.dart`, `practice_recorder_controller.dart`) | **Simple:** Visible `"Mis Tomas (N)"` badge right next to Record opens a clean chronological list (newest first — also fix `rack_unit_card_score_tools.dart:140` reading `.last` instead of `.first`), with inline Play, Rename dialog, `"Abrir carpeta"`, and `"Exportar / Compartir WAV"`. |
| **UX-041** | `P1` | 3 | `agent:media-storage-engineer` | **Implement safe Delete with confirmation, disk WAV cleanup & synchronized `_multiTrackSession.takes` removal** (`practice_recorder_controller.dart:426-447`, `practice_recording_player_modal.dart:270-282`) | Replace the ambiguous `uiCloseConfirm` ("X") delete button with a distinct trash icon + confirmation dialog; deleting removes the entry from `_recordingHistory`, removes the matching `PracticeTakeEntity` from `_multiTrackSession`, AND deletes the `.wav` file on disk; remove misleading no-op `"Conservar"` button. |
| **UX-042** | `P1` | 3 | `agent:flutter-ux-120fps` | **Fix `PracticeRecorderDock` `context.select` rebuild storm & simplify Simple Mode bar** (`practice_recorder_dock.dart:85-93`) | Stop selecting fresh `List.unmodifiable(...)` by identity; explicitly select `(isAudioRecording, recordingDuration, activeRecording?.id, recordingHistory.length)`. **Simple:** Show only Record/Stop + live timer/meter + `Escuchar` + `Mis Tomas (N)`. **Advanced:** Reveal quick bridges (`AutoTune`, `A Partitura`, `Comparador Espectral`, `Calibrar Mic`). |
| **UX-043** | `P1` | 5 | `agent:flutter-ux-120fps` | **Wire orphaned Multitrack `setTakeMute` / `setTakeSolo` / `setTakeGain` controls into Advanced `"Estudio Multipista"` tab** (`practice_recorder_controller.dart:540-565`, `practice_recording_player_modal.dart`) | **Advanced:** Expose per-take `Mute`, `Solo`, and `Gain` slider for multi-take practice sessions so users can layer or compare multiple takes effortlessly. |
| **UX-044** | `P2` | 4 | `agent:flutter-ux-120fps` | **Fix `SpectralComparatorModal` empty state (`< 2` takes), stuck `_auditioningTakeId` & tap-to-seek** (`spectral_comparator_modal.dart`, `spectral_comparator_painter.dart`) | Show a friendly empty-state card with `"Grabar segunda toma"` CTA when `takes.length < 2`; reset `_auditioningTakeId` automatically on playback completion; add tap/drag scrubbing on `SpectralComparatorPainter`; show error feedback if `"A Partitura"` returns null. |

#### Epic `UX-E08` — Vocal AutoTune *(Creator Priority #2)*
*Modules:* `lib/features/vocal_autotune/presentation/`, `lib/features/vocal_autotune/domain/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-045** | `P0` | 5 | `agent:acoustics-pitch-scientist` | **Fix CRITICAL silent no-op bug when tapping `"Afinar"` on a take while Live AutoTune switch is OFF** (`vocal_autotune_processor.dart:147-149`, `vocal_pedagogy_controller.dart:259-266`, `vocal_autotune_modal.dart:1045-1061`) | Force `isEnabled: true` inside offline `applyAutoTuneToRecordingTake` regardless of Live switch state; disable button + show progress spinner while Isolate renders; surface real error SnackBar if WAV read/write fails instead of pretending success with untouched raw audio. |
| **UX-046** | `P0` | 5 | `agent:flutter-ux-120fps` | **Redesign `VocalAutoTuneModal` (1,175 LOC -> split <= 700) into 2 clean tabs (`[En Vivo]` \| `[Afinar Toma]`) with Simple Mode default** (`vocal_autotune_modal.dart`) | **Simple:** Top `[En Vivo \| Afinar Toma]` segmented control + 4 plain-Spanish 1-tap style presets (*Natural, Pop, Urbano/Hard, Doblaje*) + clean Key/Scale selector (`Do / C · Mayor / Menor / Cromática`) + single `"Fuerza de corrección"` slider. **Advanced:** Expandable `"Ajustes DSP Pro"` drawer for Retune ms, Intensity %, Dry/Wet Mix, Formant Preservation, all 7 scales, and 12-note pitch-class lock. |
| **UX-047** | `P1` | 3 | `agent:flutter-ux-120fps` | **Fix hardcoded lying `_activePresetId = 'natural'` & preserve `isEnabled` / custom `a4Reference` on preset tap** (`vocal_autotune_modal.dart:39,468-522`) | Derive active preset truthfully from actual `config` values (show `"Personalizado"` when any slider is edited); tapping a preset updates retune/amount/formant without silently flipping Live AutoTune ON or resetting user's custom A4 calibration. |
| **UX-048** | `P1` | 5 | `agent:flutter-ux-120fps` | **Add always-visible Detected Pitch → Corrected Pitch visual meter** (`vocal_autotune_modal.dart:331-434`) | **Simple:** Replace disappearing raw-Hz telemetry card with a clear live card: `Cantado: Re#4 (-28 c) → Corregido: Mi4` + visual cents-pull bar (with honest idle state `"Activa el micrófono y canta"`). **Advanced:** Show `Factor TD-PSOLA` ratio and frequency Hz pair. |
| **UX-049** | `P1` | 3 | `agent:flutter-ux-120fps` | **Fix broken Play/Pause reactivity & per-take `[Original \| Afinada]` A/B audition in `[Afinar Toma]` tab** (`vocal_autotune_modal.dart:74-83,1024`) | Subscribe via `context.select` to `isPlayingAudio` and track `_playingTakeId` per row; fix cramped 3-button horizontal overflow on narrow screens; add clean inline `[Original \| Afinada]` toggle for immediate audible comparison of tuned takes. |
| **UX-050** | `P1` | 3 | `agent:acoustics-pitch-scientist` | **Fix broken A/B Bypass state desync & display honest Live Monitoring + Headphone Safety status** (`vocal_autotune_modal.dart:38,160`, `vocal_pedagogy_controller.dart:49,476`) | Sync A/B bypass state directly with `config.leadVocalMix` (persisting across modal reopen); show only when AutoTune is active; surface `getLiveMonitoringSafetyWarning()` & headphone icon clearly, and distinguish live visual pitch guidance vs. real-time audio bus shifting. |
| **UX-051** | `P2` | 3 | `agent:flutter-ux-120fps` | **Add 1-tap `"Usar tonalidad de la canción"` / Auto-Detect Key & unify Solfège/International labels** (`vocal_autotune_modal.dart:569-720`) | Respect global notation style cleanly; allow 1-tap key sync from active `SongPackage` or detected pitch center so singers don't have to guess scales. |
| **UX-052** | `P2` | 2 | `agent:flutter-ux-120fps` | **Guard `"Alinear Partitura (Melodyne Snap)"` when no score is loaded & move into Advanced tab** (`vocal_autotune_modal.dart:1138-1158`) | Disable button with tooltip when active score has 0 notes instead of displaying a fake success SnackBar; keep it cleanly inside Advanced Mode. |

#### Epic `UX-E09` — Core Audio Hardware Matrix & Master Console
*Modules:* `lib/core/audio/presentation/`, `lib/core/audio/infrastructure/studio_audio_device_matrix_service.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-053** | `P0` | 5 | `agent:c11-dsp-engineer` | **Fix CRITICAL frozen Master VU meter & Compressor GR meter via `masterMeterStream`** (`master_strip_panel.dart:27,67`, `mastering_chain_panel.dart:23`, `studio_audio_device_matrix_service.dart:671-677`) | Wrap VU & Gain-Reduction meters in `StreamBuilder<StudioStereoLevelMeterData>(stream: matrixService.masterMeterStream)` and render true L & R peak/RMS dB values at 60 FPS without triggering full console rebuilds. |
| **UX-054** | `P0` | 5 | `agent:media-storage-engineer` | **Fix broken relative `REC MASTER` path (`recordings/master_mix_<ms>.wav`) & add save confirmation + `"Abrir carpeta"`** (`master_strip_panel.dart:247-255`) | Resolve absolute path inside `Documentos/Tunner/Grabaciones/Master/master_mix_<timestamp>.wav` via `IPlatformFileGateway`, create directory if missing, await errors with visible feedback, and show saved path + `[Abrir carpeta]` on stop. |
| **UX-055** | `P1` | 5 | `agent:flutter-ux-120fps` | **Build Simple `"Audio y Dispositivos"` view vs. Advanced 3-Tab Pro Console (`Hardware & Reloj · Master DSP · Matriz de Buses`)** (`studio_master_hardware_console_widget.dart`, `hardware_endpoints_panel.dart`, `studio_master_meter_mini_pill_widget.dart`) | **Simple:** Mic dropdown + live signal LED + `[Actualizar]`, Output dropdown + **`[Probar Sonido]`**, Master Volume + Mute, and friendly 3-step Latency selector (*Baja / Equilibrada / Estable*). **Advanced:** Tabbed Pro Console with responsive narrow-width stacking; hide raw `smp/ms` in mini-pill unless hovered or in Pro mode. |
| **UX-056** | `P1` | 5 | `agent:c11-dsp-engineer` | **Expose Sample Rate (`44.1/48/96 kHz`), CUE Headphone Output Device, Device Status & Error Handling in `HardwareEndpointsPanel`** (`hardware_endpoints_panel.dart:100,148`) | Await `selectInputDevice`/`selectOutputDevice` with visible error banners; add connected/disconnected status pills, `[Actualizar]` rescan button, `setSampleRate()` selector, and `selectCueOutputDevice()` so the `CUE` bus can actually be routed to headphones. |
| **UX-057** | `P1` | 3 | `agent:c11-dsp-engineer` | **Fix un-toggleable `_PracticeBinauralPannerControl`, Limiter slider disk-thrash bug & duplicate channel routing** (`audio_hyper_personalization_panel.dart:78,150-231,283-362,426-456`) | Add real `Switch` to toggle Binaural Panner; call `setMasterLimiter(...)` instead of `restoreMatrix(updated)` on every slider tick; await `applyAudioProfilePreset` + highlight active preset + wire `rollbackAudioProfilePreset()` Undo button; remove redundant `.take(3)` routing section duplicating `MatrixRoutingPanel`. |
| **UX-058** | `P2` | 3 | `agent:flutter-ux-120fps` | **Purge leaked Jira/Phase/C11 dev jargon & tokenize `GainRampControl`** (`audio_hyper_personalization_panel.dart:46`, `mastering_chain_panel.dart:80,169`, `audio_period_status_formatter.dart:14-21`, `gain_ramp_control.dart:56,75`) | Remove `(AUDIO-US-5.2)`, `(FASE 4)`, `'PERIODO CALLBACK C11 CONFIGURADO'`, `'TRANSDUCTORES FÍSICOS'`; replace with clear musical Spanish copy and apply `StudioDesignTokens` to `GainRampControl`. |
| **UX-059** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix `MasterClockPanel` identical `-`/`+` BPM icons & responsive stacking** (`master_clock_panel.dart:142-167`, `studio_master_hardware_console_widget.dart:102-122`) | Replace identical `uiAddRemove` icons with `uiMinus`/`uiPlus` + tooltips; stack `HardwareEndpointsPanel` above `MasterClockPanel` on viewports `< 760 px`. |

#### Epic `UX-E10` — Modular Channels & Patchbay Routing
*Modules:* `lib/core/channels/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-060** | `P0` | 5 | `agent:modular-synth-engineer` | **Fix broken `"Cancelar"` contract & make `StudioRenameChannelModal` a reactive `Inspector de Canal`** (`studio_channel_modals.dart:391-669`) | Subscribe via `StudioListenableBuilder` to `routingService`; rename title to `Inspector de Canal` with explicit `"Cerrar"` (no fake `"Cancelar"` that leaves mutated gain/mute/plugs applied); make name editing an explicit inline toggle without `autofocus: true` hijacking the keyboard. |
| **UX-061** | `P1` | 3 | `agent:flutter-ux-120fps` | **Hide `StudioChannelPatchbayBarWidget` & `StudioModularPlugWidget` jacks in Simple Mode behind `"Enrutamiento: Automático"` chip** (`studio_channel_patchbay_bar_widget.dart`, `studio_modular_plug_widget.dart`) | **Simple:** Auto-route standard channels silently with zero patchbay clutter; show 1-line status chip only if custom routing exists. **Advanced:** Full patchbay bar & modular plugs visible. |
| **UX-062** | `P1` | 5 | `agent:modular-synth-engineer` | **Add channel-delete confirmation, empty-name validation & auto-connect on `"Crear Canal"`** (`studio_channel_modals.dart:54-65`, `studio_channel_patchbay_bar_widget.dart:343-356`, `studio_modular_plug_widget.dart:231,389-413`) | Require confirmation showing affected plug count before deleting custom channels; validate empty/duplicate names inline; hide `"Desconectar Plug"` when already disconnected; auto-connect a newly created channel when invoked from a plug menu. |
| **UX-063** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix wrong channel/plug icons, micro `18x18` touch targets & `7.5 px` text** (`studio_channel_patchbay_bar_widget.dart:223,303,329`, `studio_modular_plug_widget.dart`) | Replace tuning fork / mic-off / score-editor icons with semantic cable-plug & speaker-mute icons; raise hit targets to `>= 36 px` and text to `>= 10.5 px`; add plain tooltip explaining Camelot key badges (`8B = Do Mayor`). |
| **UX-064** | `P2` | 3 | `agent:clean-architect` | **Clarify & bridge Modular Channel Patchbay with `MatrixRoutingPanel` (`Audio → Matriz de Buses`)** (`studio_channel_patchbay_bar_widget.dart`, `matrix_routing_panel.dart`) | Provide a clean 1-tap `"Ver Matriz de Salidas"` link and consistent naming (`Bus Maestro / CUE / Silencio`) across both views. |

#### Epic `UX-E11` — Audio Synthesizer, SoundFont Selector & Stems Export
*Modules:* `lib/features/audio_synthesizer/presentation/`, `lib/features/score_editor/presentation/score_editor_controller.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-065** | `P0` | 5 | `agent:modular-synth-engineer` | **Fix CRITICAL vertical overflow crash on 128-preset `.sf2` banks + add search & active-bank banner in `InstrumentSoundFontSelectorModal`** (`instrument_soundfont_selector_modal.dart:189,309-312`) | Replace non-scrollable `Column` + `NeverScrollableScrollPhysics` with bounded scrollable `ListView.builder`, add search/family filter, and display a persistent active `.sf2` bank badge with confirmed `"Restablecer banco por defecto"`. |
| **UX-066** | `P1` | 3 | `agent:flutter-ux-120fps` | **Fix light-theme contrast, wrong guitar/lock/power icons & engine jargon in `InstrumentSoundFontSelectorModal`** (`instrument_soundfont_selector_modal.dart:76-78,201-443`) | Replace all hardcoded `Colors.white*`/`Colors.amberAccent`/`Colors.black` with `StudioThemeScope` tokens; fix Steel/Electric Guitar icons (`moduleDjConsole`/`uiAutomations`) and selected/reset icons; remove `"Motor SF2 Wavetable en Pure Dart"` & `"Gateway de archivos no inyectado"` jargon. |
| **UX-067** | `P1` | 3 | `agent:modular-synth-engineer` | **Offload `_previewNote` synthesis off the UI thread & show honest audio-unavailable feedback** (`instrument_soundfont_selector_modal.dart:86-105`) | Synthesize preview WAV asynchronously without janking animations; show warning instead of silently flashing amber when `wavBytes.isEmpty` or audio callback is unavailable. |
| **UX-068** | `P1` | 5 | `agent:media-storage-engineer` | **Expose real saved folder path + `[Abrir carpeta]` / `[Compartir]` & guard 0-file export in `AudioMidiExportModal`** (`audio_midi_export_modal.dart:440-549`, `score_editor_controller.dart:558-562`) | Return and display actual saved directory path from `exportStemsAndMidi()` (stop discarding `List<String>` paths), add `[Abrir carpeta]` & `[Copiar ruta]` buttons, disable CTA when all format switches are OFF, and fix `Colors.black` contrast. |
| **UX-069** | `P2` | 4 | `agent:flutter-ux-120fps` | **Add Simple/Advanced split to `InstrumentSoundFontSelectorModal` (Family Picker vs. Custom `.sf2` Bank Loader)** (`instrument_soundfont_selector_modal.dart`) | **Simple:** Curated instrument family picker (*Piano, Guitarra, Cuerdas, Bajo, Vientos*) with 1-tap note preview strip. **Advanced:** External `.sf2` loader, GM Bank/Program badges, and 128-preset browser. |
| **UX-070** | `P2` | 3 | `agent:flutter-ux-120fps` | **Add Simple/Advanced split & real per-track stem toggles to `AudioMidiExportModal`** (`audio_midi_export_modal.dart:51-53,315`) | **Simple:** 3 one-tap export cards (*Audio Completo WAV · Pistas Separadas · Partitura MIDI*). **Advanced:** Sample rate (`44.1/48 kHz`), individual editable toggles for `Melodía`, `Acompañamiento`, `Metrónomo`, `Toma Grabada`, and MIDI PPQN details. |

#### Epic `UX-E12` — Unified Stem Mixer
*Modules:* `lib/features/mixer/presentation/` *(new)*, replacing `lib/features/tuner/presentation/modals/tuner_mixer_modal.dart` & `lib/features/tuner/presentation/stem_mixer_modal.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-071** | `P0` | 5 | `agent:clean-architect` | **Consolidate duplicated `TunerMixerModal` & `StemMixerModal` into one reactive `StudioStemMixerModal` under `lib/features/mixer/presentation/`** (`tuner_mixer_modal.dart`, `stem_mixer_modal.dart`, `tuner_screen.dart:64`, `main_shell_body.dart:170`, `rack_unit_card_live_panels.dart:268`) | Replace `StatefulBuilder` with `ListenableBuilder(listenable: viewModel)` so external changes (Minus-One, MCP, shortcuts) update live; wrap track list in `SingleChildScrollView` so >5 stems never overflow; use `StudioThemeScope` tokens exclusively and delete duplicate modal. |
| **UX-072** | `P1` | 3 | `agent:flutter-ux-120fps` | **Add accessible `>= 40 px` Mute/Solo controls, `"Solo Activo [Quitar Todos]"` banner & Minus-One notice** (`StudioStemMixerModal`) | Replace cramped `22x20 px` raw `GestureDetector`s with accessible icon/pill buttons with tooltips; display an unmistakable `"Solo activo"` banner when tracks are implicitly muted and a clear notice when Minus-One mutes the user's part. |
| **UX-073** | `P1` | 3 | `agent:flutter-ux-120fps` | **Wire `"Restablecer Mezcla"` (`MixerConsoleEntity.resetAll()`) & Simple Mode slim layout** (`StudioStemMixerModal`) | **Simple:** Scrollable track list with clear Volume slider (`0–100%`), Mute button, and 1-tap `"Restablecer Mezcla"` button. |
| **UX-074** | `P1` | 5 | `agent:flutter-ux-120fps` | **Wire Stereo Pan (`L — C — R`) slider (`copyWithTrackPan`) & Master Output Meter into Advanced `"Mezcla Pro"` mode** (`StudioStemMixerModal`, `mixer_track_entity.dart`) | **Advanced:** Expose per-track Pan slider (`-1.0` to `+1.0` with double-tap center reset), MIDI channel/percussion badge, Solo buttons, and live Master L/R output meter. |
| **UX-075** | `P2` | 4 | `agent:c11-dsp-engineer` | **Wire `"Exportar Mezcla Estéreo (WAV)"` to `MixerAudioRenderer` with saved path & `"Abrir carpeta"`** (`StudioStemMixerModal`, `lib/features/mixer/domain/mixer_audio_renderer.dart`) | Brings `MixerAudioRenderer` out of headless-MCP-only status so users can bounce their custom stem mix + pan directly from the Mixer UI with visible save confirmation. |
| **UX-076** | `P2` | 2 | `agent:qa-ci-security-lead` | **Widget & regression tests for unified `StudioStemMixerModal` (Simple/Pro toggle, >8 stems scroll, live reactivity, Pan & Reset)** (`test/features/mixer/`) | Verify zero overflow with 12 stems, reactive updates on external `viewModel` mutation, and Pan/Solo/Reset round-trips. |

---

### WAVE 2 — Chromatic Tuner, Metronome, Drone & Acoustic Analysis (`UX-E13` – `UX-E18`)

#### Epic `UX-E13` — Chromatic & Pro Tuner
*Modules:* `lib/features/tuner/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-077** | `P0` | 5 | `agent:flutter-ux-120fps` | **Eliminate duplicated readout & reconcile mismatched in-tune thresholds across `EssentialTunerPanel` and `StrobeTunerWidget`** (`essential_tuner_panel.dart:47`, `strobe_tuner_widget.dart:486`) | **Simple:** Single unified hero tuner card (no stacked duplicate note/Hz/cents or double `"ESCUCHAR A4"`/`"Tono La4"` buttons); derive green/yellow/red thresholds from one single `centsTolerance` domain rule across all painters. |
| **UX-078** | `P1` | 5 | `agent:flutter-ux-120fps` | **Trim `TunerScreen` Simple AppBar to 3 items & decongest `_buildProActions` (22 icons -> grouped menu)** (`tuner_screen.dart` 1,412 LOC -> split <= 700) | **Simple:** Only Instrument/Tuning pill, Gear icon, and `Simple \| Pro` toggle (removing the 11-icon scrolling essential bar). **Advanced:** Consolidate duplicate AppBar + Quick Tools + Readout Bar icons into clean categorized menus; eliminate double mic-icon ambiguity. |
| **UX-079** | `P1` | 4 | `agent:acoustics-pitch-scientist` | **Add live mic level indicator, distinct `"Mic apagado / Señal muy baja / Permiso denegado"` states & active `A4 Tone` visual feedback** (`essential_tuner_panel.dart`, `tuner_screen.dart`) | Distinguish mic-OFF vs. mic-ON-below-gate (`"Muy bajo — toca más fuerte"` with live micro-VU bar) vs. permission error (`lastCaptureErrorMessage` + direct fix button); visibly highlight `"Tono La4"` while `isDiapasonPlaying == true`. |
| **UX-080** | `P1` | 4 | `agent:flutter-ux-120fps` | **Promote 1-tap Open-String Reference Buttons onto Simple Tuner when a stringed instrument is selected** (`essential_tuner_panel.dart`, `modals/instrument_tuning_dialog.dart`, `modals/tuner_instrument_modal.dart`) | Surface clickable string pills (e.g., `E2 · A2 · D3 · G3 · B3 · E4` for Guitar, `G3 · D4 · A4 · E5` for Violin) directly below the tuner gauge; upgrade `TunerInstrumentModal` from `StatefulBuilder` to `ListenableBuilder`. |
| **UX-081** | `P1` | 4 | `agent:acoustics-pitch-scientist` | **Fix `MicrophoneCalibrationModal` dBFS gate marker math, missing Mic toggle & silent calibration result + Simple room presets** (`microphone_calibration_modal.dart:202-208`, `advanced_microphone_controls.dart`) | Fix linear-on-logarithmic bar mapping & hardcoded `250 px` width; add inline Start/Stop Mic button + error banner + post-calibration pass/fail summary. **Simple:** 4 plain-Spanish room cards (*Principiante, Ensayo, Sala ruidosa, Estudio silencioso*) + 1-tap `Calibrar ruido`. **Advanced:** MPM clarity, Tone Lock, confirmation frames, DC-blocker, gain. |
| **UX-082** | `P2` | 3 | `agent:acoustics-pitch-scientist` | **Fix `ConcertPitchSelectorModal` diapason tone leak on dismiss & `TemperamentSelectorModal` 12-EDO root confusion** (`concert_pitch_selector_modal.dart:363`, `temperament_selector_modal.dart`) | Stop reference tone automatically in `dispose()` when dismissed via `X` or swipe; hide irrelevant 12-note root selector when `12-EDO` is chosen, add 1-tap `"Restablecer 12-EDO"`, and expose `anchorA4` in Advanced Mode. |
| **UX-083** | `P2` | 3 | `agent:flutter-ux-120fps` | **Wire orphaned `InteractiveFretboardWidget`, `VocalVibratoPracticeCard` & `MicrotonalScaleModal` into Pro Tuner mode** (`widgets/interactive_fretboard_widget.dart`, `widgets/vocal_vibrato_practice_card.dart`, `modals/microtonal_scale_modal.dart`, `widgets/pitch_contour_blob_strip_widget.dart`) | Make `PitchContourBlobStripWidget` + `PitchHistoryGraph` opt-in toggles in Pro Mode, and expose the 3 orphaned tuner widgets cleanly under Pro Tuner visualizers / microtonal settings. |

#### Epic `UX-E14` — Metronome & Tap Tempo
*Modules:* `lib/features/metronome/presentation/`, `lib/features/workspaces/presentation/learning_practice_workspace_view.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-084** | `P1` | 5 | `agent:flutter-ux-120fps` | **Create dedicated `MetronomeControlModal` reachable from Simple Mode with Play/Stop, Beat LEDs & BPM presets** (`lib/features/metronome/presentation/metronome_control_modal.dart`, `tuner_screen.dart`) | **Simple:** Large BPM readout + Italian tempo name, distinct `−`/`+` buttons + BPM slider, 1-tap `Iniciar/Detener` with visual pulse LEDs, quick Time Signature chips (`2/4, 3/4, 4/4, 6/8`), and quick presets (`60 · 80 · 100 · 120 BPM`). |
| **UX-085** | `P1` | 3 | `agent:flutter-ux-120fps` | **Upgrade `TapTempoModal` with Start/Stop metronome, audible tap click, fine nudge (`-1/+1`, `-5/+5`) & on-screen shortcut hints** (`tap_tempo_modal.dart:120-128`) | Add immediate audible tick on tap, Start/Stop button right inside modal, plain-Spanish header (moving `"Jitter Métrico ±ms"` to Advanced), and visible hints for `T`, `Space`, `Enter`, `Esc`. |
| **UX-086** | `P1` | 4 | `agent:flutter-ux-120fps` | **Expose Subdivisions, Beat Accents, Click Volume & Count-In in Metronome Advanced drawer** (`metronome_control_modal.dart`, `tuner_metronome_practice_controller.dart`) | **Advanced:** Expose eighth/triplet/sixteenth subdivisions, tappable per-beat accent pattern, custom/odd meters (`5/4, 7/8, 12/8`), direct click volume slider (not buried in Mixer), and count-in bars. |
| **UX-087** | `P1` | 3 | `agent:flutter-ux-120fps` | **Wire Progressive BPM Ramp (`startProgressiveBpmRamp`) & Slow Practice (`toggleSlowPractice`) into Metronome Advanced drawer** (`metronome_control_modal.dart`, `tuner_metronome_practice_controller.dart`) | Give musicians clear visual setup for automatic tempo escalation (`e.g. 60 → 120 BPM, +4 BPM cada 4 compases`) and Slow Practice mastery mode. |
| **UX-088** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix inline BPM `−`/`+` icons in `LearningPracticeWorkspaceView` & add visible audio-drop BPM sync hint** (`learning_practice_workspace_view.dart:580-597`, `tap_tempo_modal.dart`) | Replace duplicate `uiAddRemove` icons with `uiMinus`/`uiPlus` + tooltips; add explicit drop hint for `_handleAudioBpmDrop` + half-time sync in Advanced Mode. |

#### Epic `UX-E15` — Harmonic Drone
*Modules:* `lib/features/drone/presentation/harmonic_drone_modal.dart`, `lib/features/drone/domain/drone_timbre.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-089** | `P1` | 3 | `agent:flutter-ux-120fps` | **Pin Play/Stop transport + active Note/Hz + Volume slider at top of `HarmonicDroneModal`** (`harmonic_drone_modal.dart:216`) | Transport never scrolls off-screen; include a brief audible preview pulse when switching root/timbre while stopped, plus a clear error banner if `startDroneLoop` fails. |
| **UX-090** | `P1` | 3 | `agent:acoustics-pitch-scientist` | **Add 1-tap Musical Drone Presets & `"Igualar a mi nota actual"` + sensible `Oct 2–5` default stepper** (`harmonic_drone_modal.dart`) | **Simple:** Quick presets (`A4 440`, `Cello C-G`, `Violín G-D`, `Guitarra E-B`, `Igualar nota`), 12-note root grid, `Oct 2–5` stepper, 1-tap `Añadir 5ª`, and compact 4-chip timbre selector (*Seno, Flauta, Cello, Órgano*). |
| **UX-091** | `P2` | 3 | `agent:flutter-ux-120fps` | **Disable `Balance Armónico` when layers are OFF & show active `A4 / Temperamento` badge in Advanced Mode** (`harmonic_drone_modal.dart:50-55,585-607`) | **Advanced:** Full `Oct 0–8` range, independent `5ª` + `Octava superior` switches, contextual `Balance Armónico` slider (disabled with hint when both layers are OFF), visible `A4` & `Temperament` badge (`3:2 Puro` vs `12-EDO`) with jump-to-edit. |
| **UX-092** | `P2` | 3 | `agent:acoustics-pitch-scientist` | **Add gentle headphone/bleed notice when Drone & Mic Tuner run simultaneously** (`harmonic_drone_modal.dart`) | Warn users softly (`"Usa auriculares para que el dron no interfiera con el afinador"`) when mic capture is active alongside drone playback. |
| **UX-093** | `P3` | 3 | `agent:flutter-ux-120fps` | **Fix Spanish copy typos (`intonación`, `Calida`, `Organo`, `clinica`) & checkmark icon** (`harmonic_drone_modal.dart:139,542`, `drone_timbre.dart`) | Correct spelling/accents across UI and domain labels; replace `uiCloseConfirm` checkmark with `uiCheck`. |

#### Epic `UX-E16` — Acoustic Lab & Harmonic Spectrogram
*Modules:* `lib/features/acoustic_lab/presentation/harmonic_spectrogram_modal.dart`, `lib/features/workspaces/presentation/production_acoustic_lab_workspace_view.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-094** | `P1` | 3 | `agent:flutter-ux-120fps` | **Add inline `Iniciar / Detener Micrófono` button, mic status & `lastCaptureErrorMessage` banner to `HarmonicSpectrogramModal`** (`harmonic_spectrogram_modal.dart`) | Eliminate the dead-end `"Esperando señal acústica..."` screen when opened with mic OFF; distinguish mic-off vs. permission denied vs. below noise gate. |
| **UX-095** | `P1` | 3 | `agent:acoustics-pitch-scientist` | **Fix misleading `0 Hz / 0.0%` idle metrics & render unused `HarmonicBarEntity.intervalLabel`s** (`harmonic_spectrogram_modal.dart:222`) | Display `--` instead of `0 Hz` / `0.0%` when `!hasSignal`; display musical partial labels (`Fund., 8va, 5ta, 2da 8va, 3ra M...`) cleanly beneath bars. |
| **UX-096** | `P1` | 4 | `agent:flutter-ux-120fps` | **Build Simple `"Carácter del Timbre"` view with Brightness meter & `Congelar (Freeze)` snapshot button** (`harmonic_spectrogram_modal.dart`) | **Simple:** Plain-language Brightness bar (*Cálido · Equilibrado · Brillante*), 8 interval-labeled harmonic bars, timbre classification badge, and 1-tap `Congelar` button to inspect a sustained note. |
| **UX-097** | `P2` | 3 | `agent:acoustics-pitch-scientist` | **Build Advanced `"Análisis Espectral Pro"` drawer (dB vs % scale, Centroid Hz, THD %, Reference Tone & Spectral Comparator bridge)** (`harmonic_spectrogram_modal.dart`) | **Advanced:** Toggle `% of H1` vs. `dB`, show exact per-partial Hz, Spectral Centroid Hz, THD % with plain-language tooltips, reference tone trigger, and link to `SpectralComparatorModal`. |
| **UX-098** | `P2` | 3 | `agent:flutter-ux-120fps` | **Align `ProductionAcousticLabWorkspaceView` card copy honestly with actual 8-partial analyzer** (`production_acoustic_lab_workspace_view.dart:422-430`) | Update copy so it accurately describes the 8-harmonic live spectrum & timbre analyzer instead of promising an unimplemented waterfall/formant plot. |

#### Epic `UX-E17` — Polyphonic Chord Analyzer
*Modules:* `lib/features/chord_analyzer/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-099** | `P1` | 4 | `agent:flutter-ux-120fps` | **Replace two-switch silent failure trap with a single unified `"Escuchar Acordes"` toggle + error banner** (`chord_analyzer_modal.dart:408`) | Clicking `"Escuchar Acordes"` arms both microphone capture and chord recognition together; never display `'Escuchando en vivo...'` when mic is OFF; display `lastCaptureErrorMessage` with direct recovery CTA. |
| **UX-100** | `P1` | 4 | `agent:flutter-ux-120fps` | **Build Simple Hero Chord view vs. Advanced tabbed Voicing / Chroma Radar / Live Harmonics** (`chord_analyzer_modal.dart`, `multi_tone_voicing_widget.dart`, `chord_radar_widget.dart`, `chord_history_section.dart`) | **Simple:** Large Chord Symbol + full Spanish name + constituent notes + confidence badge + compact `Progresión reciente` strip. **Advanced:** Tabbed `Voces (MultiTone)` · `Radar Cromático` · `Armónicos H1–H8` instead of stacking 4 giant cards + 5th nested modal. |
| **UX-101** | `P1` | 4 | `agent:acoustics-pitch-scientist` | **Fix hardcoded green `'SIGNALBUS: PUERTO POLIFÓNICO CONECTADO'` & silent fallback to `La` (root 9) + audio drop errors** (`polyphonic_live_voicing_widget.dart:257`, `chord_analyzer_modal.dart:88-97,572,641-646`) | Reflect real mic/recognition status on `PolyphonicLiveVoicingWidget`; disable `"Fijar Dron"` / `"Tutor Armónico"` until a chord is actually detected; return error on invalid dropped audio; propagate silence (`0.0 Hz`) cleanly when bridging to `HarmonicTutorModal`. |
| **UX-102** | `P2` | 4 | `agent:flutter-ux-120fps` | **Consolidate `PolyphonicLiveVoicingModal` (which lacks close/mic controls) into in-place Advanced tab** (`polyphonic_live_voicing_widget.dart`, `chord_analyzer_modal.dart`) | Remove the unlabeled header icon launching a dead-end nested modal; keep H1–H8 harmonics seamlessly accessible inside the unified Advanced tabs. |
| **UX-103** | `P2` | 3 | `agent:flutter-ux-120fps` | **Unify Spanish/International note naming across `ChordAnalyzerModal`, `ChordRadarWidget` & `MultiToneVoicingWidget`** (`chord_analyzer_modal.dart`, `chord_radar_widget.dart`, `multi_tone_voicing_widget.dart`) | Respect one consistent notation setting (no mixing `Do, Re#` in one widget and `C, D#` in the radar right below) and replace `'Chroma Vectors & Pitch Class Profile'` with clear Spanish copy. |

#### Epic `UX-E18` — Harmonic Tutor (Just Intonation)
*Modules:* `lib/features/harmonic_tutor/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-104** | `P0` | 4 | `agent:acoustics-pitch-scientist` | **Fix CRITICAL false-positive green `'Consonancia Pura (Lock)'` & `'Microfono activo: 261.63 Hz'` during silence/idle** (`harmonic_tutor_modal.dart:263-268,831`) | Remove the fallback that evaluates `rootFrequency` against itself when `session.activeAnalysis == null`; render a clear neutral idle state (`"Esperando tu nota..."`) until real pitched audio arrives. |
| **UX-105** | `P1` | 4 | `agent:flutter-ux-120fps` | **Move Mic + Guide Drone + Drone Volume Slider to a pinned top bar with capture error banner** (`harmonic_tutor_modal.dart:803-877`, `harmonic_tutor_view_model.dart:134`) | Users never have to scroll to the bottom of a 90%-height modal to turn on the mic; replace hardcoded `0.40` drone gain with an interactive volume slider; stop unexpected auto-start of drone when toggling comparison view (`_toggle12TetComparison:216`). |
| **UX-106** | `P1` | 4 | `agent:pedagogy-musicologist` | **Build Simple Guided Practice view (plain-language tuning cues + 2-step Chord/Interval setup)** (`harmonic_tutor_modal.dart` 1,036 LOC -> split <= 700, `harmonic_beat_gauge.dart`) | **Simple:** Root + Chord preset (*Mayor · Menor · 7ª · Quinta*) + Target Interval (*Toca la 3ª / 5ª*) + `HarmonicBeatGauge` + plain coaching cue (`"Baja un poco hasta que desaparezca la vibración"`). |
| **UX-107** | `P1` | 3 | `agent:acoustics-pitch-scientist` | **Respect global `TunerViewModel.referencePitch` (remove hardcoded 440 Hz `_standardRoots`) & add Octave Selector** (`harmonic_tutor_modal.dart:75-88`) | Compute root frequencies dynamically from active `referencePitch` (e.g. 415/432/440/442 Hz) and eliminate the abrupt octave jump between `Fa#4` and `Sol3` by adding an explicit octave selector. |
| **UX-108** | `P2` | 3 | `agent:pedagogy-musicologist` | **Place `Comparar 12-TET vs. JI`, Integer Ratios (`5/4, 7/4`) & Physics Breakdown inside Advanced drawer** (`harmonic_tutor_modal.dart`) | **Advanced:** Full `12-TET vs JI` Hz/cents/beat-rate comparison, forced `HarmonicRole` chips, `p/q` ratios, and score/song progression drop zone. |

---

### WAVE 3 — DJ Performance & Media Vault Multi-Track Studio (`UX-E19` – `UX-E20`)

#### Epic `UX-E19` — DJ Console Pro
*Modules:* `lib/features/dj_console/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-109** | `P0` | 8 | `agent:dj-audio-specialist` | **Unify split-brain `DjStudioWorkstationView` & `DjConsoleModal` into one shared workspace with clean `Simple \| Pro` mode** (`dj_studio_workstation_view.dart`, `dj_console_modal.dart`, `dj_pro_workstation_panel.dart`, `dj_workstation_master_header.dart`) | **Simple ("Mezcla 2 Decks"):** Minimal top bar (`Simple \| Pro`, `REC`, `Bóveda`, `? Atajos`), dual RGB waveforms with click-to-seek, Decks A & B (Track + BPM + `Cargar pista` + Jog + Pitch + `CUE`/`PLAY` + 4 Hot Cues), Center Mixer (3-band EQ, Filter, vertical faders + VU, Master, Crossfader). **Advanced ("Pro Performance"):** Tabbed Performance Dock (*Stems · Loops & Grid · FX & Key · Sampler & Automix*), 4-way layout switcher, Patchbay, Trim, EQ Kill, Split-Cue, Beat FX, Loop Roll, Beat Jump, Key Lock/Sync, History, and Hardware Emulation. |
| **UX-110** | `P0` | 5 | `agent:dj-audio-specialist` | **Wire live Stems DSP (`syncDeckEffects`) & add per-stem gain sliders in Pro Stems tab** (`dj_vm_hardware_input_controller.dart:92-105`, `dj_workstation_mixer_stems.dart`, `dj_pro_workstation_panel.dart`) | Call `ctx.syncDeckEffects(deckId)` on `toggleStem`, `setStemGain`, and `applyStemPreset` so Stems immediately audibly isolate Vocals/Drums/Bass/Other during live playback; surface per-stem gain sliders cleanly in the Pro Stems tab. |
| **UX-111** | `P1` | 5 | `agent:dj-audio-specialist` | **Fix silent DJ recording on file-backed local tracks, unify auto-save behavior & show full saved path + `[Abrir carpeta]`** (`dj_session_recorder_controls.dart`, `dj_vm_ticker_telemetry_controller.dart`, `dj_vm_track_loader_controller.dart:441-446`, `dj_track_history_dialog.dart`) | Capture live native master bus output (or warn explicitly before recording if a deck cannot be tapped) so recording local MP3/WAV tracks never silently outputs empty audio; save mixes to `~/Documents/TunnerProjects/recordings/` with optional filename, real OS path in SnackBar, `[Abrir carpeta]`, and show filename on `DjTrackHistoryDialog` export. |
| **UX-112** | `P1` | 4 | `agent:flutter-ux-120fps` | **Fix duplicate `-`/`+` Pitch/Volume icons, remove redundant deck volume slider & add Master/Synced phase badges** (`dj_workstation_deck_panel.dart:514-638`, `dj_console_modal_decks.dart:304-332`, `dj_parallel_waveform_painter.dart`) | Replace duplicate `audioVolumeOn`/`uiAddRemove` icons with `uiMinus`/`uiPlus`; remove the horizontal volume slider duplicating `StudioTactileVerticalFader`; display explicit `MASTER` / `SYNCED` deck badges and tooltips on `SYNC`, `SLIP`, and `QUANTIZE`. |
| **UX-113** | `P1` | 4 | `agent:dj-audio-specialist` | **Improve Deck Loading, Drag-and-Drop affordances & `DjTrackLoaderContent` preview/loading UX** (`dj_workstation_deck_panel.dart`, `dj_track_loader_content.dart`, `dj_workstation_drop_handler.dart`) | Show explicit empty/demo deck badges and visible `"Arrastra una pista aquí"` idle drop hints; add active-preview highlight + Stop button (and opt-in hover preview) + analysis loading spinner in `DjTrackLoaderContent`; hide hardcoded quick-load chips & raw manual path input in Simple Mode. |
| **UX-114** | `P1` | 4 | `agent:flutter-ux-120fps` | **Upgrade `DjZoomableWaveform` (click-to-seek + hot-cue markers) & display custom Hot Cue labels directly on `DjHotCuePadGrid`** (`dj_zoomable_waveform.dart`, `dj_hot_cue_pad_grid.dart`, `dj_hot_cue_style_dialog.dart`) | Enable direct tap/drag seeking and color-coded cue flags on `DjZoomableWaveform` (moving zoom slider to Pro); render user labels from `DjHotCueStyleDialog` right on pad buttons + show clear subtle hint for right-click edit / clear gesture. |
| **UX-115** | `P2` | 5 | `agent:dj-audio-specialist` | **Build Unified `"Controladores y Atajos"` Modal (Keymap Visualizer + Editor + Real MIDI Learn + opt-in Gamepad test)** (`dj_midi_controller_modal.dart`, `dj_keymap_editor_modal.dart`, `dj_interactive_keymap_visualizer_modal.dart`, `dj_console_modal.dart`, `studio_composition_root.dart`) | Make MIDI & Keymap reachable directly from the unified DJ header; fix responsive overflow of 960 px visualizer; format key badges cleanly (`Q` instead of `TECLA [Key Q]`); support connecting any enumerated MIDI device (not only `devices.first`); warn transparently if OS MIDI port is in-memory/unavailable; hide `_buildGamepadSimulatorBar` behind an opt-in developer toggle. |
| **UX-116** | `P2` | 3 | `agent:flutter-ux-120fps` | **Style `DjLoopRollControls` (`ROLL`) & fix `DjVisualMappingOverlay` icons** (`dj_loop_roll_controls.dart`, `dj_visual_mapping_overlay.dart:210`) | Style `ROLL` buttons with `StudioDesignTokens` + hold-hint tooltip; replace `uiSearch` / `uiAddRemove` in `DjVisualMappingOverlay` with semantic label-toggle and chevron icons. |

#### Epic `UX-E20` — Media Vault & Multi-Track Timeline
*Modules:* `lib/features/media_vault/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-117** | `P0` | 8 | `agent:flutter-ux-120fps` | **Fix CRITICAL 163 px Playhead & Scrub Ruler alignment bug in `MediaVaultTimelinePanel`** (`media_vault_timeline_panel.dart`, `timeline_arrangement_painter.dart`) | Place `_buildTimelineScrubRuler` inside the same horizontal scroll coordinate system as the track lanes, offset `TimelinePlayheadPainter` by exact track-header width (`163 px`), and lock ruler ticks to `vm.pixelsPerSecond` so `0.00 s` aligns pixel-perfectly with clip start. |
| **UX-118** | `P0` | 8 | `agent:media-storage-engineer` | **Resolve file-backed audio mixdown dead-end & build clean Export dialog with Save-As + real OS path + `[Abrir carpeta]`** (`media_vault_export.dart:8-24`, `media_vault_workspace_modal.dart`) | Stream/decode file-backed WAV/FLAC assets & overdub takes during mixdown (eliminating `'El mixdown aún no procesa activos file-backed...'`); add a Simple Export dialog (`WAV / MP3`, filename input, real OS destination `~/Documents/TunnerProjects/exports/`, progress indicator, `[Abrir carpeta]`) and full 9-format suite in Advanced Mode. |
| **UX-119** | `P1` | 5 | `agent:flutter-ux-120fps` | **Add `Simple \| Studio Pro` mode to `MediaVaultWorkspaceModal` & declutter 14-item transport bar** (`media_vault_workspace_modal.dart`, `timeline_grid_control.dart`) | **Simple ("Biblioteca y Arreglo Rápido"):** Clean Play/Pause, Stop, BPM, Zoom `-/+`, Import, Export, and simplified asset browser without DSL syntax hints. **Advanced ("Estudio Multipista y Overdub"):** Styled `TimelineGridControl` with dropdown chrome, Overdub drawer, Track count / `+ Añadir pista`, Tags & query helper chips. |
| **UX-120** | `P1` | 4 | `agent:flutter-ux-120fps` | **Fix nested conflicting draggables in `MediaVaultAssetPanel`, expose `vm.removeAsset` (Delete) & add clear search button** (`media_vault_asset_panel.dart`) | Replace nested `StudioDraggableCard` inside `Draggable<MediaAssetEntity>` with one unified drag handle; expose explicit `Eliminar` (with confirmation), `+ Timeline`, and `Enviar a Deck A/B` actions; fix fake `'sincronizado'` footer message when `onDispatchToTool == null`. |
| **UX-121** | `P1` | 4 | `agent:media-storage-engineer` | **Upgrade `MediaVaultOverdubControls` with real red REC badge, timer, visual count-in countdown, mic meter & calibration status** (`media_vault_overdub_controls.dart`, `media_vault_overdub.dart:162`) | Show `Calibrado: X ms` / `Requiere calibración` pill upfront (not via an 11 px footer error after clicking Record); display visual count-in (`3 · 2 · 1`), pulsing red REC timer, input level bar, and human-friendly default take names (`Toma 1 · 19:45`). |
| **UX-122** | `P1` | 4 | `agent:flutter-ux-120fps` | **Add visual clip fade ramps, gain/polarity badges, edge trim handles (`vm.trimClip`) & Undo/Redo to Timeline** (`media_vault_timeline_panel.dart`, `media_vault_clip_menu.dart`, `media_vault_clip_waveform_painter.dart`) | Draw fade-in/out triangles and gain/polarity icons directly on clips; expose draggable left/right clip-edge trim handles wired to `vm.trimClip`; add Undo/Redo stack + explain why `Cortar en el cabezal` is disabled when playhead is outside clip bounds. |
| **UX-123** | `P2` | 3 | `agent:flutter-ux-120fps` | **Add desktop keyboard shortcuts (`Space`, `Delete`, `S`, `Ctrl+Z`, `+/-`) & shortcut tooltip overlay to `MediaVaultWorkspaceModal`** (`media_vault_workspace_modal.dart`) | Bind standard DAW transport and clip-editing shortcuts with a clean `?` overlay in Advanced Mode. |
| **UX-124** | `P2` | 2 | `agent:media-storage-engineer` | **Mount orphaned `VaultAbMixComparator` (A/B LUFS mix comparison) inside Media Vault Advanced Mode** (`vault_ab_mix_comparator.dart`, `media_vault_workspace_modal.dart`) | Make loudness-matched A/B reference comparison accessible directly from the Advanced Mastering drawer. |

---

### WAVE 4 — Sheet Music, Score Editor, Importer, Library & Transcription (`UX-E21` – `UX-E25`)

#### Epic `UX-E21` — Sheet Music Viewer & Engraving Canvas
*Modules:* `lib/features/sheet_music/presentation/`, `lib/features/workspaces/presentation/widgets/composition_workspace_body.dart`, `composition_dorico_bars.dart`, `composition_workspace_controller.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-125** | `P1` | 8 | `agent:smufl-notation-architect` | **Wire orphaned `ScoreContinuousScrollView` so users read continuous multi-measure scores instead of 1 measure at a time** (`score_continuous_scroll_bar.dart`, `real_sheet_music_painter.dart`, `composition_workspace_body.dart:116-162`) | Replace single-measure-only stepping with smooth continuous Scroll / Page view displaying multiple measures with animated `ScoreCursorRepaint` playhead following cleanly. |
| **UX-126** | `P1` | 5 | `agent:flutter-ux-120fps` | **Give `>= 75%` viewport height to the SMuFL staff canvas in Simple Mode (eliminate 7-bar toolbar stack)** (`composition_workspace_body.dart:40-348,664-690`, `composition_dorico_bars.dart`) | **Simple:** Max 2 compact bars (Top: Song picker, Play/Pause/Stop, Speed %, inline Score Audio toggle, `Loop A-B`; Bottom: active mode bar); hide `"Flujo Dorico:"`, Popover Rápido, Patchbay CH A, and multi-row toolbars until Pro Mode. |
| **UX-127** | `P1` | 4 | `agent:smufl-notation-architect` | **Mount orphaned `ScoreLoopDragBar` directly above staff & fix blind `Fijar A` feedback + song-switch reset** (`score_loop_drag_overlay.dart`, `composition_workspace_controller.dart:108-121`, `composition_dorico_bars.dart:161-214`) | Tapping `Loop A-B` reveals interactive `ScoreLoopDragBar`; setting Point A highlights immediately (`A = Compás N · elige B`); switching songs automatically resets/clamps `loopMeasureA`/`loopMeasureB`. |
| **UX-128** | `P1` | 3 | `agent:flutter-ux-120fps` | **Add Pause/Resume, Return-to-Start, Speed `%` selector & prominent Score Audio toggle to Score Transport** (`composition_workspace_body.dart:170-193`, `composition_canvas_toolbar.dart:667-680`) | Stop hiding score mute at the far-right end of the bottom export strip; give musicians standard `⏮ · ▶/⏸ · ⏹ · 50%/75%/100% · 🔊` transport right above the staff. |
| **UX-129** | `P2` | 3 | `agent:smufl-notation-architect` | **Wire orphaned `SynchronizedTablatureStrip`, `ScoreChordSymbolStrip`, `ScoreLyricsStrip` & `SlurTieBezierPainter` as toggleable layers in Advanced Mode** (`synchronized_tablature_strip.dart`, `score_chord_symbol_strip.dart`, `score_lyrics_strip.dart`, `slur_tie_bezier_painter.dart`) | **Advanced:** Add clean `"Capas"` menu (`Tablatura · Cifrado · Letra · Particella`) so guitarists and vocalists can toggle synchronized visual strips cleanly. |
| **UX-130** | `P2` | 3 | `agent:smufl-notation-architect` | **Mount orphaned `ScorePrintPreviewModal` (paper size & rastral scaling) before PDF print/export in Advanced Mode** (`modals/score_print_preview_modal.dart`) | Let users preview page breaks, A4/Letter layout, and rastral staff size before saving a printable PDF. |

#### Epic `UX-E22` — Score Editor & Unified Score Export
*Modules:* `lib/features/score_editor/presentation/`, `lib/features/song_library/presentation/studio_assets_export_modals.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-131** | `P1` | 8 | `agent:smufl-notation-architect` | **Replace blind 72%-height `ScoreEditorModal` default with docked non-blocking `ScoreQuickInputBar` on the visible staff** (`score_quick_input_bar.dart`, `score_editor_modal.dart:402`, `composition_workspace_body.dart`) | **Simple:** Mount the already-built `ScoreQuickInputBar` docked below the live visible staff so every inserted note appears visually on the score in real time (1–2 taps instead of 5+ taps behind an opaque sheet), with QWERTY `A–G` pitch, `1–7` duration, and `Ctrl+Z`/`Ctrl+Y`. |
| **UX-132** | `P1` | 4 | `agent:smufl-notation-architect` | **Add explicit Voice (`V1–V4`) & Staff (`Staff 1 / Staff 2`) selectors in Advanced Score Editing** (`score_editor_modal.dart:41-42`, `composition_canvas_toolbar.dart`) | **Advanced:** Expose clear Voice & Grand Staff pills so polyphonic composers can switch voices/staves directly without relying on pre-selecting an existing note. |
| **UX-133** | `P1` | 4 | `agent:flutter-ux-120fps` | **Fix `ScoreEditorModal` & `CompositionCanvasToolbar` bugs: duplicate octave/Undo icons, stuck `_chordNotes`, unsynced measure nav & silent delete** (`score_editor_note_controls.dart:34-62,306-335`, `score_editor_modal.dart:121-143,477-498,716-723`, `composition_canvas_toolbar.dart:96-135`) | Use real `uiUndo`/`uiRedo` icons with `scoreUndoCount`/`scoreRedoCount` badges and `uiMinus`/`uiPlus` octave icons; clear `_chordNotes` after chord insertion; sync `vm.selectMeasure(...)` and clamp `_selectedStartTick` on measure change; show clear feedback on Delete and confirm `- Compás`. |
| **UX-134** | `P1` | 5 | `agent:media-storage-engineer` | **Unify all 3 fragmented Score Export UIs (`ScoreEditorModal`, `StudioExportDialog`, `AudioMidiExportModal`) into one Unified Export Sheet** (`score_editor_export_controls.dart`, `studio_assets_export_modals.dart:209-501`, `platform_file_gateway.dart:211-217`) | **Simple:** Default to PDF & MIDI with human-readable filename (`<songTitle>.<ext>`, not `tunner_score_<epoch>`), visible destination folder, async PDF spinner (fix sync `exportActiveScoreToPdf()` UI stall in `StudioExportDialog`), real error handling when `fileSystemService == null`, and `[Abrir carpeta]` + `[Compartir]`. **Advanced:** Full matrix (MusicXML, MXL styled with tokens, MIDI, ABC, `.tunner`, Stems WAV) + copy-text option without duplicate SnackBar wording. |
| **UX-135** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix `applyDoricoQuickCommand()` silent invalid input + `sendActiveScoreToPatchbayChannelA()` fake success** (`composition_workspace_controller.dart`, `composition_dorico_bars.dart`) | Show inline syntax validation & support time signatures (`3/4`, `6/8`) in the Advanced Quick Popover; show error/unavailable notice if `IStudioPatchbayRoutingService` is null; rename `"Flujo Dorico"` -> `"Modo de Trabajo"`. |
| **UX-136** | `P2` | 3 | `agent:smufl-notation-architect` | **Expose visual Beat/Subdivision grid & `MeasureRhythmValidation` inspector in Advanced Score Editor** (`score_editor_modal.dart`, `score_editor_note_controls.dart`) | Replace opaque `"Tick 0 / 16"` slider with musical beat labels (`Pulso 1.1 · 1.2 · 2.1...`) in Simple Mode and show rhythm completeness diagnostics in Advanced Mode. |

#### Epic `UX-E23` — Universal Importer & OMR Review
*Modules:* `lib/features/universal_importer/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-137** | `P0` | 4 | `agent:smufl-notation-architect` | **Fix CRITICAL dropdown snap-back bug in `OmrReviewDialog`** (`omr_review_dialog.dart:83-98,130-156`) | Read `_correctedScore.measures[measureIndex]` instead of `original.measures[measureIndex]` so Staff/Voice corrections persist visually in dropdowns, and display all `result.warnings` (not only `.first`). |
| **UX-138** | `P1` | 4 | `agent:flutter-ux-120fps` | **Unify supported format labels across all 5 import surfaces into two plain groups (`Partituras` & `Audio`)** (`song_decomposer_modal_shell.dart:216`, `score_import_tab_view.dart:332,366`, `score_import_file_picker.dart:17-31`, `tuner_score_workspace_controller.dart:245-260`) | **Simple:** Single clear dropzone + `"Elegir archivo"` CTA displaying `Partituras: MusicXML · MXL · MIDI · ABC · PDF` and `Audio: WAV · MP3 · M4A · FLAC · OGG · OPUS` consistently everywhere, with friendly transcoding error messages. |
| **UX-139** | `P1` | 4 | `agent:flutter-ux-120fps` | **Contextualize `PdfImportOptionsPanel` (show only when `.pdf` selected), fix spinner placement & show success summary** (`score_import_tab_view.dart:130-145,347-390,590-598`, `pdf_import_options_panel.dart:148-164`) | Move PDF/OMR options below file selection (auto-expanding only for `.pdf` or in Advanced Mode); place `_isProcessing` progress indicator right on the active file-picker card; add visible label to `omr_confidence_threshold` slider and disable when `requireReviewBelowThreshold == false`; show summary toast after closing modal. |
| **UX-140** | `P2` | 4 | `agent:smufl-notation-architect` | **Add format selector (`Auto / MusicXML / ABC / Tunner DSL`) to Advanced Paste-Text importer** (`score_import_tab_view.dart:525-589`) | Stop hardcoding `"partitura_pegada.musicxml"` so advanced users can paste ABC notation or Tunner DSL directly in the same importer tab. |
| **UX-141** | `P2` | 3 | `agent:smufl-notation-architect` | **Add note/measure context & visual preview to `OmrReviewDialog`** (`omr_review_dialog.dart`) | Display measure number, pitch name, and confidence % badge per flagged note so users can review OMR detections with real musical context. |

#### Epic `UX-E24` — Song Library & Song Decomposer
*Modules:* `lib/features/song_library/presentation/`, `lib/features/tuner/presentation/modals/tuner_library_modal.dart`, `lib/features/workspaces/presentation/widgets/composition_canvas_toolbar.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-142** | `P0` | 3 | `agent:smufl-notation-architect` | **Fix `AlexandriaSongCatalogList` tap bug leaving dummy melody in `SongDecomposerModal`** (`song_decomposer_modal_templates.dart:388-395`) | Populate `_notationController.text` from the selected Alexandria song's real score (or load the package directly) instead of updating only title/composer/BPM while keeping `"Do4:4 Re4:4..."`. |
| **UX-143** | `P1` | 5 | `agent:flutter-ux-120fps` | **Build Unified `"Biblioteca de Obras"` with Search bar, Origin Filter tabs (`Mis Obras · Plantillas · Beats · Importar`) & consistent 1-click Open** (`tuner_library_modal.dart`, `composition_canvas_toolbar.dart:298-535`, `song_decomposer_modal_templates.dart:87-399`) | **Simple:** Unify `workspaceScores` + `curatedLibrary` + `beats` + `Alexandria` behind one searchable library with origin badges (`Proyecto · Importada · Plantilla · Beat`), consistent 1-click `"Abrir en Estudio"`, and proper check icons on multi-select (`alexandria_song_catalog_list.dart:225`). |
| **UX-144** | `P1` | 4 | `agent:smufl-notation-architect` | **Fix `SongDecomposerModal` redundant 4-stem UI, silent `'Do4 Re4 Mi4 Sol4'` fallback & bottom CTA tab mismatch** (`song_decomposer_modal_editor.dart:246-359`, `song_decomposer_modal_state.dart:171-212,275-309`, `song_decomposer_modal_shell.dart:281-311`) | Disable/collapse `"Capas a Generar"` when an Ensemble Preset or Custom Instruments override it; warn explicitly if a recording has no pitch track instead of silently inserting `'Do4 Re4 Mi4 Sol4'`; hide Editor's `"Descomponer (N compases)"` CTA on the Templates/Import tabs; make `_auditionStemPreview` play real representative phrases/percussion instead of a single `Do3` note. |
| **UX-145** | `P1` | 4 | `agent:flutter-ux-120fps` | **Fix `Minus-One` tab auto-activation & keep staff visible during practice** (`song_decomposer_modal_minus_one.dart:289-293`) | Tapping `"Iniciar Práctica Minus-One"` automatically enables `isMinusOne = true`, starts playback/metronome, and dismisses the 90%-height modal so the musician immediately sees the score. |
| **UX-146** | `P2` | 4 | `agent:flutter-ux-120fps` | **Place DSL composer, Ensemble/Particella builder & Multi-Select batch drag cleanly inside Advanced Mode** (`song_decomposer_modal.dart`, `alexandria_song_catalog_list.dart`) | Keep Simple library browsing effortless while exposing full Song Decomposer DSL + multi-instrument orchestration tools behind `"Crear / Descomponer Obra (Pro)"`. |
| **UX-147** | `P2` | 3 | `agent:flutter-ux-120fps` | **Fix `_StudioNewScoreDialog` identical `-`/`+` BPM icons & polish `StudioSaveAsDialog` / `StudioNewTuningPresetDialog`** (`studio_assets_modals.dart:368-406`, `studio_assets_export_modals.dart`, `studio_new_tuning_preset_dialog.dart`) | Replace duplicate `uiAddRemove` icons with `uiMinus`/`uiPlus`, show explicit saved path after `Save As`, and add inline name validation. |

#### Epic `UX-E25` — Audio-to-Score & Live Transcription
*Modules:* `lib/features/transcription/presentation/` *(new)*, `lib/features/workspaces/presentation/widgets/composition_live_transcription_bar.dart`, `lib/features/universal_importer/data/universal_score_importer_service.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-148** | `P1` | 5 | `agent:acoustics-pitch-scientist` | **Fix misleading `"Transformar Archivo (MP3/WAV)"` CTA & build stepped offline Transcription Progress Sheet** (`composition_live_transcription_bar.dart:37-52,104-116`, `song_decomposer_modal_state.dart:105-124`, `main_shell_file_actions.dart:120-149`) | Make `"Transcribir Audio..."` open the OS audio picker directly (not `TunerLibraryModal`); display a clear stepped progress sheet (`1. Decodificando audio → 2. Detectando notas → 3. Cuantizando compases`) across all entry points (picker, drag-drop, explorer). |
| **UX-149** | `P1` | 4 | `agent:acoustics-pitch-scientist` | **Replace silent `"0 notas"` empty-score success with actionable recovery guidance** (`audio_to_score_transcription_engine.dart:70-117`, `score_import_tab_view.dart`, `tuner_screen.dart:462`) | When transcription detects 0 notes (silence, noise, or clipped audio), show a clear diagnostic banner (`"No se detectaron notas claras — prueba ajustar sensibilidad o elegir modo Voz/Tarareo"`) with a 1-tap retry instead of claiming `"¡Importado con éxito! 0 notas"` or `"volcada a la partitura"`. |
| **UX-150** | `P1` | 4 | `agent:flutter-ux-120fps` | **Upgrade Simple Live Transcription pill with live mic meter, captured Note/Measure counter & permission error state** (`composition_live_transcription_bar.dart:77-79`) | **Simple:** 1-tap `Dictar con Micrófono` pill showing live mic input bar, active `Compás N · X notas capturadas` counter (wiring `liveTranscriptionMeasureIndex`), clear `Detener`, and explicit permission/error banner. |
| **UX-151** | `P1` | 5 | `agent:acoustics-pitch-scientist` | **Create dedicated `TranscriptionSettingsModal` in `lib/features/transcription/presentation/` exposing Polyphonic mode, `TranscriptionSourceMode`, Auto-BPM & Triplets** (`unified_transcription_pipeline.dart`, `universal_score_importer_service.dart:165-226`, `score_editor_controller.dart`) | **Advanced:** Wire the already-implemented `togglePolyphonicLiveTranscription` (currently 0 UI triggers!), `TranscriptionSourceMode` (`Voz · Tarareo · Silbido · Instrumento`), Auto-BPM vs. manual BPM/Time Signature (stop hardcoding `120 BPM 4/4`), `allowTriplets`, and clarity/silence RMS sliders. |
| **UX-152** | `P2` | 4 | `agent:smufl-notation-architect` | **Surface `UncertainTranscriptionSpan` confidence highlights on the staff for 1-tap post-transcription cleanup** (`unified_transcription_pipeline.dart`, `real_sheet_music_painter.dart`) | **Advanced:** Highlight low-confidence transcribed notes softly in amber on the staff with a quick tap menu (`Confirmar · Editar nota · Convertir en silencio`). |

---

### WAVE 5 — Virtual Instruments, Modular Rack & Unified Pedagogy Suite (`UX-E26` – `UX-E32`)

#### Epic `UX-E26` — Virtual Instruments & Interactive Studios
*Modules:* `lib/features/instrument/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-153** | `P1` | 5 | `agent:modular-synth-engineer` | **Mount the 6 orphaned Virtual Instrument Studios into a discoverable top-level `"Instrumentos"` experience & localize to Spanish** (`garageband_multi_instrument_hub_widget.dart`, `guitar_garageband_studio_widget.dart`, `piano_garageband_studio_widget.dart`, `bass_garageband_studio_widget.dart`, `drums_garageband_studio_widget.dart`) | **Simple:** Direct access from Home Hub & Tools to playable Guitar, Piano, Bass, and Drums surfaces with 1-tap Chord Strips / Presets (Tuning, Capo, Sound) and unified Spanish UI (replacing English `'My Guitar Studio'`, `'Tap to Play'`, `'Export Score'`). **Advanced:** `EnsembleInstrumentStudioWidget`, inversions, groove sequencers, drag-drop progression authoring & score export. |
| **UX-154** | `P1` | 5 | `agent:clean-architect` | **Unify 3 disconnected Instrument Catalogs (`InstrumentSelectorModal`, `UniversalInstrumentSearchModal`, `GarageBandMultiInstrumentHubWidget`) into one searchable Picker with instant sound preview** (`instrument_selector_modal.dart`, `universal_instrument_search_modal.dart`) | **Simple:** Search bar + common quick-pick families (*Piano, Guitarra, Voz, Violín, Bajo, Batería*) with instant sound preview and semantic brass icon (replacing `Icons.sports_bar` beer mug at line 128!). **Advanced:** Full Hornbostel-Sachs taxonomy & transposition inspector tab. |
| **UX-155** | `P1` | 5 | `agent:flutter-ux-120fps` | **Add visual active-press highlights, note/fret labels, responsive heights & multi-touch to tactile instrument surfaces** (`fretboard_tactile_widget.dart`, `keybed_tactile_widget.dart`, `drum_pads_tactile_widget.dart`) | Convert `FretboardTactileWidget` & `KeybedTactileWidget` to stateful active-key highlights; add fret numbers, dynamic octave labels honoring `startMidiNote`, and responsive touch sizing; upgrade `DrumPadsTactileWidget` from single `_activeHitIndex` to multi-touch `Set<int>` + proper drum icons (replacing `uiLock`/`moduleDjConsole`/`uiAddRemove`). |
| **UX-156** | `P1` | 4 | `agent:modular-synth-engineer` | **Fix `UniversalMasterKeyboardWidget` duplicate octave icons, QWERTY key hints & default `NoOpAudioSynthesizerService` trap** (`universal_master_keyboard_widget.dart:377,408`) | Replace duplicate `uiAddRemove` octave buttons with `uiMinus`/`uiPlus`; render toggleable on-key QWERTY hints (`A..K`, `Z/X`); inject the active studio synthesizer automatically in `.show()` so keyboard notes always sound. |
| **UX-157** | `P2` | 4 | `agent:modular-synth-engineer` | **Add Audition button, Reset-to-Default & Simple/Advanced split to `InstrumentCustomizationModal`** (`instrument_customization_modal.dart:445-458`) | **Simple:** Concert Pitch A4 (`440/432/442`) + Brightness/Warmth slider + **`[Probar Nota]`** + **`[Restablecer]`**. **Advanced:** ADSR multipliers, overtones H2–H8, body resonance, historical temperaments, and real per-key ±50¢ microtonal sliders (replacing the static placeholder paragraph for non-string instruments). |
| **UX-158** | `P2` | 3 | `agent:flutter-ux-120fps` | **Wire `SmartInstrumentBadge` interactive props (`autoSwitchEnabled`, `onToggleAutoSwitch`, `onOpenSelector`)** (`widgets/smart_instrument_badge.dart`) | Make the badge genuinely interactive so tapping opens the unified selector and Advanced Mode exposes the auto-switch threshold toggle. |

#### Epic `UX-E27` — Modular Studio Rack & Visual Patchbay
*Modules:* `lib/features/modular_rack/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-159** | `P0` | 4 | `agent:modular-synth-engineer` | **Fix CRITICAL non-reactive `StudioPatchbayModal` (missing `ListenableBuilder`) & header title truncation bug** (`studio_patchbay_modal.dart:104-117`) | Subscribe to `viewModel` / `viewModel.signalBus` via `ListenableBuilder` so connecting/disconnecting ports updates the open modal immediately; remove conflicting `Expanded` + `Spacer()` header truncation; add 1-tap `"Auto-conectar recomendado"` button. |
| **UX-160** | `P1` | 5 | `agent:flutter-ux-120fps` | **Declutter `ModularStudioRackView` Simple Mode: collapse `StudioSmartControlsMacroBar` by default, hide raw `IN/OUT` badges & add 1-tap Studio Workflow cards** (`modular_studio_rack_view.dart:34,138-228,396-438`, `studio_smart_controls_macro_bar.dart`) | **Simple:** Open with `_isSmartControlsVisible = false`, auto-wire signals invisibly, display 1-tap workflow cards (*Calentamiento · Transcripción · Estudio Vocal*) directly in header & empty state, and categorize the Add Module sheet with 1-line Spanish descriptions. **Advanced:** Toggleable Macro Controls bar, raw `IN`/`OUT` badges, `.tunner`/`.tnt` project I/O, and floating windows. |
| **UX-161** | `P1` | 4 | `agent:flutter-ux-120fps` | **Trim `RackUnitCard` 8-icon header into clean `Power · Expand · ⋮` menu & fix duplicate icons in `MultitaskMasterConsoleWidget`** (`rack_unit_card.dart`, `multitask_master_console_widget.dart:106,153,346`) | Move Rename, Float Window, Export `.tnt`, and Remove into `⋮` overflow in Simple Mode; eliminate reusing `uiWorkspaceLayout` for drag/float/resize and `moduleTuner` for both customization and presets. |
| **UX-162** | `P1` | 5 | `agent:modular-synth-engineer` | **Mount orphaned `CatenaryPatchCableLayer` visual cables & `ModuleDspCpuBadge` in Rack Advanced Mode** (`catenary_patch_cable_painter.dart`, `module_dsp_cpu_badge.dart`, `modular_studio_rack_view.dart`) | Render live color-coded catenary patch cables (toggleable overlay) and per-module DSP CPU badges so Pro Modular Rack looks and behaves like a real hardware rack. |
| **UX-163** | `P2` | 5 | `agent:modular-synth-engineer` | **Mount orphaned `AdsrEnvelopeModule` & `OscilloscopeXyPainter` as first-class Advanced Rack Units** (`adsr_envelope_module.dart`, `oscilloscope_xy_module.dart`, `rack_unit_card_live_panels.dart`) | Expose interactive ADSR envelope shaping and XY phase/oscilloscope visualization inside the Pro Add Module catalog. |
| **UX-164** | `P2` | 3 | `agent:qa-ci-security-lead` | **Widget & reactivity tests for `ModularStudioRackView` Simple/Pro toggle & live `StudioPatchbayModal` port updates** (`test/features/modular_rack/`) | Verify Simple Mode hides macro bar/ports by default, workflow cards load cleanly, and `StudioPatchbayModal` reflects connect/disconnect mutations without reopening. |

#### Epic `UX-E28` — Guided Lessons & Learning Path
*Modules:* `lib/features/guided_lessons/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-165** | `P0` | 3 | `agent:flutter-ux-120fps` | **Fix live reactivity bug in `GuidedLessonsModal` & `_ActiveLessonPracticeView` (mic toggle & out-of-tune pitch repaint)** (`guided_lessons_modal.dart:188-194,330`, `guided_lesson_practice_view.dart:18-20`) | Subscribe via `context.select` to `isRecording`, `frequency`, `cents`, and `lastCaptureErrorMessage` so toggling the mic and tuning towards the target note always repaint smoothly in real time. |
| **UX-166** | `P1` | 4 | `agent:pedagogy-musicologist` | **Move developer JSON `StudyPlanControls` out of Lesson Catalog slot 0 into Advanced menu & add structured Learning Path** (`guided_lesson_catalog_view.dart`, `study_plan_controls.dart`) | **Simple:** Hero `"Continuar / Siguiente Lección Recomendada"` card at top, level grouping (*Principiante · Intermedio · Avanzado*), visible completion checkmarks/stars, and auto-arming mic prompt on start. **Advanced:** Move `Importar/Exportar plan JSON` and drag-drop score-to-lesson builder into top-right `⋮` Pro menu. |
| **UX-167** | `P1` | 3 | `agent:pedagogy-musicologist` | **Add `"Siguiente Lección"` & `"Ver Reporte"` progression CTAs to Lesson Completion card** (`guided_lesson_practice_view.dart:391-440`) | Eliminate the dead-end completion screen that only offers `Repetir Lección`; automatically advance learners along their path. |
| **UX-168** | `P2` | 5 | `agent:pedagogy-musicologist` | **Bridge `TaskQuickJumpModal` (`Cmd/Ctrl+J`) with `GuidedLessonsModal` catalog & replace cryptic code-guessing hint** (`task_quick_jump_modal.dart:182`, `atomic_widgets/task_badge_atom.dart`) | Allow searching by plain-Spanish musical title/skill (not only `EAR.01`/`001` codes), unify task & lesson completion state, and keep TTC codes (`TaskCodeBadge`, `MultiToolSynergyBadge`) as Advanced metadata. |

#### Epic `UX-E29` — Ear Training (Intervals & Harmony)
*Modules:* `lib/features/ear_training/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-169** | `P1` | 5 | `agent:pedagogy-musicologist` | **Replace jarring `initState()` auto-play with clean 2-Tab Ear Trainer (`[Intervalos]` \| `[Acordes]`) & Quick-Start Difficulty Presets** (`blind_ear_trainer_modal.dart:94`, `blind_ear_trainer_views.dart:105-120`, `harmonic_ear_practice.dart`) | **Simple:** Explicit `"Empezar / Escuchar"` tap, difficulty presets (*Principiante: 3ª/5ª/8ª · Intermedio: Diatónicos · Completo: Cromáticos*), promote `HarmonicEarPractice` out of the bare `AlertDialog` into a first-class `[Acordes]` tab with streak/score/adaptive tracking. |
| **UX-170** | `P1` | 3 | `agent:flutter-ux-120fps` | **Add visual pitch lock-in progress ring to `_isSungResponseMode` so vocal answers never submit prematurely** (`blind_ear_trainer_modal.dart:136`) | Show a clear circular hold-progress ring while the singer stabilizes their note (instead of silently auto-submitting after 3 ticks mid-slide). |
| **UX-171** | `P1` | 3 | `agent:flutter-ux-120fps` | **Replace `"Ebbinghaus"` jargon, fix Correct/Incorrect identical icons & wrap Stat Row on narrow phones** (`blind_ear_trainer_views.dart:371`) | Rename adaptive review to plain Spanish (`"Reforzar mis puntos débiles"`, ON by default); use distinct check vs. cross icons on answer banners; wrap `RACHA · PUNTAJE · PRECISIÓN` cleanly to avoid narrow-width overflow. |
| **UX-172** | `P2` | 4 | `agent:pedagogy-musicologist` | **Expose full `EarTrainingConfig` (custom interval matrix, ascending/descending/harmonic, JI vs. 12-TET, Blind Mode, Ebbinghaus diagnostics & `1–4/Space/Enter` shortcuts) in Advanced Mode** (`blind_ear_trainer_controls.dart`) | Unlock every domain option already supported by `EarTrainingConfig` inside a clean expandable `"Opciones Avanzadas"` drawer. |

#### Epic `UX-E30` — Algorithmic Exercise Generator
*Modules:* `lib/features/exercise_generator/presentation/exercise_generator_modal.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-173** | `P0` | 3 | `agent:flutter-ux-120fps` | **Fix broken post-generation handoff (`widget.onNavigateToTab?.call(4)` never passed by callers)** (`exercise_generator_modal.dart:591`, `tuner_screen.dart:497`, `learning_practice_workspace_view.dart:811`) | Wire navigation callback from every caller so clicking `"Generar y Practicar"` reliably takes the user straight to the generated score on the stand instead of closing into thin air. |
| **UX-174** | `P1` | 4 | `agent:pedagogy-musicologist` | **Add 1-tap Smart Routines adapted to `activeInstrument` range + fix duplicate octave & CTA icons** (`exercise_generator_modal.dart:385,407,571`) | **Simple:** Top row of 1-tap instrument-aware routines (*Notas Largas · Escala Mayor en tu tesitura · Arpegio Base*) + Key & BPM picker; guard octave range to `activeInstrument`; fix duplicate `uiAddRemove` octave buttons and replace `moduleAutotune` on the CTA. |
| **UX-175** | `P2` | 3 | `agent:smufl-notation-architect` | **Add inline mini-preview / audio audition & custom routine saving in Advanced Mode** (`exercise_generator_modal.dart`) | **Advanced:** Full `ExerciseType` + rhythmic subdivision grid + quick audible/note preview before overwriting the current score + save routine to study plan. |

#### Epic `UX-E31` — Learner Profiles, Practice Evaluator & PDF Reports
*Modules:* `lib/features/pedagogy_profiles/presentation/`, `lib/features/practice_evaluator/presentation/`, `lib/features/pedagogy_report/presentation/`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-176** | `P1` | 4 | `agent:flutter-ux-120fps` | **Fix `LearnerProfileSelectorModal` button above drag handle, style `StudentProfilesDialog` & simplify academic jargon** (`learner_profile_selector_modal.dart:42-59,271,411`, `student_profiles_dialog.dart`) | Move Student Switcher pill inside the modal header (below drag handle); style `StudentProfilesDialog` with `StudioThemeScope` tokens + add Rename/Delete + empty state + friendly errors; replace `"Andragogía científica / carga cognitiva extraña"` with 3 clear cards (*Principiante · Estudio Diario · Conservatorio*); remove non-reactive live telemetry from settings sheet and fix `uiCloseConfirm` checkmark. |
| **UX-177** | `P1` | 4 | `agent:pedagogy-musicologist` | **Redesign `PracticeReportModal` (982 LOC -> split <= 700) into Simple scannable summary + Advanced 4D Telemetry & add Practice History browser** (`practice_report_modal.dart:537,704,873,964`) | **Simple:** Grade + Overall % + 1-line trend + **1 Primary Next Action** (*Practicar notas difíciles* or *Siguiente*) + `Escuchar mi toma`. **Advanced:** 4D telemetry breakdown, note heatmap, working `Fijar Dron` (with visual confirmation), direct **`Exportar PDF`** bridge to `PedagogicalReportModal`, standalone WAV-drop entry point, and a browsable Past Practice Reports history view; fix `uiPower`/`uiLock` icon reuse. |
| **UX-178** | `P1` | 4 | `agent:pedagogy-musicologist` | **Prefill active student in `PedagogicalReportModal`, add empty-session guard & Simple 1-click PDF summary export** (`pedagogical_report_modal.dart:53,142`) | Prefill `_studentNameController` from active `studentProfileSession` (never hardcoded `'Estudiante Conservatorio'`); show friendly empty-state CTA (`"Completa una práctica primero"`) when 0 session data exists. **Simple:** 1-click `"Guardar Resumen PDF"` with clean KPI card + saved path & `[Abrir carpeta]`. **Advanced:** Institutional fields (Conservatory/Teacher), FFT/Jitter/Certificate section switches, and visual PDF preview. |
| **UX-179** | `P2` | 3 | `agent:pedagogy-musicologist` | **Expose custom microtonal tolerance slider (`±3c`–`±30c`) & classroom roster export in Profiles Advanced Mode** (`learner_profile_selector_modal.dart`, `student_profiles_dialog.dart`) | Allow teachers & conservatory musicians to fine-tune grading tolerance and export per-student ledgers without cluttering Simple Mode. |
| **UX-180** | `P2` | 3 | `agent:qa-ci-security-lead` | **End-to-end pedagogy flow tests (Profile switch → Guided Lesson / Practice → `PracticeReportModal` → `PedagogicalReportModal` PDF)** (`test/features/pedagogy_report/`, `test/features/practice_evaluator/`) | Verify active student name propagates cleanly across all 3 modals and empty states guard export safely. |

#### Epic `UX-E32` — Unified Pedagogy Hub & Unwired Pedagogy Engines
*Modules:* `lib/features/pedagogy/presentation/` *(new)*, `lib/features/tuner/presentation/widgets/music_glossary_modal.dart`, `practice_motivation_modal.dart`

| ID | Pri | Diff | Lead Agent | User Story & Target Symbols | Simple vs. Advanced & Acceptance Criteria |
| :--- | :---: | :---: | :--- | :--- | :--- |
| **UX-181** | `P1` | 5 | `agent:pedagogy-musicologist` | **Create Unified `"Centro de Aprendizaje"` Hub consolidating Guided Lessons, Ear Training, Exercises, Motivation Streak, Glossary & Reports** (`lib/features/pedagogy/presentation/pedagogy_hub_view.dart`, `learning_practice_workspace_view.dart`) | **Simple:** Daily Streak (`PracticeMotivationModal`) + hero `"Tu Próxima Práctica"` + 4 clean tiles (*Lecciones · Oído · Ejercicios · Mi Progreso*) + Profile pill. **Advanced:** Adds `Glosario Musical`, `Salto Rápido (Cmd+J)`, `Certificados PDF`, and `Planes JSON`. |
| **UX-182** | `P1` | 5 | `agent:pedagogy-musicologist` | **Surface `SightReadingExerciseGenerator` & `VocalStabilityEvaluator` with clean Simple/Advanced modals under `lib/features/pedagogy/presentation/`** (`lib/features/pedagogy/domain/sight_reading_exercise_generator.dart`, `vocal_stability_evaluator.dart`) | Give musicians first-class UI access to generated Sight-Reading drills (directly linked to SMuFL staff) and Vocal Pitch Stability training (vibrato/sustain feedback). |
| **UX-183** | `P2` | 6 | `agent:pedagogy-musicologist` | **Surface `CallAndResponseImprovisationEngine` & `MelodicRhythmicDictationEvaluator` interactive practice cards** (`lib/features/pedagogy/domain/call_and_response_improvisation_engine.dart`, `melodic_rhythmic_dictation_evaluator.dart`) | **Simple:** 1-tap Call-and-Response ("Escucha y responde") and Guided Dictation modes. **Advanced:** Scale/mode constraints via `ExoticModesScaleLibrary` and step-by-step rhythm/pitch breakdown. |
| **UX-184** | `P2` | 5 | `agent:pedagogy-musicologist` | **Surface `ExoticModesScaleLibrary` browser & `EtudeMultitrackStemMixer` inside Pedagogy Advanced Mode** (`lib/features/pedagogy/domain/exotic_modes_scale_library.dart`, `etude_multitrack_stem_mixer.dart`) | Interactive modal scale explorer with instant audition + stem-isolated etude practice directly wired to the unified stem mixer. |

---

## 6. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio & Contratos UI (Wave 0 Foundations)
- [ ] Author `docs/04_adrs/ADR-XXXX-universal-simple-pro-ux.md` and canonical use-case docs in `docs/02_use_cases/` for the `Simple | Pro` progressive-disclosure standard.
- [ ] Implement `UX-001`..`UX-006` (`AppDisplayMode.essential` default, semantic `StudioIconId` expansion, unified theme tokens, luminance-aware legibility guard, `StudioAdvancedSection`, global responsive breakpoints).
- [ ] Complete Wave 0 shell, onboarding, workspace, explorer, and theme Epics (`UX-E01`–`UX-E06`).

### Paso 2: Wave 1 — Creator Top Priorities (Recorder, AutoTune, Core Audio & Mixer)
- [ ] Fix all `P0` silent failures first: `PracticeRecorderService` native-engine coexistence (`UX-037`), dedicated `Documentos/Tunner/Grabaciones/` folder + visible save confirmation + `[Abrir carpeta]` (`UX-038`), frozen `PracticeRecordingPlayerModal` (`UX-039`).
- [ ] Fix `VocalAutoTuneModal` silent no-op `"Afinar"` (`UX-045`) and launch the clean 2-tab `[En Vivo | Afinar Toma]` Simple/Advanced UI (`UX-046`–`UX-052`).
- [ ] Fix frozen Master VU / GR meters (`UX-053`), `REC MASTER` path (`UX-054`), `StudioRenameChannelModal` (`UX-060`), `.sf2` modal overflow (`UX-065`), and consolidate the unified `StudioStemMixerModal` (`UX-071`–`UX-076`).

### Paso 3: Wave 2 — Pitch, Metronome, Drone & Acoustics (`UX-E13`–`UX-E18`)
- [ ] Unify `EssentialTunerPanel` thresholds & 3-item Simple AppBar (`UX-077`–`UX-083`), build dedicated `MetronomeControlModal` (`UX-084`–`UX-088`), pin `HarmonicDroneModal` transport (`UX-089`–`UX-093`), fix `HarmonicSpectrogramModal` & `ChordAnalyzerModal` mic controls (`UX-094`–`UX-103`), and eliminate `HarmonicTutorModal` false green `LOCK` (`UX-104`–`UX-108`).

### Paso 4: Wave 3 & Wave 4 — DJ Pro, Media Vault, Notation & Transcription (`UX-E19`–`UX-E25`)
- [ ] Unify `DjStudioWorkstationView` / `DjConsoleModal` + wire live Stems DSP + fix file-backed recording (`UX-109`–`UX-116`).
- [ ] Fix 163 px Media Vault playhead alignment + file-backed audio mixdown export (`UX-117`–`UX-124`).
- [ ] Mount continuous scroll & `ScoreLoopDragBar` + docked `ScoreQuickInputBar` + unified Score Export + fix `OmrReviewDialog` & `AlexandriaSongCatalogList` + build `TranscriptionSettingsModal` (`UX-125`–`UX-152`).

### Paso 5: Wave 5 — Virtual Instruments, Modular Rack & Unified Pedagogy Hub (`UX-E26`–`UX-E32`)
- [ ] Mount the 6 orphaned virtual instrument studios & unify catalogs (`UX-153`–`UX-158`), fix `StudioPatchbayModal` reactivity & mount catenary cables (`UX-159`–`UX-164`), and unify the entire Pedagogy Suite (`UX-165`–`UX-184`).

### Paso 6: Pruebas, Verificación y Limpieza (Every PR & Wave Gate)
- [ ] Strict **1 PR per User Story → `qa`** (`Closes #<issue>`), executed in parallel isolated `/tmp/tunner-*` worktrees.
- [ ] Zero files `> 700 LOC` in modified/created Dart files (and systematically splitting oversized presentation files touched in this plan).
- [ ] `flutter analyze --no-pub` (0 issues), targeted widget/unit tests + architecture gates (0 Tarjan SCC cycles, 0 hardcoded `Color(0x...)`, 0 `FLUTTER_TEST` in `lib/`, 0 Flutter imports in `domain/`).
- [ ] Full `qa` audit + manual desktop verification on Linux before promoting `qa -> main` and releasing.

---

## 7. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `origin/main` at `edd1419b` (verified audio playback & `v1.1.2` baseline).
- **Mitigación Inmediata:**
  - Every User Story lands as an isolated squash-merged PR into `qa` so any single UX change can be cleanly reverted (`git revert <sha>`) without blocking other waves.
  - The global `AppDisplayMode` (`essential` vs. `conservatoryPro`) acts as an instant kill-switch / fallback toggle so advanced users can always switch to full Pro chrome in 1 click.

---

## 8. Criterios de Aceptación (Definition of Done)

- [ ] Code adheres strictly to [`AGENTS.md`](file:///home/nicomania11/Proyectos~/Escritorio/TUNER/tunner/AGENTS.md) (Clean Architecture, Offline-First, zero busy-waiting, SMuFL typography, `<= 700 LOC`).
- [ ] Every feature exposes an effortless **Simple Mode (default)** AND a full-power **Advanced Mode** without deleting any existing functionality.
- [ ] Every save/export/recording operation displays the **real destination path** + **`Abrir carpeta`** action (zero silent failures, zero silent no-ops).
- [ ] `flutter analyze --no-pub` passes with 0 issues; unit, widget, and architecture gate suites pass 100%.
- [ ] Formal ADR (`Simple | Pro` UX architecture) and updated `docs/02_use_cases/` diagrams committed alongside code.
- [ ] Explicit Creator approval of this Implementation Plan & Super Backlog before GitHub issue upload and implementation begin.
