# ADR 0225: Nucleo de Teoria Pura (SpelledPitch y Conversor Canonico Unico)

- **Status:** Approved
- **Date:** 2026-12-02
- **Author:** Tunner Core Team
- **Associated Issue:** #331 (A2-US-3.1)

## Context

In the Tunner codebase, musical pitches were historically represented as untyped `String` values and converted through more than 11 duplicated ad-hoc converters across features and core modules (`CanonicalPitchNotationCodec`, `TunnerDslInterpreter`, `ScorePlaybackCoordinator`, `NoteEntity`, `InstrumentTranspositionService`, `MusicXmlScoreParser`, `MidiScoreParser`, `CanonicalMidiExporter`, `RealSheetMusicPainter`, `CanonicalPdfExporter`, `InstrumentPedagogyAdapterEngine`, and `terminalNoteNameToMidi`).

This duplication caused critical inconsistencies documented in Audit v2 (`TH-01`, `TH-03`, `TH-54`, `TH-57`, `TH-58`):
- Divergent MIDI values for double accidentals such as `C##4` (`62`, `-1`, `null`, or `0.0` Hz depending on call site).
- Missing octave carry on enharmonic boundaries in `ScorePlaybackCoordinator` (`Cb4` mapped to `71` instead of `59`).
- Octave clamping mismatch (`0..8` in `CanonicalPitchNotationCodec` mapping `C9` to `108` vs `120` in `TunnerDslInterpreter`, and inability to represent `C-1` = MIDI `0`).
- Silent fallbacks to `C4` (`60`) or regex integer extraction on malformed strings (e.g. `"H4"` -> `60`, `"Mi bemol 4"` -> `E4`).
- Lack of German pitch notation support (`H`, `B`, `Fis4`, `Es3`).

## Decision

1. **Create Pure Dart Theory Core (`lib/core/domain/theory/`):**
   Establish a dedicated, zero-dependency Pure Dart module (importing only `dart:math`) containing:
   - `PitchStep` and `PitchNotation` enums plus `InvalidPitchFormatException` (extending `FormatException`).
   - `PitchTemperament`: a pure domain representation of 12-tone cents deviation tables, allowing `features/tuner/domain/MusicalTemperament` to implement it without violating the core-to-features isolation boundary (`ARCH-07`).
   - `SpelledPitch(step, alter[-2..+2], octave[-1..9])`: an immutable value object enforcing strict range validation (`alter` in `[-2, 2]`, `octave` in `[-1, 9]`, and `midi` in `[0, 127]`), exposing `midi`, `frequency({double a4 = 440.0, PitchTemperament temperament, int rootKey, bool anchorA4})`, and strict parsing for SPN, Latin solfege, and German notation with explicit `InvalidPitchFormatException` on invalid inputs (never defaulting to `C4`).
   - `PitchConverter`: the single canonical static converter for `String <-> SpelledPitch <-> int midi <-> double frequencyHz <-> cents`, implementing documented formulas:
     - `midi = (octave + 1) * 12 + naturalSemitone(step) + alter`
     - `f = a4 * 2^((midi - 69) / 12) * 2^(centsOffset / 1200)`
     - `continuousMidi = 69 + 12 * log2(f / a4)`
     - `cents = 1200 * log2(f / fRef)`

2. **Disambiguate `B` Between SPN and German Notation:**
   In `PitchNotation.auto`, `'B'` without German inflection is parsed as SPN `B` natural (MIDI `71` in octave `4`), preserving full backward compatibility with English/SPN workflows, while `'H'` and unambiguous German inflections (`-is`, `-isis`, `-es`, `-eses`, `Es`, `As`) are parsed automatically as German notation. Explicit `PitchNotation.german` resolves `'B'` as `Bb` (`alter: -1`, MIDI `70`).

3. **Redirect All Duplicated Converters:**
   Replace duplicated semitone tables, regex parsers, and `440 * 2^((midi - 69) / 12)` calculations across `lib/` with calls to `PitchConverter` and `SpelledPitch`, preserving required public method signatures for downstream stories while unifying runtime behavior.

## Consequences

- **Positive:** Single source of truth for musical pitch representation, parsing, MIDI mapping, and frequency synthesis across DSP, notation, DSL, pedagogy, and MCP modules.
- **Positive:** Eliminates silent `C4` corruption and octave/accidental discrepancies across the entire MIDI `[0, 127]` (`C-1`..`G9`) range.
- **Positive:** Clean architecture boundaries remain strictly enforced (`lib/core/domain/theory/` has zero imports from Flutter, `dart:io`, `dart:isolate`, or `features/`), preparing future extraction into `packages/tunner_core`.
- **Trade-off:** Callers relying on legacy tolerant behavior (such as `CanonicalPitchNotationCodec.parseOrDefault` for exporters) remain isolated at explicit boundary adapters while strict `SpelledPitch.parse` and `PitchConverter.noteNameToMidi` fail fast on invalid input.
