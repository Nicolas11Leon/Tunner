# ADR-0363: Universal Simple | Pro Progressive Disclosure & Zero Silent Failures UX Contract

- **Status:** Accepted
- **Date:** 2026-12-20
- **Related Plan:** `docs/01_implementation_plans/PLAN-UX-SUPER-2026-01.md`
- **Related Use Case:** `docs/02_use_cases/100_uc_universal_simple_pro_and_zero_silent_failures.md`

---

## Context

An exhaustive static audit of all 300 Dart presentation files across 34 core and feature modules on `main` (`edd1419b`) revealed three systemic UX deficiencies:

1. **Conservatory-First Overload by Default:** `AppUserSettingsEntity.displayMode` and `TunerVmContext.displayMode` default to `AppDisplayMode.conservatoryPro`, immediately exposing 20+ toolbar buttons, raw DSP jargon (`MPM`, `12-EDO`, `TD-PSOLA`, `C11 callback`, `ZLIB BINARY`), and nested duplicate workspaces to every user.
2. **Silent Failures & Invisible Save Destinations:** Critical workflows swallow errors or discard output paths — notably `PracticeRecorderService` throwing when `NativeAudioEngine` is active without UI feedback, `VocalAutoTuneProcessor` returning untouched audio when offline `"Afinar"` runs with Live AutoTune OFF, frozen VU/scrubber widgets reading non-reactive fields, and file exports/recordings saving to undocumented folders without confirmation or `"Abrir carpeta"`.
3. **Inconsistent Design & Icon Semantics:** Split styling between `StudioDesignTokens` and legacy `TunnerThemePalette`, hardcoded `Colors.black`/`Colors.white` breaking light high-contrast themes, and overloaded `StudioIconId` usage (`uiAddRemove` for both `-` and `+`, `uiLock` for selected checkmarks, `uiCloseConfirm` for both close and confirm).

---

## Decision

Tunner adopts a **Universal `Simple | Pro` Progressive Disclosure Architecture** across all 32 feature Epics (`UX-E01`–`UX-E32`):

1. **Default to Simple Mode (`AppDisplayMode.essential`):**
   - Fresh sessions start in Simple Mode with plain-Spanish labels, curated 1-tap presets, clear visual affordances, and a compact 4-tab primary navigation flow.
   - Every tool retains 100% of its studio capabilities inside a consistent, expandable **`StudioAdvancedSection` ("Ajustes avanzados")** and a global **`Simple | Pro`** toggle persisted in `AppUserSettingsEntity`.
2. **Zero Silent Failures & Explicit File-Destination Contract:**
   - Every recording, bounce, or export operation resolves a predictable human-readable path inside `Documentos/Tunner/<Category>/`, confirms completion visually with filename + destination path + **`Abrir carpeta`**, and surfaces actionable errors when hardware, permissions, or file I/O fail.
3. **Single Design Token & Semantic Icon System:**
   - All presentation widgets consume `StudioThemeScope` (`StudioDesignTokens`), use luminance-aware legibility (`StudioTypographyLegibilityGuard`), maintain `>= 10 px` typography and `>= 36–40 px` touch targets, and assign unambiguous `StudioIconId` values per action.
4. **Reactive Streams & Strict Modularity:**
   - Real-time meters and playheads subscribe to dedicated streams (`masterMeterStream`) or narrow `context.select` slices; presentation files touched during the overhaul are kept `<= 700 LOC` with zero Tarjan SCC cycles.

---

## Consequences

### Positive
- First-time musicians and students can tune, record, apply AutoTune, read continuous sheet music, and mix immediately without cognitive overload.
- Power users and conservatory professionals keep instant 1-click access to every DSP, SMuFL, MIDI, Patchbay, and pedagogy parameter via Pro Mode or per-module Advanced drawers.
- Eliminates silent data loss, invisible recordings, frozen meters, and accessibility regressions.

### Negative / Trade-offs
- Requires updating widget tests that assumed `conservatoryPro` as the initial state or asserted legacy icon IDs.
- Splitting oversized presentation files (`tuner_screen.dart`, `vocal_autotune_modal.dart`, `home_dashboard_screen.dart`, `practice_report_modal.dart`) adds small focused widget part/helper files under each feature's `presentation/` directory.
