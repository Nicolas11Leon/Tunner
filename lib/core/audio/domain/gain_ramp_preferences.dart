/// Duración mínima de transición por perfil de audio. Una matriz nueva usa 5 ms.
class GainRampPreferences {
  static const int defaultMs = 5;
  static const int minMs = 1;
  static const int maxMs = 100;
  static const String _initialProfile = 'default';

  final String profile;
  final Map<String, int> _durations;

  const GainRampPreferences()
    : profile = _initialProfile,
      _durations = const {};
  const GainRampPreferences._(this.profile, this._durations);

  static bool accepts(Object? value) =>
      value is int && value >= minMs && value <= maxMs;
  int get milliseconds => _durations[profile] ?? defaultMs;

  GainRampPreferences select(String nextProfile) =>
      GainRampPreferences._(nextProfile, _durations);

  GainRampPreferences withDuration(int ms) {
    if (!accepts(ms)) throw ArgumentError.value(ms, 'milliseconds');
    return GainRampPreferences._(profile, {..._durations, profile: ms});
  }

  Map<String, Object> toJson() => {
    'profile': profile,
    'durations': Map<String, int>.of(_durations),
  };

  factory GainRampPreferences.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return const GainRampPreferences();
    final profile = json['profile'];
    final durations = json['durations'];
    final valid = <String, int>{};
    if (durations is Map<String, dynamic>) {
      for (final entry in durations.entries) {
        if (accepts(entry.value)) valid[entry.key] = entry.value as int;
      }
    }
    return GainRampPreferences._(
      profile is String && profile.isNotEmpty ? profile : _initialProfile,
      valid,
    );
  }
}
