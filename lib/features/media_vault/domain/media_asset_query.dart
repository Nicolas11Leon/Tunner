/// Parsed catalog query. Numeric ranges are inclusive and durations use seconds.
class MediaAssetQuery {
  final List<String> terms;
  final String? key;
  final (double, double)? bpm;
  final (double, double)? seconds;
  final bool valid;

  const MediaAssetQuery._(
    this.terms,
    this.key,
    this.bpm,
    this.seconds,
    this.valid,
  );

  static (double, double)? _range(String value) {
    final parts = value.split('..');
    if (parts.length > 2) return null;
    final low = double.tryParse(parts.first);
    final high = double.tryParse(parts.last);
    if (low == null ||
        high == null ||
        !low.isFinite ||
        !high.isFinite ||
        low < 0 ||
        high < low) {
      return null;
    }
    return (low, high);
  }

  factory MediaAssetQuery.parse(String input) {
    final terms = <String>[];
    String? key;
    (double, double)? bpm;
    (double, double)? seconds;
    var valid = true;
    for (final token in input.trim().toLowerCase().split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      if (token.startsWith('bpm:')) {
        bpm = _range(token.substring(4));
        if (bpm == null) valid = false;
      } else if (token.startsWith('dur:')) {
        seconds = _range(token.substring(4));
        if (seconds == null) valid = false;
      } else if (token.startsWith('key:')) {
        key = token.substring(4);
        if (key.isEmpty) valid = false;
      } else {
        terms.add(token);
      }
    }
    return MediaAssetQuery._(
      List.unmodifiable(terms),
      key,
      bpm,
      seconds,
      valid,
    );
  }

  bool matches({
    required String title,
    required String fileName,
    required String kind,
    required String camelotKey,
    required List<String> tags,
    required double tempo,
    required int durationMs,
  }) {
    if (!valid) return false;
    if (key != null && camelotKey.toLowerCase() != key) return false;
    final tempoRange = bpm;
    if (tempoRange != null &&
        (tempo < tempoRange.$1 || tempo > tempoRange.$2)) {
      return false;
    }
    final durationRange = seconds;
    final duration = durationMs / 1000;
    if (durationRange != null &&
        (duration < durationRange.$1 || duration > durationRange.$2)) {
      return false;
    }
    final fields = [
      title,
      fileName,
      kind,
      camelotKey,
      ...tags,
    ].map((s) => s.toLowerCase()).toList(growable: false);
    return terms.every((term) => fields.any((field) => field.contains(term)));
  }
}

/// Normalizes user tags while preserving the spelling of the first occurrence.
class MediaAssetTags {
  static List<String> parse(String input) {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in input.split(',')) {
      final tag = raw.trim();
      if (tag.isEmpty || !seen.add(tag.toLowerCase())) continue;
      if (tag.length > 32 || result.length >= 16) {
        throw const FormatException('Máximo 16 etiquetas de 32 caracteres.');
      }
      result.add(tag);
    }
    return List.unmodifiable(result);
  }
}
