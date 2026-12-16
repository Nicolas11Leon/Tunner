import 'dj_beatgrid.dart';
import 'dj_transition_sfx_synthesizer.dart';

/// Analysis and manual grid corrections for one local track.
class DjTrackAnalysisEntry {
  final double bpm;
  final double offsetMs;
  final String? camelotCode;
  final int durationMs;
  final List<SpectralWaveformBucket> waveform;

  DjTrackAnalysisEntry({
    required this.bpm,
    this.offsetMs = 0,
    this.camelotCode,
    required this.durationMs,
    List<SpectralWaveformBucket> waveform = const [],
  }) : waveform = List.unmodifiable(waveform);

  bool get isValid =>
      DjBeatGrid(bpm: bpm, offsetMs: offsetMs).isValid &&
      durationMs > 0 &&
      (camelotCode == null ||
          RegExp(r'^(?:[1-9]|1[0-2])[AB]$').hasMatch(camelotCode!)) &&
      waveform.length <= 4096 &&
      waveform.every(
        (b) => [
          b.lowEnergy,
          b.midEnergy,
          b.highEnergy,
        ].every((v) => v.isFinite && v >= 0 && v <= 1),
      );

  DjTrackAnalysisEntry withGrid(DjBeatGrid grid) => DjTrackAnalysisEntry(
    bpm: grid.bpm,
    offsetMs: grid.offsetMs,
    camelotCode: camelotCode,
    durationMs: durationMs,
    waveform: waveform,
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'bpm': bpm,
    'offsetMs': offsetMs,
    'camelot': camelotCode,
    'durationMs': durationMs,
    'waveform': [
      for (final b in waveform) [b.lowEnergy, b.midEnergy, b.highEnergy],
    ],
  };

  static DjTrackAnalysisEntry? fromJson(Object? json) {
    if (json is! Map ||
        json['version'] != 1 ||
        json['bpm'] is! num ||
        json['offsetMs'] is! num ||
        json['durationMs'] is! int ||
        json['waveform'] is! List ||
        (json['camelot'] != null && json['camelot'] is! String)) {
      return null;
    }
    final raw = json['waveform'] as List;
    if (raw.length > 4096) return null;
    final waveform = <SpectralWaveformBucket>[];
    for (final row in raw) {
      if (row is! List || row.length != 3 || row.any((v) => v is! num)) {
        return null;
      }
      waveform.add(
        SpectralWaveformBucket(
          lowEnergy: (row[0] as num).toDouble(),
          midEnergy: (row[1] as num).toDouble(),
          highEnergy: (row[2] as num).toDouble(),
        ),
      );
    }
    final entry = DjTrackAnalysisEntry(
      bpm: (json['bpm'] as num).toDouble(),
      offsetMs: (json['offsetMs'] as num).toDouble(),
      camelotCode: json['camelot'] as String?,
      durationMs: json['durationMs'] as int,
      waveform: waveform,
    );
    return entry.isValid ? entry : null;
  }
}

abstract interface class IDjTrackAnalysisCache {
  Future<DjTrackAnalysisEntry?> load(String path);
  Future<void> save(String path, DjTrackAnalysisEntry entry);
  Future<void> updateGrid(
    String path,
    DjBeatGrid grid, {
    DjTrackAnalysisEntry? fallback,
  });
}

class NoOpDjTrackAnalysisCache implements IDjTrackAnalysisCache {
  const NoOpDjTrackAnalysisCache();
  @override
  Future<DjTrackAnalysisEntry?> load(String path) async => null;
  @override
  Future<void> save(String path, DjTrackAnalysisEntry entry) async {}
  @override
  Future<void> updateGrid(
    String path,
    DjBeatGrid grid, {
    DjTrackAnalysisEntry? fallback,
  }) async {}
}
