# ADR 0226: Canonical PPQ 960 Timing Core, Unified ticksToMs, and Reversible Project Migration

- **Status:** Approved
- **Date:** 2026-12-02
- **Author:** Tunner Core Team
- **Associated Issue:** #334 (A2-US-3.4)

## Context

The v2 forensic audit (`TH-02`, `DSP-11`, `DSP-12`, `SYN-15`, `SEC-05`) identified four systemic timing and persistence defects across Tunner:
1. `TimeSignature.totalTicks` in `score_tree.dart` used `numerator * (16 ~/ denominator)` on an integer 1/16th-note grid. Any time signature with denominator 32 (such as `4/32`) collapsed to `0` ticks, and triplets, quintuplets, 32nd notes (`fusas`), double-dotted durations, additive meters (`3+2+2/8`), explicit compound beats (dotted quarter in `6/8`, `9/8`, `12/8`), and anacrusis measures could not be represented accurately.
2. Metronome services, score playback, offline WAV synthesis, live/offline transcription engines, DSL duration helpers, and MIDI export/import each computed milliseconds or microseconds per tick independently with duplicated inline formulas (`60000.0 / bpm`, `15000.0 / bpm`, `60000000 / bpm`), preventing unified `TempoMap` support.
3. `HierarchicalScore` and `.tunner` project containers (`manifest.json` and `TUNP` binary packages) lacked a `schemaVersion` field for deterministic, reversible migrations.

## Decision

1. **Adopt `ppq = 960` in Pure Dart (`lib/core/domain/theory/`):**
   - Because $960 = 2^6 \times 3 \times 5$, one quarter note divides cleanly into integer ticks for `{2, 3, 4, 5, 6, 8, 10, 12, 15, 16, 32}` (plus 64 and 128).
   - Name the duration value object `MusicalDuration` (rather than `Duration`) to avoid shadowing `dart:core.Duration` across Dart and Flutter callers.
   - Support `dots` in `[0..2]` (single and double dot) and arbitrary `TupletRatio(actualNotes, normalNotes)`.
2. **Canonical `TimeSignature`, `TempoMap`, `KeyMap`, `Anacrusis`, and `ticksToMs`:**
   - Support simple, compound (explicit `beatDuration`, defaulting to dotted quarter for `6/8`, `9/8`, `12/8`), denominator-32 meters (`4/32` = `480` ticks), and additive meters (`3+2+2/8` = `3360` ticks with beat durations `[1440, 960, 960]`).
   - Provide `double ticksToMs(int tick, TempoMap tempoMap)` supporting both `step` and `linear` (accelerando/ritardando) tempo segments via closed-form logarithmic integration, plus `msToTicks`.
   - Unify metronome, playback, transcription, synthesis, DSL, and MIDI tempo calculations to call `ticksToMs`.
3. **Versioned Migration (`schemaVersion = 2`) with Reversible `.bak` Backup:**
   - Retain `schemaVersion = 1` (`ticksPerQuarter = 4`) as the default for unmigrated legacy `HierarchicalScore` instances so existing 1/16th-grid consumers remain backward compatible during Phase 3 transition.
   - **Scale Factor Derivation:** Legacy `ticks16` encodes `4` ticks per quarter note (16 ticks per 4/4 whole note), whereas `ppq = 960` encodes `960` ticks per quarter note (3840 ticks per 4/4 whole note). Preserving musical note durations and `ticksToMs` output therefore requires scaling by `960 / 4 = 240` (`ticks960 = ticks16 * 240`), correcting the audit note shorthand `ticks16 * 60` (which used $960/16$ and would erroneously shrink quarter notes to sixteenth notes).
   - Migrate `.tunner` files (both ZIP `PK\x03\x04` and binary `TUNP`) atomically by writing the exact original bytes to `<path>.bak` before replacing the target file, and provide `restoreFromBackup` for full reversibility.

## Consequences

- **Positive:**
  - Exact integer rhythmic arithmetic for triplets, quintuplets, 32nd/64th/128th notes, double-dotted figures, additive meters, and `4/32`.
  - Single source of truth (`ticksToMs`) for temporal calculations across metronome, playback, transcription, and MIDI.
  - Safe, idempotent, and reversible migration path from legacy v1 projects to v2 PPQ 960 projects.
- **Negative / Trade-offs:**
  - Legacy v1 `HierarchicalScore` callers still operate at `ticksPerQuarter = 4` until P3.4 migrates all notation painters and MusicXML/ABC roundtrips; mitigated by `schemaVersion` gating and `HierarchicalScoreMigrator`.
  - Adding `schemaVersion` to `TunnerProjectManifestEntity` and `TunnerProjectPackage` requires defaults (`1` when absent on legacy JSON) to maintain backward compatibility.
