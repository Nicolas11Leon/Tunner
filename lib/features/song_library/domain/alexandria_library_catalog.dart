import 'dart:convert';
import 'dart:io';

import '../../instrument/domain/bass_studio_engine.dart';
import '../../instrument/domain/drums_studio_engine.dart';
import '../../instrument/domain/guitar_studio_engine.dart';
import '../../instrument/domain/piano_studio_engine.dart';
import 'sequence_lossless_codec.dart';

/// Descriptor for a multi-instrument song/riff preset in Tunner's Alexandria Library.
class AlexandriaSongPreset {
  final String id;
  final String title;
  final String genre;
  final double bpm;
  final List<String> chords;
  final GuitarStrumPattern guitarPattern;
  final PianoCompPattern pianoPattern;
  final BassGroovePattern bassPattern;
  final DrumGroovePreset drumPreset;

  const AlexandriaSongPreset({
    required this.id,
    required this.title,
    required this.genre,
    required this.bpm,
    required this.chords,
    required this.guitarPattern,
    required this.pianoPattern,
    required this.bassPattern,
    required this.drumPreset,
  });

  /// Materializes the 4-instrument [AlexandriaSongDocument] using Pure Dart studio engines.
  AlexandriaSongDocument buildDocument() {
    return AlexandriaSongDocument(
      id: id,
      title: title,
      genre: genre,
      bpm: bpm,
      chordProgression: chords,
      tracks: {
        'guitar': GuitarStudioEngine.progressionToMeasures(
          chords: chords,
          pattern: guitarPattern,
        ),
        'piano': PianoStudioEngine.progressionToMeasures(
          chords: chords,
          pattern: pianoPattern,
        ),
        'bass': BassStudioEngine.progressionToMeasures(
          chords: chords,
          pattern: bassPattern,
        ),
        'drums': DrumsStudioEngine.patternToMeasures(
          pattern: DrumsStudioEngine.presetPattern(drumPreset),
          bars: chords.length,
        ),
      },
    );
  }
}

/// Canonical Alexandria Library of multi-instrument songs & fast studio riffs.
///
/// Stores full 4-track scores (Guitar, Piano, Bass, Drums) compressed via
/// [SymbolicSequenceCodec] into compact `.tunner.seq` files.
class AlexandriaLibraryCatalog {
  const AlexandriaLibraryCatalog._();

  static const List<AlexandriaSongPreset> presets = [
    AlexandriaSongPreset(
      id: 'alex_rock_anthem',
      title: 'Classic Rock Riff I-V-vi-IV',
      genre: 'Rock',
      bpm: 118.0,
      chords: ['C', 'G', 'Am', 'F', 'C', 'G', 'Am', 'F'],
      guitarPattern: GuitarStrumPattern.downStrum,
      pianoPattern: PianoCompPattern.blockChord,
      bassPattern: BassGroovePattern.rootEighths,
      drumPreset: DrumGroovePreset.rockBasic,
    ),
    AlexandriaSongPreset(
      id: 'alex_pop_four_floor',
      title: 'Pop Dance Progression',
      genre: 'Pop',
      bpm: 124.0,
      chords: ['Am', 'F', 'C', 'G', 'Am', 'F', 'C', 'G'],
      guitarPattern: GuitarStrumPattern.upStrum,
      pianoPattern: PianoCompPattern.brokenArpeggio,
      bassPattern: BassGroovePattern.octaveBounce,
      drumPreset: DrumGroovePreset.popFourOnFloor,
    ),
    AlexandriaSongPreset(
      id: 'alex_funk_pocket',
      title: 'Funk Syncopated Pocket',
      genre: 'Funk',
      bpm: 104.0,
      chords: ['Em', 'A', 'Em', 'A', 'Em', 'G', 'A', 'Em'],
      guitarPattern: GuitarStrumPattern.upStrum,
      pianoPattern: PianoCompPattern.blockChord,
      bassPattern: BassGroovePattern.funkSyncopated,
      drumPreset: DrumGroovePreset.funkGroove,
    ),
    AlexandriaSongPreset(
      id: 'alex_bossa_sunset',
      title: 'Bossa Nova Sunset',
      genre: 'Latin / Bossa',
      bpm: 132.0,
      chords: ['Dm', 'G7', 'C', 'Am', 'Dm', 'G7', 'C', 'C'],
      guitarPattern: GuitarStrumPattern.arpeggioPima,
      pianoPattern: PianoCompPattern.brokenArpeggio,
      bassPattern: BassGroovePattern.walkingQuarter,
      drumPreset: DrumGroovePreset.latinBossa,
    ),
    AlexandriaSongPreset(
      id: 'alex_folk_campfire',
      title: 'Acoustic Folk Ballad',
      genre: 'Folk',
      bpm: 96.0,
      chords: ['G', 'D', 'Em', 'C', 'G', 'D', 'C', 'G'],
      guitarPattern: GuitarStrumPattern.folkBallad,
      pianoPattern: PianoCompPattern.albertiBass,
      bassPattern: BassGroovePattern.walkingQuarter,
      drumPreset: DrumGroovePreset.rockBasic,
    ),
    AlexandriaSongPreset(
      id: 'alex_blues_turnaround',
      title: '12-Bar Blues Riff in E',
      genre: 'Blues',
      bpm: 100.0,
      chords: ['E', 'E', 'E', 'E', 'A', 'A', 'E', 'E', 'B7', 'A', 'E', 'B7'],
      guitarPattern: GuitarStrumPattern.downStrum,
      pianoPattern: PianoCompPattern.blockChord,
      bassPattern: BassGroovePattern.walkingQuarter,
      drumPreset: DrumGroovePreset.jazzSwing,
    ),
    AlexandriaSongPreset(
      id: 'alex_jazz_ii_v_i',
      title: 'Jazz ii-V-I Standard',
      genre: 'Jazz',
      bpm: 138.0,
      chords: ['Dm', 'G7', 'C', 'Am', 'Dm', 'G7', 'C', 'C7'],
      guitarPattern: GuitarStrumPattern.arpeggioPima,
      pianoPattern: PianoCompPattern.brokenArpeggio,
      bassPattern: BassGroovePattern.walkingQuarter,
      drumPreset: DrumGroovePreset.jazzSwing,
    ),
    AlexandriaSongPreset(
      id: 'alex_minor_ballad',
      title: 'Andalusian Minor Cadence',
      genre: 'Acoustic',
      bpm: 92.0,
      chords: ['Am', 'G', 'F', 'E', 'Am', 'G', 'F', 'E'],
      guitarPattern: GuitarStrumPattern.arpeggioPima,
      pianoPattern: PianoCompPattern.albertiBass,
      bassPattern: BassGroovePattern.rootEighths,
      drumPreset: DrumGroovePreset.rockBasic,
    ),
  ];

  /// Exports all presets as `.tunner.seq` files plus `manifest.json` into [targetDir].
  static Map<String, dynamic> exportCatalogToDirectory(Directory targetDir) {
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }

    final entries = <Map<String, dynamic>>[];
    int totalCompressedBytes = 0;
    int totalEquivalentWavBytes = 0;

    for (final preset in presets) {
      final doc = preset.buildDocument();
      final encoded = SymbolicSequenceCodec.encodeSong(doc);
      final fileName = '${preset.id}.tunner.seq';
      final file = File('${targetDir.path}${Platform.pathSeparator}$fileName');
      file.writeAsBytesSync(encoded.bytes, flush: true);

      totalCompressedBytes += encoded.stats.compressedBytes;
      totalEquivalentWavBytes += encoded.stats.originalBytes;

      entries.add({
        'id': preset.id,
        'title': preset.title,
        'genre': preset.genre,
        'bpm': preset.bpm,
        'file': fileName,
        'compressedBytes': encoded.stats.compressedBytes,
        'equivalentWavBytes': encoded.stats.originalBytes,
        'compressionRatio': encoded.stats.compressionRatio,
        'uniqueMotifs': encoded.stats.predictorOrder,
      });
    }

    final manifest = {
      'library': 'Tunner Alexandria Sequence Library',
      'songCount': entries.length,
      'totalCompressedBytes': totalCompressedBytes,
      'totalEquivalentWavBytes': totalEquivalentWavBytes,
      'overallCompressionRatio': totalCompressedBytes == 0
          ? 0.0
          : totalEquivalentWavBytes / totalCompressedBytes,
      'songs': entries,
    };

    final manifestFile = File(
      '${targetDir.path}${Platform.pathSeparator}manifest.json',
    );
    manifestFile.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(manifest),
      flush: true,
    );

    return manifest;
  }
}
