import '../../../../core/audio/domain/canonical_wav_codec.dart';

/// Lossless audio formats supported for DJ live session recording.
enum DjSessionRecordingFormat {
  wav24Bit,
  wav16Bit;

  /// Canonical WAV sample format used by [CanonicalWavCodec].
  WavSampleFormat get wavFormat {
    switch (this) {
      case DjSessionRecordingFormat.wav24Bit:
        return WavSampleFormat.pcm24;
      case DjSessionRecordingFormat.wav16Bit:
        return WavSampleFormat.pcm16;
    }
  }

  /// File extension for the recorded audio container.
  String get fileExtension => 'wav';

  /// CUE sheet FILE type token (`WAVE` for RIFF/WAVE PCM containers).
  String get cueFileType => 'WAVE';

  /// Human-readable label for UI selectors and telemetry.
  String get label {
    switch (this) {
      case DjSessionRecordingFormat.wav24Bit:
        return '24-bit WAV';
      case DjSessionRecordingFormat.wav16Bit:
        return '16-bit WAV';
    }
  }
}

/// Immutable cue marker captured during a DJ recording session.
class DjSessionCueMarker {
  final String deckId;
  final String title;
  final String performer;
  final int offsetMs;
  final String source;

  const DjSessionCueMarker({
    required this.deckId,
    required this.title,
    required this.performer,
    required this.offsetMs,
    this.source = 'manual',
  });

  /// Formats [offsetMs] as a Red Book CD-DA cue timestamp `MM:SS:FF`
  /// where `FF` represents frames at 75 frames per second (`00..74`).
  static String formatCueTimestamp(int offsetMs) {
    final safeMs = offsetMs < 0 ? 0 : offsetMs;
    final totalFrames = (safeMs * 75) ~/ 1000;
    final frames = totalFrames % 75;
    final totalSeconds = totalFrames ~/ 75;
    final seconds = totalSeconds % 60;
    final minutes = totalSeconds ~/ 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    final ff = frames.toString().padLeft(2, '0');
    return '$mm:$ss:$ff';
  }

  /// Formatted `MM:SS:FF` timestamp for `INDEX 01`.
  String get formattedIndexTimestamp => formatCueTimestamp(offsetMs);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DjSessionCueMarker &&
          runtimeType == other.runtimeType &&
          deckId == other.deckId &&
          title == other.title &&
          performer == other.performer &&
          offsetMs == other.offsetMs &&
          source == other.source;

  @override
  int get hashCode => Object.hash(deckId, title, performer, offsetMs, source);
}

/// Pure Dart generator for standard `.cue` cue sheets referencing a recorded DJ mix.
class DjSessionCueSheet {
  final String sessionTitle;
  final String sessionPerformer;
  final String audioFileName;
  final String audioFileType;
  final List<DjSessionCueMarker> markers;

  const DjSessionCueSheet({
    required this.audioFileName,
    required this.markers,
    this.sessionTitle = 'Tunner Live DJ Set',
    this.sessionPerformer = 'Tunner DJ',
    this.audioFileType = 'WAVE',
  });

  /// Sanitizes metadata fields so quotes or line breaks cannot corrupt `.cue` syntax.
  static String sanitizeField(String raw, {String fallback = 'Unknown'}) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll('"', "'")
        .trim();
    return cleaned.isEmpty ? fallback : cleaned;
  }

  /// Derives the companion `.cue` relative path from an audio file path.
  static String companionCuePath(String audioPath) {
    final trimmed = audioPath.trim();
    final dotIndex = trimmed.lastIndexOf('.');
    final slashIndex = trimmed.lastIndexOf('/');
    if (dotIndex > slashIndex && dotIndex > 0) {
      return '${trimmed.substring(0, dotIndex)}.cue';
    }
    return '$trimmed.cue';
  }

  /// Extracts the basename from a relative or absolute path.
  static String fileBasename(String path) {
    final normalized = path.replaceAll('\\', '/');
    final slashIndex = normalized.lastIndexOf('/');
    return slashIndex >= 0 ? normalized.substring(slashIndex + 1) : normalized;
  }

  /// Renders the complete `.cue` sheet content in standard CDRWIN format.
  String render() {
    final safePerformer = sanitizeField(
      sessionPerformer,
      fallback: 'Tunner DJ',
    );
    final safeTitle = sanitizeField(
      sessionTitle,
      fallback: 'Tunner Live DJ Set',
    );
    final safeFile = sanitizeField(audioFileName, fallback: 'dj_session.wav');
    final safeType = sanitizeField(audioFileType, fallback: 'WAVE');

    final buffer = StringBuffer()
      ..writeln('PERFORMER "$safePerformer"')
      ..writeln('TITLE "$safeTitle"')
      ..writeln('FILE "$safeFile" $safeType');

    final sorted = List<DjSessionCueMarker>.of(markers)
      ..sort((a, b) => a.offsetMs.compareTo(b.offsetMs));

    for (int i = 0; i < sorted.length; i++) {
      final marker = sorted[i];
      final trackNo = (i + 1).toString().padLeft(2, '0');
      final title = sanitizeField(marker.title, fallback: 'Track $trackNo');
      final performer = sanitizeField(
        marker.performer,
        fallback: 'Unknown Artist',
      );
      buffer
        ..writeln('  TRACK $trackNo AUDIO')
        ..writeln('    TITLE "$title"')
        ..writeln('    PERFORMER "$performer"')
        ..writeln('    INDEX 01 ${marker.formattedIndexTimestamp}');
    }

    return buffer.toString();
  }
}
