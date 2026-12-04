import 'dart:math' as math;

import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';

import '../../guided_lessons/domain/instrument_pedagogy_adapter_engine.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import 'ensemble_decomposition_entities.dart';
import 'fft_polyphonic_instrument_decomposer.dart';
import 'melody_notation_parser.dart';

class _MidiNoteSliceEntry {
  final int midi;
  final int durationTicks;
  const _MidiNoteSliceEntry({required this.midi, required this.durationTicks});
}

/// Helper puro de descomposición polifónica por FFT, reparto por tesitura/transposición
/// y biblioteca pregrabada de ritmos de bajo.
class EnsembleDecompositionHelper {
  const EnsembleDecompositionHelper._();

  static final FftPolyphonicInstrumentDecomposer _fftDecomposer =
      FftPolyphonicInstrumentDecomposer();
  static const InstrumentPedagogyAdapterEngine _adapter =
      InstrumentPedagogyAdapterEngine();

  static final List<SongPackage> _precomputedRhythmBassLibrary =
      _buildPrerecordedRhythmBassLibrary();

  static List<SongPackage> getPrerecordedRhythmBassLibrary() =>
      List<SongPackage>.from(_precomputedRhythmBassLibrary);

  static SongPackage decomposeAudioSamplesWithFft({
    required String title,
    required String composer,
    required List<double> samples,
    double sampleRate = 44100.0,
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    List<EnsembleSlotEntity> slots = const [],
    double a4Ref = 440.0,
  }) {
    final measures = _fftDecomposer.decomposeSamplesToMeasures(
      samples: samples,
      sampleRate: sampleRate,
      bpm: bpm,
      timeSignature: timeSignature,
      a4Ref: a4Ref,
    );
    return decomposeForInstruments(
      title: title,
      composer: composer,
      bpm: bpm,
      timeSignature: timeSignature,
      measures: measures,
      slots: slots,
    );
  }

  static SongPackage decomposeForInstruments({
    required String title,
    required String composer,
    required int bpm,
    required TimeSignature timeSignature,
    required List<MeasureEntity> measures,
    required List<EnsembleSlotEntity> slots,
    MusicGenre genre = MusicGenre.contemporary,
    SongDifficulty difficulty = SongDifficulty.intermediate,
    bool transposeWrittenParts = true,
  }) {
    final safeBpm = bpm.clamp(20, 300);
    final safeTitle = title.trim().isEmpty
        ? 'Obra Personalizada'
        : title.trim();
    final effectiveSlots = slots.isNotEmpty
        ? slots
        : EnsemblePresetEntity.standardPresets.first.slots;

    final normalizedMeasures = measures
        .map(
          (m) => padUncoveredTicksWithRests(m.notes, m.index, m.timeSignature),
        )
        .toList(growable: false);

    final tracks = <AudioTrack>[];
    final stemScores = <String, HierarchicalScore>{};
    final parts = <InstrumentPartEntity>[];

    int harmonyCounter = 0;
    for (final slot in effectiveSlots) {
      final inst = slot.instrument;
      final isHarmonySlot = slot.role == EnsembleVoiceRole.innerHarmony;
      final harmonyOrdinal = isHarmonySlot ? harmonyCounter++ : 0;

      final partMeasures = <MeasureEntity>[];
      for (final measure in normalizedMeasures) {
        final Map<int, List<_MidiNoteSliceEntry>> slices = {};
        for (final note in measure.notes) {
          if (note.isRest || note.noteName.isEmpty) continue;
          final midi = _adapter.noteNameToMidi(note.noteName);
          if (midi == null) continue;
          slices
              .putIfAbsent(note.startTick, () => [])
              .add(
                _MidiNoteSliceEntry(
                  midi: midi,
                  durationTicks: note.durationTicks,
                ),
              );
        }

        final outNotes = <HierarchicalNote>[];
        final sortedTicks = slices.keys.toList()..sort();

        for (final tick in sortedTicks) {
          final slice = slices[tick]!..sort((a, b) => a.midi.compareTo(b.midi));
          final minEntry = slice.first;
          final maxEntry = slice.last;

          if (slot.role == EnsembleVoiceRole.fullPolyphonic) {
            for (final entry in slice) {
              final writtenMidi = transposeWrittenParts
                  ? entry.midi - inst.transpositionSemitones
                  : entry.midi;
              outNotes.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: entry.durationTicks,
                  noteName: _adapter.midiToNoteName(writtenMidi),
                ),
              );
            }
            if (slice.every((e) => e.midi >= 60) && tick == sortedTicks.first) {
              int bassMidi = minEntry.midi;
              while (bassMidi >= 60) {
                bassMidi -= 12;
              }
              while (bassMidi < 36) {
                bassMidi += 12;
              }
              outNotes.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: minEntry.durationTicks,
                  noteName: _adapter.midiToNoteName(bassMidi),
                ),
              );
            }
          } else if (slot.role == EnsembleVoiceRole.sopranoLead) {
            final ranged = _adapter.shiftMidiToInstrumentRange(
              maxEntry.midi,
              inst,
            );
            final written = transposeWrittenParts
                ? ranged - inst.transpositionSemitones
                : ranged;
            outNotes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: maxEntry.durationTicks,
                noteName: _adapter.midiToNoteName(written),
              ),
            );
          } else if (slot.role == EnsembleVoiceRole.bassLine) {
            int targetConcertMidi = minEntry.midi;
            if (slice.length == 1 && targetConcertMidi >= 60) {
              while (targetConcertMidi >= 60) {
                targetConcertMidi -= 12;
              }
            }
            final ranged = _adapter.shiftMidiToInstrumentRange(
              targetConcertMidi,
              inst,
            );
            final written = transposeWrittenParts
                ? ranged - inst.transpositionSemitones
                : ranged;
            outNotes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: minEntry.durationTicks,
                noteName: _adapter.midiToNoteName(written),
              ),
            );
          } else {
            int targetConcertMidi;
            if (slice.length >= 3) {
              final innerList = slice.sublist(1, slice.length - 1);
              targetConcertMidi =
                  innerList[harmonyOrdinal % innerList.length].midi;
            } else if (slice.length == 2) {
              targetConcertMidi = minEntry.midi;
            } else {
              targetConcertMidi =
                  maxEntry.midi - (harmonyOrdinal.isEven ? 4 : 7);
            }
            final ranged = _adapter.shiftMidiToInstrumentRange(
              targetConcertMidi,
              inst,
            );
            final written = transposeWrittenParts
                ? ranged - inst.transpositionSemitones
                : ranged;
            outNotes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: maxEntry.durationTicks,
                noteName: _adapter.midiToNoteName(written),
              ),
            );
          }
        }

        partMeasures.add(
          padUncoveredTicksWithRests(
            outNotes,
            measure.index,
            measure.timeSignature,
          ),
        );
      }

      final partScore = HierarchicalScore(
        title: '$safeTitle - ${inst.name}',
        baseBpm: safeBpm,
        measures: partMeasures,
      );

      tracks.add(
        AudioTrack(
          id: slot.slotId,
          title: inst.name,
          instrumentIcon: inst.clef == InstrumentClef.grandStaff
              ? 'piano'
              : 'music_note',
          volume: slot.role == EnsembleVoiceRole.sopranoLead ? 0.90 : 0.78,
        ),
      );
      stemScores[slot.slotId] = partScore;
      parts.add(
        InstrumentPartEntity(
          partId: slot.slotId,
          instrumentId: inst.id,
          instrumentName: inst.name,
          clef: inst.clef,
          transpositionSemitones: inst.transpositionSemitones,
          role: slot.role,
          score: partScore,
        ),
      );
    }

    return SongPackage(
      id: 'ensemble_${DateTime.now().millisecondsSinceEpoch}',
      title: safeTitle,
      composer: composer.trim().isEmpty ? 'Compositor Local' : composer.trim(),
      genre: genre,
      difficulty: difficulty,
      defaultBpm: safeBpm,
      tracks: tracks,
      score: HierarchicalScore(
        title: safeTitle,
        baseBpm: safeBpm,
        measures: normalizedMeasures,
      ),
      stemScores: stemScores,
      instrumentParts: parts,
    );
  }

  static List<SongPackage> _buildPrerecordedRhythmBassLibrary() {
    const rhythmSlots = [
      EnsembleSlotEntity(
        slotId: 'bass_groove',
        instrument: InstrumentProfileEntity.electricBass,
        role: EnsembleVoiceRole.bassLine,
      ),
      EnsembleSlotEntity(
        slotId: 'piano_comp',
        instrument: InstrumentProfileEntity.grandPiano,
        role: EnsembleVoiceRole.fullPolyphonic,
      ),
    ];

    return [
      buildCuratedPackageFromNotation(
        id: 'rhythm_rock_pop_8th',
        title: 'Rock / Pop 4/4 (Driving 8th Bass)',
        composer: 'Patron Ritmico Tunner',
        genre: MusicGenre.contemporary,
        difficulty: SongDifficulty.beginner,
        bpm: 120,
        timeSignature: TimeSignature.commonTime44,
        notation:
            'Mi2:2 Mi2:2 Mi2:2 Mi2:2 Sol2:2 Sol2:2 La2:2 La2:2 & [Mi4,Sol#4,Si4]:8 [La4,Do#5,Mi5]:8 | Do3:2 Do3:2 Do3:2 Do3:2 Re3:2 Re3:2 Si2:2 Si2:2 & [Do4,Mi4,Sol4]:8 [Re4,Fa#4,La4]:8',
        slots: rhythmSlots,
      ),
      buildCuratedPackageFromNotation(
        id: 'rhythm_salsa_tumbao',
        title: 'Salsa / Tumbao Latino (Bajo Sincopado)',
        composer: 'Patron Ritmico Tunner',
        genre: MusicGenre.traditional,
        difficulty: SongDifficulty.intermediate,
        bpm: 96,
        timeSignature: TimeSignature.commonTime44,
        notation:
            'Do3:6 Sol2:2 _:4 Sol2:4 & [Do4,Mi4,Sol4]:4 _:2 [Re4,Fa4,La4]:2 _:4 [Sol4,Si4,Re5]:4 | Fa2:6 Do3:2 _:4 Do3:4 & [Fa4,La4,Do5]:4 _:2 [Sol4,Si4,Re5]:2 _:4 [Do4,Mi4,Sol4]:4',
        slots: rhythmSlots,
      ),
      buildCuratedPackageFromNotation(
        id: 'rhythm_bossa_nova',
        title: 'Bossa Nova / Samba (Tónica y Quinta)',
        composer: 'Patron Ritmico Tunner',
        genre: MusicGenre.jazz,
        difficulty: SongDifficulty.intermediate,
        bpm: 128,
        timeSignature: TimeSignature.commonTime44,
        notation:
            'Do3:6 Sol2:2 Sol2:4 Do3:4 & [Mi4,Sol4,Si4]:6 [Mi4,Sol4,Si4]:4 _:6 | Re3:6 La2:2 Sol2:6 Do3:2 & [Fa4,La4,Do5]:6 [Fa4,Sol4,Si4]:4 _:6',
        slots: rhythmSlots,
      ),
      buildCuratedPackageFromNotation(
        id: 'rhythm_reggaeton_dembow',
        title: 'Reggaeton / Dembow (Beat de Bajo Tresillo)',
        composer: 'Patron Ritmico Tunner',
        genre: MusicGenre.contemporary,
        difficulty: SongDifficulty.beginner,
        bpm: 94,
        timeSignature: TimeSignature.commonTime44,
        notation:
            'La2:6 Mi2:2 La2:4 Mi2:4 & [La3,Do4,Mi4]:6 [La3,Do4,Mi4]:2 [Mi4,Sol4,Si4]:4 _:4 | Fa2:6 Do2:2 Sol2:4 Re2:4 & [Fa3,La3,Do4]:6 [Sol3,Si3,Re4]:2 [Sol3,Si3,Re4]:4 _:4',
        slots: rhythmSlots,
      ),
      buildCuratedPackageFromNotation(
        id: 'rhythm_jazz_walking_bass',
        title: 'Jazz Walking Bass (II - V - I)',
        composer: 'Patron Ritmico Tunner',
        genre: MusicGenre.jazz,
        difficulty: SongDifficulty.intermediate,
        bpm: 132,
        timeSignature: TimeSignature.commonTime44,
        notation:
            'Re2:4 Fa2:4 La2:4 Do3:4 & [Fa4,La4,Do5,Mi5]:8 [Fa4,Sol4,Si4,Re5]:8 | Sol2:4 Si2:4 Re3:4 Do3:4 & [Mi4,Sol4,Si4,Re5]:16',
        slots: rhythmSlots,
      ),
      buildCuratedPackageFromNotation(
        id: 'rhythm_funk_slap',
        title: 'Funk / Slap Groove (Octavas en Semicorcheas)',
        composer: 'Patron Ritmico Tunner',
        genre: MusicGenre.contemporary,
        difficulty: SongDifficulty.advanced,
        bpm: 112,
        timeSignature: TimeSignature.commonTime44,
        notation:
            'Mi2:2 Mi3:2 _:2 Mi2:2 Sol2:4 La2:4 & [Mi4,Sol4,Si4,Re5]:4 _:4 [Mi4,Sol4,Si4,Re5]:2 _:6 | Mi2:2 Mi3:2 _:2 Re3:2 Do3:4 Si2:4 & [Re4,Fa#4,La4]:4 _:4 [Do4,Mi4,Sol4]:4 _:4',
        slots: rhythmSlots,
      ),
      buildCuratedPackageFromNotation(
        id: 'rhythm_waltz_34',
        title: 'Vals Clasico 3/4 (Bajo en Pulso 1)',
        composer: 'Patron Ritmico Tunner',
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.beginner,
        bpm: 116,
        timeSignature: TimeSignature.waltzTime34,
        notation:
            'Do2:4 [Sol3,Do4,Mi4]:4 [Sol3,Do4,Mi4]:4 | Sol2:4 [Si3,Re4,Fa4]:4 [Si3,Re4,Fa4]:4',
        slots: rhythmSlots,
      ),
    ];
  }

  static SongPackage buildCuratedPackageFromNotation({
    required String id,
    required String title,
    required String composer,
    required MusicGenre genre,
    required SongDifficulty difficulty,
    required int bpm,
    required TimeSignature timeSignature,
    required String notation,
    required List<EnsembleSlotEntity> slots,
  }) {
    final measures = MelodyNotationParser.parseMelodyText(
      notation,
      timeSignature,
    );
    return decomposeForInstruments(
      title: title,
      composer: composer,
      bpm: bpm,
      timeSignature: timeSignature,
      measures: measures,
      slots: slots,
      genre: genre,
      difficulty: difficulty,
    ).copyWith(id: id);
  }

  static MeasureEntity padUncoveredTicksWithRests(
    List<HierarchicalNote> notes,
    int measureIndex,
    TimeSignature timeSignature,
  ) {
    final totalTicks = math.max(1, timeSignature.totalTicks);
    final occupied = List<bool>.filled(totalTicks, false);
    for (final n in notes) {
      final start = n.startTick.clamp(0, totalTicks - 1);
      final end = (n.startTick + n.durationTicks).clamp(start + 1, totalTicks);
      for (int t = start; t < end; t++) {
        occupied[t] = true;
      }
    }

    final result = List<HierarchicalNote>.from(notes);
    int cursor = 0;
    while (cursor < totalTicks) {
      if (occupied[cursor]) {
        cursor++;
        continue;
      }
      int gapStart = cursor;
      while (cursor < totalTicks && !occupied[cursor]) {
        cursor++;
      }
      result.add(
        HierarchicalNote.rest(
          startTick: gapStart,
          durationTicks: cursor - gapStart,
        ),
      );
    }

    result.sort((a, b) => a.startTick.compareTo(b.startTick));
    return MeasureEntity(
      index: measureIndex,
      timeSignature: timeSignature,
      notes: result,
    );
  }
}
