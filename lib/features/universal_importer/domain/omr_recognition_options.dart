/// Configuración de reconocimiento OMR ajustable por usuario.
enum OmrRecognitionProfile { speed, balanced, precision }

class OmrRecognitionOptions {
  final OmrRecognitionProfile profile;
  final bool groupStaves;
  final bool detectVoices;
  final bool requireReviewBelowThreshold;
  final double confidenceThreshold;
  final List<String> diagnostics;

  const OmrRecognitionOptions({
    this.profile = OmrRecognitionProfile.balanced,
    this.groupStaves = true,
    this.detectVoices = true,
    this.requireReviewBelowThreshold = true,
    this.confidenceThreshold = 0.65,
    this.diagnostics = const [],
  });

  /// Profiles provide starting points; explicit advanced values remain user-owned.
  factory OmrRecognitionOptions.forProfile(OmrRecognitionProfile profile) =>
      switch (profile) {
        OmrRecognitionProfile.speed => const OmrRecognitionOptions(
          profile: OmrRecognitionProfile.speed,
          groupStaves: false,
          detectVoices: false,
          confidenceThreshold: 0.45,
        ),
        OmrRecognitionProfile.balanced => const OmrRecognitionOptions(),
        OmrRecognitionProfile.precision => const OmrRecognitionOptions(
          profile: OmrRecognitionProfile.precision,
          groupStaves: true,
          detectVoices: true,
          confidenceThreshold: 0.8,
        ),
      };

  OmrRecognitionOptions sanitized() {
    final valid =
        confidenceThreshold.isFinite &&
        confidenceThreshold >= 0 &&
        confidenceThreshold <= 1;
    final messages = <String>[...diagnostics];
    const message =
        'Umbral OMR inválido; se restauró el valor seguro del perfil.';
    if (!valid && !messages.contains(message)) messages.add(message);
    return OmrRecognitionOptions(
      profile: profile,
      groupStaves: groupStaves,
      detectVoices: detectVoices,
      requireReviewBelowThreshold: requireReviewBelowThreshold,
      confidenceThreshold: valid
          ? confidenceThreshold
          : OmrRecognitionOptions.forProfile(profile).confidenceThreshold,
      diagnostics: List.unmodifiable(messages),
    );
  }

  Map<String, Object> toMap() => {
    'profile': profile.name,
    'groupStaves': groupStaves,
    'detectVoices': detectVoices,
    'requireReviewBelowThreshold': requireReviewBelowThreshold,
    'confidenceThreshold': sanitized().confidenceThreshold,
  };

  factory OmrRecognitionOptions.fromMap(Map<String, Object?> map) {
    final profileName = map['profile'];
    final knownProfile = OmrRecognitionProfile.values.any(
      (value) => value.name == profileName,
    );
    final profile = OmrRecognitionProfile.values.firstWhere(
      (value) => value.name == profileName,
      orElse: () => OmrRecognitionProfile.balanced,
    );
    final defaults = OmrRecognitionOptions.forProfile(profile);
    final rawThreshold = map['confidenceThreshold'];
    final diagnostics = <String>[];
    if (!knownProfile) {
      diagnostics.add('Perfil OMR inválido; se usó Equilibrio.');
    }
    if (map['groupStaves'] is! bool || map['detectVoices'] is! bool) {
      diagnostics.add(
        'Controles OMR inválidos; se restauraron valores seguros.',
      );
    }
    if (rawThreshold is! num ||
        !rawThreshold.toDouble().isFinite ||
        rawThreshold < 0 ||
        rawThreshold > 1) {
      diagnostics.add(
        'Umbral OMR inválido; se restauró el valor seguro del perfil.',
      );
    }
    return OmrRecognitionOptions(
      profile: profile,
      groupStaves: map['groupStaves'] is bool
          ? map['groupStaves']! as bool
          : defaults.groupStaves,
      detectVoices: map['detectVoices'] is bool
          ? map['detectVoices']! as bool
          : defaults.detectVoices,
      requireReviewBelowThreshold: map['requireReviewBelowThreshold'] is bool
          ? map['requireReviewBelowThreshold']! as bool
          : defaults.requireReviewBelowThreshold,
      confidenceThreshold: rawThreshold is num
          ? rawThreshold.toDouble()
          : defaults.confidenceThreshold,
      diagnostics: diagnostics,
    ).sanitized();
  }
}

/// Candidate confidence is an explainable evidence score, not a probability.
class OmrConfidenceAssessment {
  final double score;
  final List<String> reasons;

  OmrConfidenceAssessment({
    required double score,
    required List<String> reasons,
  }) : score = score.isFinite ? score.clamp(0, 1) : 0,
       reasons = List.unmodifiable(reasons);
}

/// Event matching counts for controlled fixtures; these are not corpus-wide claims.
class OmrEventMetrics {
  final int truePositives;
  final int falsePositives;
  final int falseNegatives;

  const OmrEventMetrics({
    required this.truePositives,
    required this.falsePositives,
    required this.falseNegatives,
  });

  double get precision => _ratio(truePositives, truePositives + falsePositives);
  double get recall => _ratio(truePositives, truePositives + falseNegatives);
  double get f1 {
    final p = precision;
    final r = recall;
    return p + r == 0 ? 0 : 2 * p * r / (p + r);
  }

  static double _ratio(int numerator, int denominator) =>
      denominator == 0 ? 0 : numerator / denominator;
}

/// Review edits are stored separately from the immutable machine result.
class OmrReviewSession<T> {
  final T source;
  final T recognized;
  final T? corrected;

  const OmrReviewSession({
    required this.source,
    required this.recognized,
    this.corrected,
  });

  OmrReviewSession<T> withCorrection(T value) => OmrReviewSession<T>(
    source: source,
    recognized: recognized,
    corrected: value,
  );
}
