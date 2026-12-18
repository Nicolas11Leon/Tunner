import 'dart:typed_data';

import 'dj_session_cue_sheet.dart';

/// Pure Dart entity managing the state, sample accumulation, and cue markers
/// of a live DJ mix recording.
class DjLiveMixRecorderEntity {
  final bool isRecording;
  final bool isPaused;
  final int startTimeMs;
  final int durationMs;
  final int pausedAccumulatedMs;
  final int? pauseStartedAtMs;
  final DjSessionRecordingFormat format;
  final List<Float32List> _chunks;
  final List<DjSessionCueMarker> _cueMarkers;

  const DjLiveMixRecorderEntity({
    this.isRecording = false,
    this.isPaused = false,
    this.startTimeMs = 0,
    this.durationMs = 0,
    this.pausedAccumulatedMs = 0,
    this.pauseStartedAtMs,
    this.format = DjSessionRecordingFormat.wav24Bit,
    List<Float32List> recordedChunks = const [],
    List<DjSessionCueMarker> cueMarkers = const [],
  }) : _chunks = recordedChunks,
       _cueMarkers = cueMarkers;

  /// True when recording is active and not currently paused.
  bool get isActivelyRecording => isRecording && !isPaused;

  /// True when at least one audio chunk has been captured.
  bool get hasRecordedAudio => _chunks.isNotEmpty;

  /// Unmodifiable view of recorded chunks.
  List<Float32List> get recordedChunks => List.unmodifiable(_chunks);

  /// Unmodifiable view of cue sheet markers captured during the session.
  List<DjSessionCueMarker> get cueMarkers => List.unmodifiable(_cueMarkers);

  /// Total number of recorded chunks.
  int get totalChunks => _chunks.length;

  /// Total duration in seconds.
  int get durationSeconds => durationMs ~/ 1000;

  /// Total number of accumulated audio samples across all chunks.
  int get totalRecordedSamples {
    int total = 0;
    for (final chunk in _chunks) {
      total += chunk.length;
    }
    return total;
  }

  /// Alias for totalRecordedSamples.
  int get totalSampleCount => totalRecordedSamples;

  /// Flattens all captured chunks into a single unified Float32List buffer.
  Float32List consolidateBuffer() {
    final total = totalRecordedSamples;
    final consolidated = Float32List(total);
    int offset = 0;
    for (final chunk in _chunks) {
      consolidated.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }
    return consolidated;
  }

  /// Alias for consolidateBuffer.
  Float32List consolidateChunks() => consolidateBuffer();

  /// Computes the active recording offset in milliseconds at [nowMs],
  /// excluding any paused intervals.
  int currentOffsetMs(int nowMs) {
    if (!isRecording || isPaused) return durationMs;
    final raw = nowMs - startTimeMs - pausedAccumulatedMs;
    if (raw <= 0) return durationMs;
    return raw > durationMs ? raw : durationMs;
  }

  DjLiveMixRecorderEntity start(int nowMs, {DjSessionRecordingFormat? format}) {
    return DjLiveMixRecorderEntity(
      isRecording: true,
      isPaused: false,
      startTimeMs: nowMs,
      durationMs: 0,
      pausedAccumulatedMs: 0,
      pauseStartedAtMs: null,
      format: format ?? this.format,
      recordedChunks: <Float32List>[],
      cueMarkers: <DjSessionCueMarker>[],
    );
  }

  DjLiveMixRecorderEntity pause(int nowMs) {
    if (!isRecording || isPaused) return this;
    return DjLiveMixRecorderEntity(
      isRecording: true,
      isPaused: true,
      startTimeMs: startTimeMs,
      durationMs: currentOffsetMs(nowMs),
      pausedAccumulatedMs: pausedAccumulatedMs,
      pauseStartedAtMs: nowMs,
      format: format,
      recordedChunks: _chunks,
      cueMarkers: _cueMarkers,
    );
  }

  DjLiveMixRecorderEntity resume(int nowMs) {
    if (!isRecording || !isPaused) return this;
    final pauseDelta = (pauseStartedAtMs != null && nowMs > pauseStartedAtMs!)
        ? (nowMs - pauseStartedAtMs!)
        : 0;
    return DjLiveMixRecorderEntity(
      isRecording: true,
      isPaused: false,
      startTimeMs: startTimeMs,
      durationMs: durationMs,
      pausedAccumulatedMs: pausedAccumulatedMs + pauseDelta,
      pauseStartedAtMs: null,
      format: format,
      recordedChunks: _chunks,
      cueMarkers: _cueMarkers,
    );
  }

  DjLiveMixRecorderEntity appendChunk(Float32List chunk, int nowMs) {
    if (!isRecording || isPaused) return this;
    List<Float32List> targetChunks;
    if (_chunks.isEmpty) {
      targetChunks = <Float32List>[chunk];
    } else {
      targetChunks = _chunks;
      try {
        targetChunks.add(chunk);
      } on UnsupportedError {
        targetChunks = List<Float32List>.of(_chunks, growable: true)
          ..add(chunk);
      }
    }
    final rawElapsed = nowMs - startTimeMs - pausedAccumulatedMs;
    final elapsed = rawElapsed > 0 ? rawElapsed : 0;
    return DjLiveMixRecorderEntity(
      isRecording: true,
      isPaused: false,
      startTimeMs: startTimeMs,
      durationMs: elapsed,
      pausedAccumulatedMs: pausedAccumulatedMs,
      pauseStartedAtMs: null,
      format: format,
      recordedChunks: targetChunks,
      cueMarkers: _cueMarkers,
    );
  }

  DjLiveMixRecorderEntity addCueMarker(DjSessionCueMarker marker) {
    if (!isRecording) return this;
    List<DjSessionCueMarker> targetMarkers;
    if (_cueMarkers.isEmpty) {
      targetMarkers = <DjSessionCueMarker>[marker];
    } else {
      targetMarkers = _cueMarkers;
      try {
        targetMarkers.add(marker);
      } on UnsupportedError {
        targetMarkers = List<DjSessionCueMarker>.of(_cueMarkers, growable: true)
          ..add(marker);
      }
    }
    return DjLiveMixRecorderEntity(
      isRecording: isRecording,
      isPaused: isPaused,
      startTimeMs: startTimeMs,
      durationMs: durationMs,
      pausedAccumulatedMs: pausedAccumulatedMs,
      pauseStartedAtMs: pauseStartedAtMs,
      format: format,
      recordedChunks: _chunks,
      cueMarkers: targetMarkers,
    );
  }

  /// Appends a cue marker at [nowMs] unless an identical marker was just added
  /// by an automatic trigger (`source != 'manual'`).
  DjLiveMixRecorderEntity recordCueMarker({
    required String title,
    required String performer,
    required int nowMs,
    String deckId = '',
    String source = 'manual',
  }) {
    if (!isRecording) return this;
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return this;
    final cleanPerformer = performer.trim().isEmpty
        ? 'Unknown Artist'
        : performer.trim();
    if (_cueMarkers.isNotEmpty && source != 'manual') {
      final last = _cueMarkers.last;
      if (last.deckId == deckId &&
          last.title == cleanTitle &&
          last.performer == cleanPerformer) {
        return this;
      }
    }
    return addCueMarker(
      DjSessionCueMarker(
        deckId: deckId,
        title: cleanTitle,
        performer: cleanPerformer,
        offsetMs: currentOffsetMs(nowMs),
        source: source,
      ),
    );
  }

  DjLiveMixRecorderEntity withFormat(DjSessionRecordingFormat nextFormat) {
    return DjLiveMixRecorderEntity(
      isRecording: isRecording,
      isPaused: isPaused,
      startTimeMs: startTimeMs,
      durationMs: durationMs,
      pausedAccumulatedMs: pausedAccumulatedMs,
      pauseStartedAtMs: pauseStartedAtMs,
      format: nextFormat,
      recordedChunks: _chunks,
      cueMarkers: _cueMarkers,
    );
  }

  DjLiveMixRecorderEntity stop() {
    return DjLiveMixRecorderEntity(
      isRecording: false,
      isPaused: false,
      startTimeMs: startTimeMs,
      durationMs: durationMs,
      pausedAccumulatedMs: pausedAccumulatedMs,
      pauseStartedAtMs: null,
      format: format,
      recordedChunks: _chunks,
      cueMarkers: _cueMarkers,
    );
  }

  DjLiveMixRecorderEntity clear() {
    return DjLiveMixRecorderEntity(format: format);
  }
}
