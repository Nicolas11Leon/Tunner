import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../transcription/domain/unified_transcription_pipeline.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import 'autotune_config_entity.dart';

/// Metadata resumen de la conversión de una toma vocal a partitura editable.
class VocalScoreConversionResult {
  final SongPackage package;
  final int totalNotes;
  final double averageCentsError;
  final int autoTunedNotesCount;

  const VocalScoreConversionResult({
    required this.package,
    required this.totalNotes,
    required this.averageCentsError,
    required this.autoTunedNotesCount,
  });
}

/// Motor de conversión de tomas vocales a partituras y edición de tono tipo Melodyne.
class VocalScoreConverter {
  final UnifiedTranscriptionPipeline _pipeline;

  const VocalScoreConverter({
    UnifiedTranscriptionPipeline pipeline = const UnifiedTranscriptionPipeline(
      ticksPerQuarter: theory.legacyTicksPerQuarter,
    ),
  }) : _pipeline = pipeline;

  /// Convierte un buffer WAV completo a un [SongPackage] usando el pipeline unificado.
  VocalScoreConversionResult convertWavBytesToScore({
    required Uint8List wavBytes,
    String title = 'Toma Vocal Afinada',
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    final validBpm = (bpm > 30 && bpm < 320) ? bpm : 120;
    final result = _pipeline.transcribeWavBytes(
      wavBytes: wavBytes,
      title: title,
      bpm: validBpm,
      timeSignature: timeSignature,
    );

    final package = SongPackage(
      id: 'vocal_take_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      composer: 'Vocal Suite Melodyne Mode',
      genre: MusicGenre.contemporary,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: validBpm,
      score: result.score,
      tracks: const [],
    );

    return VocalScoreConversionResult(
      package: package,
      totalNotes: result.totalNotes,
      averageCentsError: result.averageCentsError,
      autoTunedNotesCount: result.autoTunedNotesCount,
    );
  }

  /// Convierte una pista de muestras [TimedPitchSample] de una toma grabada a un [SongPackage].
  VocalScoreConversionResult convertTrackToScore({
    required List<TimedPitchSample> pitchTrack,
    String title = 'Toma Vocal Afinada',
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    bool preferCorrectedPitch = false,
  }) {
    final validBpm = (bpm > 30 && bpm < 320) ? bpm : 120;
    final result = _pipeline.transcribePitchTrack(
      pitchTrack: pitchTrack,
      title: title,
      bpm: validBpm,
      timeSignature: timeSignature,
      preferCorrectedPitch: preferCorrectedPitch,
    );

    final package = SongPackage(
      id: 'vocal_take_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      composer: 'Vocal Suite Melodyne Mode',
      genre: MusicGenre.contemporary,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: validBpm,
      score: result.score,
      tracks: const [],
    );

    return VocalScoreConversionResult(
      package: package,
      totalNotes: result.totalNotes,
      averageCentsError: result.averageCentsError,
      autoTunedNotesCount: result.autoTunedNotesCount,
    );
  }

  /// Cuantiza todas las notas de un [SongPackage] a los grados exactos de la escala modal configurada (Melodyne 1-Tap Snap).
  SongPackage snapToScale({
    required SongPackage package,
    required int rootKey, // 0 = Do, 1 = Do#, ..., 11 = Si
    required VocalScaleType scaleType,
  }) {
    final scaleIntervals = scaleType.intervals;
    final inScalePitches = scaleIntervals
        .map((i) => (rootKey + i) % 12)
        .toSet();

    final updatedMeasures = <MeasureEntity>[];

    for (final measure in package.score.measures) {
      final updatedNotes = <HierarchicalNote>[];
      for (final note in measure.notes) {
        if (note.isRest || note.noteName.isEmpty || note.noteName == '--') {
          updatedNotes.add(note);
          continue;
        }

        final freq = NoteEntity.frequencyForNote(note.noteName);
        if (freq <= 0.0) {
          updatedNotes.add(note);
          continue;
        }

        final entity = NoteEntity.fromFrequency(freq);
        final currentPitchClass = entity.midiNumber % 12;

        if (inScalePitches.contains(currentPitchClass)) {
          updatedNotes.add(note);
          continue;
        }

        // Encontrar el grado de la escala más cercano
        int closestDistance = 999;
        int targetPitchClass = currentPitchClass;

        for (final validClass in inScalePitches) {
          // Distancia circular en el círculo de semitonos
          int diff = (validClass - currentPitchClass).abs();
          if (diff > 6) diff = 12 - diff;
          if (diff < closestDistance) {
            closestDistance = diff;
            targetPitchClass = validClass;
          }
        }

        // Calcular nuevo número MIDI preservando la octava
        final semitoneDelta = (targetPitchClass - currentPitchClass);
        final normalizedDelta = semitoneDelta > 6
            ? semitoneDelta - 12
            : (semitoneDelta < -6 ? semitoneDelta + 12 : semitoneDelta);
        final newMidi = (entity.midiNumber + normalizedDelta).clamp(
          theory.SpelledPitch.minMidi,
          theory.SpelledPitch.maxMidi,
        );

        final newFullNoteName = theory.PitchConverter.midiToSolfege(newMidi);

        updatedNotes.add(
          HierarchicalNote.note(
            startTick: note.startTick,
            durationTicks: note.durationTicks,
            noteName: newFullNoteName,
          ),
        );
      }

      updatedMeasures.add(
        MeasureEntity(
          index: measure.index,
          timeSignature: measure.timeSignature,
          notes: List.unmodifiable(updatedNotes),
        ),
      );
    }

    final newScore = HierarchicalScore(
      title: package.score.title,
      baseBpm: package.score.baseBpm,
      measures: List.unmodifiable(updatedMeasures),
    );

    return package.copyWith(score: newScore);
  }
}
