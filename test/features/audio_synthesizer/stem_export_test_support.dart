import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_stem_export_persistence_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_audio_synthesizer.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_export_entity.dart';
import 'package:tunner/features/mixer/domain/mixer_track_entity.dart';
import 'package:tunner/features/score_editor/presentation/score_editor_controller.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/data/midi_score_parser.dart';
import 'package:tunner/features/universal_importer/data/universal_score_importer_service.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';

/// Negras por minuto de las pruebas: 2 s por negra separan bien las notas.
const testBpm = 30;
const testSampleRate = 22050;
const _quarterSeconds = 60.0 / testBpm;

/// Nota esperada, con el tiempo en negras desde el principio.
typedef Expected = ({double start, double length, int midi});

int midiOf(HierarchicalNote n) =>
    n.midiPitch ?? CanonicalMidiExporter.noteNameToMidiPitch(n.noteName);

/// Notas escritas en [score] que cumplen [where], subidas [shift] semitonos.
List<Expected> written(
  HierarchicalScore score, {
  bool Function(HierarchicalNote)? where,
  int shift = 0,
}) {
  final result = <Expected>[];
  var offset = 0.0;
  for (final m in score.measures) {
    for (final n in m.notes) {
      if (n.isRest || n.noteName.isEmpty || n.noteName == '--') continue;
      if (where != null && !where(n)) continue;
      result.add((
        start: offset + n.startTick / m.ticksPerQuarter,
        length: n.durationTicks / m.ticksPerQuarter,
        midi: midiOf(n) + shift,
      ));
    }
    offset += m.expectedTotalTicks / m.ticksPerQuarter;
  }
  return result;
}

/// La misma canción con solo sus primeros [count] compases.
SongPackage firstMeasures(SongPackage p, int count) => p.copyWith(
  score: p.score.copyWith(measures: p.score.measures.take(count).toList()),
);

/// Exporta por el camino de la app, sin metrónomo ni MIDI.
Future<ExportBundleResult> exportFromApp(
  SongPackage package, {
  bool master = false,
}) {
  final controller = ScoreEditorController(
    audioSynthesizer: MemoryAudioSynthesizerService(),
    scoreImporterService: const UniversalScoreImporterService(),
    stemSynthesizer: const StemAudioSynthesizer(),
    exportPersistenceService: const NoOpStemExportPersistenceService(),
    logger: const NoOpStudioLogger(),
    onNotify: () {},
    runInIsolate: false,
  );
  return controller.exportStemsAndMidi(
    activePackage: package,
    mixerConsole: MixerConsoleEntity(
      metronomeTrack: const AudioTrack(
        id: 'metronome',
        title: 'Metrónomo',
        instrumentIcon: 'timer',
        isMuted: true,
      ),
      // Volumen bajo: el limitador de la mezcla no debe distorsionar.
      stems: [for (final t in package.tracks) t.copyWith(volume: 0.2)],
    ),
    bpm: testBpm,
    recordedTake: null,
    config: StemExportConfig(
      sampleRate: testSampleRate,
      includeMasterMixdown: master,
      includeMetronomeTrack: false,
      includeMidiFile: false,
      enableTpdfDither: false,
    ),
  );
}

List<ExportedStemFile> stemsOf(ExportBundleResult r) =>
    r.files.where((f) => f.fileName.startsWith('stem_')).toList();

Float64List samplesOf(ExportedStemFile file) =>
    Float64List.fromList(CanonicalWavCodec.decode(file.bytes).samples);

/// Amplitud en [f] con ventana de Hann (Goertzel).
double _amplitude(Float64List x, int from, int n, double f) {
  final w = 2 * math.pi * f / testSampleRate, c = 2 * math.cos(w);
  double s1 = 0, s2 = 0, g = 0;
  for (var i = 0; i < n; i++) {
    final h = 0.5 - 0.5 * math.cos(2 * math.pi * i / (n - 1));
    g += h;
    final s = x[from + i] * h + c * s1 - s2;
    s2 = s1;
    s1 = s;
  }
  return 2 * math.sqrt(math.max(0, s1 * s1 + s2 * s2 - c * s1 * s2)) / g;
}

/// Notas que suenan en la ventana. A cada nota se le quita lo que explican los
/// armónicos 2 y 3 de las graves: la receta da 0,24 y 0,09, con margen.
Set<int> _notesIn(Float64List x, int from, int n) {
  final a = <int, double>{
    for (var m = 24; m <= 100; m++)
      m: _amplitude(x, from, n, 440.0 * math.pow(2, (m - 69) / 12)),
  };
  final peak = a.values.reduce(math.max);
  if (peak < 1e-4) return {};
  return {
    for (var m = 24; m <= 100; m++)
      // -20 dB: una nota de más también se ve aunque suene floja.
      if (a[m]! > 0.1 * peak &&
          a[m]! > 1.2 * (0.65 * (a[m - 12] ?? 0) + 0.25 * (a[m - 19] ?? 0)) &&
          a[m]! > math.max(a[m - 1] ?? 0, a[m + 1] ?? 0))
        m,
  };
}

/// Comprueba que [file] suena [expected] y nada más, tramo a tramo: un tramo
/// va de un principio o final de nota al siguiente.
void expectSounds(ExportedStemFile file, List<Expected> expected) {
  expect(expected, isNotEmpty);
  final x = samplesOf(file);
  final cuts = <double>{
    0,
    for (final n in expected) ...[n.start, n.start + n.length],
  }.toList()..sort();
  for (var i = 0; i + 1 < cuts.length; i++) {
    final from = cuts[i], length = cuts[i + 1] - from;
    final heard = _notesIn(
      x,
      ((from + 0.1 * length) * _quarterSeconds * testSampleRate).round(),
      (0.8 * length * _quarterSeconds * testSampleRate).round(),
    );
    final middle = from + length / 2;
    expect(
      (heard.toList()..sort()),
      ({
        for (final n in expected)
          if (n.start < middle && middle < n.start + n.length) n.midi,
      }.toList()..sort()),
      reason: '${file.fileName}, negras $from a ${cuts[i + 1]}',
    );
  }
}

/// Comprueba que los golpes de [file] empiezan en [beats] (en negras) y que
/// entre ellos se apagan, de `0` a [quarters].
void expectHits(ExportedStemFile file, Set<int> beats, int quarters) {
  final x = samplesOf(file);
  double rms(double seconds, double length) {
    final from = (seconds * testSampleRate).round();
    final n = (length * testSampleRate).round();
    var sum = 0.0;
    for (var i = from; i < from + n; i++) {
      sum += x[i] * x[i];
    }
    return math.sqrt(sum / n);
  }

  for (var b = 0; b < quarters; b++) {
    final start = b * _quarterSeconds;
    expect(
      rms(start, 0.05),
      beats.contains(b) ? greaterThan(0.01) : lessThan(0.001),
      reason: '${file.fileName}, golpe en la negra $b',
    );
    // Un golpe dura décimas; una nota sostenida seguiría sonando.
    expect(rms(start + 1.0, 0.5), lessThan(0.001), reason: 'negra $b');
  }
}

/// Archivo MIDI de formato 1, 4/4 a [testBpm], con una pista por lista de
/// notas. Cada nota dura una negra.
Uint8List midiFile(List<({int channel, List<(int beat, int pitch)> notes})> t) {
  const ppq = 480;
  List<int> vlq(int v) {
    final bytes = [v & 0x7F];
    while ((v >>= 7) > 0) {
      bytes.insert(0, (v & 0x7F) | 0x80);
    }
    return bytes;
  }

  List<int> chunk(List<int> events) => [
    0x4D, 0x54, 0x72, 0x6B, // MTrk
    for (var s = 24; s >= 0; s -= 8) ((events.length + 4) >> s) & 0xFF,
    ...events,
    0x00, 0xFF, 0x2F, 0x00,
  ];

  const usPerQuarter = 60000000 ~/ testBpm;
  return Uint8List.fromList([
    0x4D, 0x54, 0x68, 0x64, 0, 0, 0, 6, 0, 1, 0, t.length + 1, ppq >> 8, //
    ppq & 0xFF,
    ...chunk([
      0x00, 0xFF, 0x51, 0x03, //
      (usPerQuarter >> 16) & 0xFF,
      (usPerQuarter >> 8) & 0xFF,
      usPerQuarter & 0xFF,
      0x00, 0xFF, 0x58, 0x04, 4, 2, 24, 8,
    ]),
    for (final track in t) ...chunk(_noteEvents(track, ppq, vlq)),
  ]);
}

List<int> _noteEvents(
  ({int channel, List<(int beat, int pitch)> notes}) track,
  int ppq,
  List<int> Function(int) vlq,
) {
  final events = <int>[];
  var last = 0;
  for (final (beat, pitch) in track.notes) {
    events.addAll([...vlq(beat * ppq - last), 0x90 | track.channel, pitch, 90]);
    events.addAll([...vlq(ppq), 0x80 | track.channel, pitch, 0]);
    last = (beat + 1) * ppq;
  }
  return events;
}

Future<SongPackage> importMidi(
  List<({int channel, List<(int beat, int pitch)> notes})> tracks,
) async => (await const MidiScoreParser().parseScoreData(
  bytes: midiFile(tracks),
  fileName: 'cancion.mid',
)).package;

/// Una nota por negra durante un compás.
List<(int, int)> line(List<int> pitches) => [
  for (var i = 0; i < pitches.length; i++) (i, pitches[i]),
];

/// Alturas elegidas para que ningún armónico de una tape a otra.
const highLine = [72, 74, 76, 77];
const middleLine = [64, 65, 67, 69];
const lowLine = [59, 57, 53, 52];
