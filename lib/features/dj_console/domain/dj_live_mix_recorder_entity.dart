import 'dart:typed_data';

/// Pure Dart entity managing the state and sample accumulation of a live DJ mix recording.
class DjLiveMixRecorderEntity {
  final bool isRecording;
  final int startTimeMs;
  final int durationMs;
  final List<Float32List> _chunks;

  const DjLiveMixRecorderEntity({
    this.isRecording = false,
    this.startTimeMs = 0,
    this.durationMs = 0,
    List<Float32List> recordedChunks = const [],
  }) : _chunks = recordedChunks;

  /// Unmodifiable view of recorded chunks.
  List<Float32List> get recordedChunks => List.unmodifiable(_chunks);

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

  DjLiveMixRecorderEntity start(int nowMs) {
    return DjLiveMixRecorderEntity(
      isRecording: true,
      startTimeMs: nowMs,
      durationMs: 0,
      recordedChunks: <Float32List>[],
    );
  }

  DjLiveMixRecorderEntity appendChunk(Float32List chunk, int nowMs) {
    if (!isRecording) return this;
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
    final elapsed = nowMs > startTimeMs ? nowMs - startTimeMs : 0;
    return DjLiveMixRecorderEntity(
      isRecording: true,
      startTimeMs: startTimeMs,
      durationMs: elapsed,
      recordedChunks: targetChunks,
    );
  }

  DjLiveMixRecorderEntity stop() {
    return DjLiveMixRecorderEntity(
      isRecording: false,
      startTimeMs: startTimeMs,
      durationMs: durationMs,
      recordedChunks: _chunks,
    );
  }

  DjLiveMixRecorderEntity clear() {
    return const DjLiveMixRecorderEntity();
  }
}
