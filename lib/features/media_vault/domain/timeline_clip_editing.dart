part of 'timeline_project_entity.dart';

enum ClipFadeCurve { linear, exponential }

/// Fade durations and phase offsets in the clip's original time coordinates.
class ClipFadeEnvelope {
  static const double exponentialShape = 5;
  static final double _expDenominator = math.exp(exponentialShape) - 1;

  final int fadeInMs;
  final int fadeOutMs;
  final ClipFadeCurve inCurve;
  final ClipFadeCurve outCurve;
  final int inOffsetMs;
  final int outOffsetMs;

  const ClipFadeEnvelope({
    this.fadeInMs = 0,
    this.fadeOutMs = 0,
    this.inCurve = ClipFadeCurve.linear,
    this.outCurve = ClipFadeCurve.linear,
    this.inOffsetMs = 0,
    this.outOffsetMs = 0,
  });

  bool get isActive => fadeInMs > 0 || fadeOutMs > 0;

  static double _curve(double phase, ClipFadeCurve curve) {
    final x = phase.clamp(0.0, 1.0);
    if (x == 0 || x == 1 || curve == ClipFadeCurve.linear) return x;
    return (math.exp(exponentialShape * x) - 1) / _expDenominator;
  }

  double gainAt(double elapsedMs, double durationMs) {
    final attack = fadeInMs > 0
        ? _curve((elapsedMs + inOffsetMs) / fadeInMs, inCurve)
        : 1.0;
    final release = fadeOutMs > 0
        ? _curve((durationMs - elapsedMs + outOffsetMs) / fadeOutMs, outCurve)
        : 1.0;
    return attack * release;
  }

  ClipFadeEnvelope afterSplit({int beforeMs = 0, int afterMs = 0}) =>
      ClipFadeEnvelope(
        fadeInMs: fadeInMs,
        fadeOutMs: fadeOutMs,
        inCurve: inCurve,
        outCurve: outCurve,
        inOffsetMs: inOffsetMs + beforeMs,
        outOffsetMs: outOffsetMs + afterMs,
      );

  Map<String, dynamic> toJson() => {
    'fadeInMs': fadeInMs,
    'fadeOutMs': fadeOutMs,
    'inCurve': inCurve.name,
    'outCurve': outCurve.name,
    'inOffsetMs': inOffsetMs,
    'outOffsetMs': outOffsetMs,
  };

  factory ClipFadeEnvelope.fromJson(Map<String, dynamic> json) {
    int ms(String key) => math.max(0, (json[key] as num?)?.toInt() ?? 0);
    ClipFadeCurve curve(String key) => ClipFadeCurve.values.firstWhere(
      (c) => c.name == json[key],
      orElse: () => ClipFadeCurve.linear,
    );
    return ClipFadeEnvelope(
      fadeInMs: ms('fadeInMs'),
      fadeOutMs: ms('fadeOutMs'),
      inCurve: curve('inCurve'),
      outCurve: curve('outCurve'),
      inOffsetMs: ms('inOffsetMs'),
      outOffsetMs: ms('outOffsetMs'),
    );
  }
}

extension TimelineClipEditing on TimelineProjectEntity {
  /// Splits at an absolute timeline position without altering the source.
  TimelineProjectEntity splitClip({
    required String trackId,
    required String clipId,
    required String newClipId,
    required int atMs,
  }) {
    if (newClipId.isEmpty ||
        tracks.any((t) => t.clips.any((c) => c.clipId == newClipId))) {
      return this;
    }
    return copyWith(
      tracks: tracks
          .map((track) {
            if (track.trackId != trackId) return track;
            final clips = <TimelineClipEntity>[];
            for (final clip in track.clips) {
              if (clip.clipId != clipId ||
                  atMs <= clip.startMs ||
                  atMs >= clip.endMs) {
                clips.add(clip);
                continue;
              }
              final left = atMs - clip.startMs;
              final right = clip.durationMs - left;
              final sourceCut = clip.trimStartMs + left;
              clips.add(
                clip.copyWith(
                  durationMs: left,
                  trimEndMs: sourceCut,
                  fades: clip.fades.afterSplit(afterMs: right),
                ),
              );
              clips.add(
                clip.copyWith(
                  clipId: newClipId,
                  startMs: atMs,
                  durationMs: right,
                  trimStartMs: sourceCut,
                  fades: clip.fades.afterSplit(beforeMs: left),
                ),
              );
            }
            return track.copyWith(clips: clips);
          })
          .toList(growable: false),
    );
  }

  /// Updates non destructive gain and polarity for a single clip.
  TimelineProjectEntity setClipMix({
    required String trackId,
    required String clipId,
    required double gain,
    required bool polarityInverted,
  }) => copyWith(
    tracks: tracks
        .map((track) {
          if (track.trackId != trackId) return track;
          return track.copyWith(
            clips: track.clips
                .map((clip) {
                  if (clip.clipId != clipId) return clip;
                  return clip.copyWith(
                    gain: gain.isFinite
                        ? gain.clamp(0.0, TimelineClipEntity.maxGain)
                        : 1.0,
                    polarityInverted: polarityInverted,
                  );
                })
                .toList(growable: false),
          );
        })
        .toList(growable: false),
  );

  TimelineProjectEntity setClipFades({
    required String trackId,
    required String clipId,
    required ClipFadeEnvelope fades,
  }) => copyWith(
    tracks: tracks
        .map((track) {
          if (track.trackId != trackId) return track;
          return track.copyWith(
            clips: track.clips
                .map((clip) {
                  if (clip.clipId != clipId) return clip;
                  return clip.copyWith(
                    fades: ClipFadeEnvelope(
                      fadeInMs: fades.fadeInMs.clamp(0, clip.durationMs),
                      fadeOutMs: fades.fadeOutMs.clamp(0, clip.durationMs),
                      inCurve: fades.inCurve,
                      outCurve: fades.outCurve,
                    ),
                  );
                })
                .toList(growable: false),
          );
        })
        .toList(growable: false),
  );
}
