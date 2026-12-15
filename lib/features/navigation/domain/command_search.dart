/// Ranks commands by title, identifier, category and description in that order.
class CommandSearch {
  const CommandSearch._();

  static const _accents = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };

  static String _normalize(String value) {
    var result = value.toLowerCase();
    _accents.forEach((from, to) => result = result.replaceAll(from, to));
    return result.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }

  static List<T> rank<T>(
    Iterable<T> items,
    String query,
    List<String> Function(T) fields,
  ) {
    final normalized = _normalize(
      query.length > 64 ? query.substring(0, 64) : query,
    );
    if (normalized.isEmpty) return items.toList(growable: false);
    final terms = normalized.split(' ').take(8).toList(growable: false);
    final ranked = <({T item, int score, int index})>[];
    var index = 0;
    for (final item in items) {
      final values = fields(item).map(_normalize).toList(growable: false);
      var score = values.isNotEmpty && values.first == normalized ? 1000 : 0;
      if (values.isNotEmpty &&
          terms.length == 1 &&
          !values.first.contains(' ') &&
          _wordScore(terms.first, values.first) >= 0) {
        score += 15;
      }
      var matched = true;
      for (final term in terms) {
        var best = -1;
        for (var field = 0; field < values.length; field++) {
          for (final word in values[field].split(' ')) {
            final quality = _wordScore(term, word);
            if (quality >= 0 && quality - field * 5 > best) {
              best = quality - field * 5;
            }
          }
        }
        if (best < 0) {
          matched = false;
          break;
        }
        score += best;
      }
      if (matched) ranked.add((item: item, score: score, index: index));
      index++;
    }
    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.index.compareTo(b.index);
    });
    return ranked.map((entry) => entry.item).toList(growable: false);
  }

  static int _wordScore(String query, String word) {
    if (query == word) return 100;
    if (word.startsWith(query)) return 85;
    if (word.contains(query)) return 70;
    if (query.length < 3 || query.length > 32 || word.length > 32) return -1;
    final limit = query.length <= 4 ? 1 : 2;
    if ((query.length - word.length).abs() <= limit) {
      final distance = _distance(query, word);
      if (distance <= limit) return 60 - distance * 8;
    }
    var pos = 0;
    for (var i = 0; i < word.length && pos < query.length; i++) {
      if (word[i] == query[pos]) pos++;
    }
    return pos == query.length ? 40 : -1;
  }

  // Optimal string alignment distance, including adjacent transpositions.
  static int _distance(String a, String b) {
    var older = List<int>.filled(b.length + 1, 0);
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        var value = previous[j] + 1;
        if (current[j - 1] + 1 < value) value = current[j - 1] + 1;
        final substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
        if (substitution < value) value = substitution;
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
          if (older[j - 2] + 1 < value) value = older[j - 2] + 1;
        }
        current[j] = value;
      }
      older = previous;
      previous = current;
    }
    return previous.last;
  }
}
