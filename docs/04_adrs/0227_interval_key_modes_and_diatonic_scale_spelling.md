# ADR 0227: Interval, Key con Modos y Deletreo Diatonico Contextual de Scale

- **Status:** Approved
- **Date:** 2026-12-02
- **Author:** Tunner Core Team
- **Associated Issue:** #332 (A2-US-3.2)

## Context

Following the introduction of `SpelledPitch` and `PitchConverter` (ADR 0225) and canonical PPQ 960 timing with `KeyMode` / `KeyMap` (ADR 0226), `lib/core/domain/theory/` still lacked pure domain models for intervals (`Interval`), tonal keys (`Key`), and scales (`Scale`).

Without tonal context, `SpelledPitch.fromMidi` and `PitchConverter.midiToSpn` rely on fixed chromatic sharp/flat lookup templates (`_sharpChromaticTemplate` / `_flatChromaticTemplate`). That approach fails on flat keys, sharp enharmonic degrees, and double accidentals:
- `Cb` major requires `Cb, Db, Eb, Fb, Gb, Ab, Bb` rather than `B` or `E` naturals.
- `F#` major requires `E#` on degree 7 rather than `F` natural.
- `G#` harmonic minor requires `F##` on degree 7 rather than `G` natural.
- `KeyChange.tonicName` in `key_map.dart` previously checked only major vs. minor-like modes using static lookup maps, returning incorrect tonics for ecclesiastical modes (`dorian`, `phrygian`, `lydian`, `mixolydian`, `locrian`).

## Decision

1. **Vector-Based `Interval(diatonicSteps, semitones)` Model:**
   Model musical intervals as signed pairs `(diatonicSteps, semitones)` forming an abelian group under `+`, `-`, and unary `-`. Derive `IntervalQuality` (`P`, `M`, `m`, `A`, `d`, `AA`, `dd`) mathematically from the chromatic delta against the baseline major/perfect interval vector `[0, 2, 4, 5, 7, 9, 11]`, support harmonic inversion within the minimal enclosing octave `m = max(1, ceil(|diatonicSteps| / 7))`, and implement `SpelledPitch` transposition using floor division on `diatonicStep`:
   - `targetDiatonic = pitch.diatonicStep + diatonicSteps`
   - `targetOctave = floorDiv(targetDiatonic, 7)`
   - `targetStep = PitchStep.fromDiatonicIndex(targetDiatonic)`
   - `targetAlter = (pitch.midi + semitones) - ((targetOctave + 1) * 12 + targetStep.naturalSemitone)`

2. **Reuse `KeyMode` from `key_map.dart` Without Symbol Duplication:**
   Extend `KeyMode` in `key_map.dart` cleanly with `ionian` (`major`) and `aeolian` (`minor`) aliases and delegate `KeyChange.tonicName` to `Key.fromFifths(fifths, mode).tonicName`, avoiding symbol collisions in `theory.dart`.

3. **Algebraic Line-of-Fifths `Key(tonic, mode)` and Contextual `spell(pitchClass)`:**
   Compute `fifths` algebraically via `naturalFifths(step) + 7 * alter + modeFifthsOffset(mode)`, with `naturalFifths` mapping `(F, C, G, D, A, E, B) -> (-1, 0, 1, 2, 3, 4, 5)` and exact inverse `Key.fromFifths`. Implement `Key.transpose(Interval)` and `Key.spell(pitchClass)` / `Key.spellMidi(midi)` by prioritizing exact diatonic degrees of the key first and resolving chromatic pitch classes by nearest distance to the key's tonal center `fifths + 2` on the line of fifths.

4. **Diatonic `Scale` Spelling Without Hardcoded Sharp Tables:**
   Construct `Scale` from `Key` or `SpelledPitch` using the invariant diatonic spelling equations:
   - `letter = (tonicLetter + degree) mod 7`
   - `alter = semitones - naturalSemitones(letter)` (with octave carry in `SpelledPitch` coordinates).

## Consequences

- **Positive:** Guarantees exact enharmonic spelling across all 30 standard key signatures and all 9 modes (270 key-mode combinations) with zero hardcoded sharp/flat tables.
- **Positive:** Preserves 100% Pure Dart compliance in `lib/core/domain/theory/` with $O(1)$ arithmetic and full `strict-casts` / `strict-inference` / `strict-raw-types` adherence.
- **Positive:** Eliminates the modal tonic bug in `KeyChange.tonicName` while preserving backward compatibility of `KeyMap` JSON serialization.
- **Trade-off:** Chromatic alterations beyond double sharps/flats (`|alter| > 2`) continue to throw `RangeError` in `SpelledPitch`, keeping the notation domain bounded to canonical SMuFL/MusicXML accidentals.
