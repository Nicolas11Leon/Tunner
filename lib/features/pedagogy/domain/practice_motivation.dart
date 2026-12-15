/// Registro de sesiones por día civil local, independiente del historial de informes.
class PracticeMotivationLedger {
  final int weeklyGoal;
  final Map<String, Set<int>> _days;

  PracticeMotivationLedger({this.weeklyGoal = 3, Map<String, Set<int>>? days})
    : _days = {
        for (final entry in (days ?? {}).entries)
          entry.key: Set.of(entry.value),
      };

  static DateTime _day(DateTime date) {
    final local = date.toLocal();
    return DateTime.utc(local.year, local.month, local.day);
  }

  static String _key(DateTime day) => day.toIso8601String().substring(0, 10);

  PracticeMotivationLedger withSession(DateTime timestamp) {
    final days = {for (final e in _days.entries) e.key: Set<int>.of(e.value)};
    (days[_key(_day(timestamp))] ??= {}).add(timestamp.microsecondsSinceEpoch);
    return PracticeMotivationLedger(weeklyGoal: weeklyGoal, days: days);
  }

  PracticeMotivationLedger withGoal(int goal) {
    if (goal < 1 || goal > 21) throw RangeError.range(goal, 1, 21);
    return PracticeMotivationLedger(weeklyGoal: goal, days: _days);
  }

  int get totalSessions => _days.values.fold(0, (sum, ids) => sum + ids.length);

  int currentStreak(DateTime now) {
    var day = _day(now);
    if (!_days.containsKey(_key(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (_days.containsKey(_key(day))) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  int longestStreak() {
    final dates =
        _days.keys.map((key) => DateTime.parse('${key}T00:00:00Z')).toList()
          ..sort();
    var best = 0;
    var run = 0;
    DateTime? previous;
    for (final day in dates) {
      run = previous != null && day.difference(previous).inDays == 1
          ? run + 1
          : 1;
      if (run > best) best = run;
      previous = day;
    }
    return best;
  }

  int weeklySessions(DateTime now) {
    final day = _day(now);
    final monday = day.subtract(Duration(days: day.weekday - DateTime.monday));
    var count = 0;
    for (var i = 0; i < 7; i++) {
      count += _days[_key(monday.add(Duration(days: i)))]?.length ?? 0;
    }
    return count;
  }

  List<String> get unlockedAchievements => [
    if (totalSessions >= 1) 'Primera sesión',
    if (longestStreak() >= 3) 'Tres días seguidos',
    if (longestStreak() >= 7) 'Una semana seguida',
    if (totalSessions >= 10) 'Diez sesiones',
    if (totalSessions >= 50) 'Cincuenta sesiones',
  ];

  Map<String, dynamic> toJson() => {
    'version': 1,
    'weeklyGoal': weeklyGoal,
    'days': {for (final e in _days.entries) e.key: e.value.toList()},
  };

  factory PracticeMotivationLedger.fromJson(Map<String, dynamic> json) {
    final goal = json['weeklyGoal'];
    final days = json['days'];
    if (json['version'] != 1 ||
        goal is! int ||
        goal < 1 ||
        goal > 21 ||
        days is! Map<String, dynamic> ||
        days.length > 50000) {
      throw const FormatException('Registro de progreso inválido.');
    }
    final parsed = <String, Set<int>>{};
    for (final entry in days.entries) {
      final date = DateTime.tryParse('${entry.key}T00:00:00Z');
      final ids = entry.value;
      if (date == null ||
          _key(date.toUtc()) != entry.key ||
          ids is! List ||
          ids.any((id) => id is! int)) {
        throw const FormatException('Día de práctica inválido.');
      }
      if (ids.isNotEmpty) parsed[entry.key] = ids.cast<int>().toSet();
    }
    return PracticeMotivationLedger(weeklyGoal: goal, days: parsed);
  }
}
