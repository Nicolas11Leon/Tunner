/// Resumen de observaciones válidas de un instrumento durante una captura.
class TuningInstrumentStatistics {
  static const double toleranceCents = 5;
  final String instrumentId;
  final int observations;
  final int inTune;
  final double absoluteCentsSum;

  const TuningInstrumentStatistics({
    required this.instrumentId,
    required this.observations,
    required this.inTune,
    required this.absoluteCentsSum,
  });

  double get accuracyPercent =>
      observations == 0 ? 0 : 100 * inTune / observations;
  double get meanAbsoluteCents =>
      observations == 0 ? 0 : absoluteCentsSum / observations;

  Map<String, Object> toJson() => {
    'instrumentId': instrumentId,
    'observations': observations,
    'inTune': inTune,
    'absoluteCentsSum': absoluteCentsSum,
  };

  factory TuningInstrumentStatistics.fromJson(Map<String, dynamic> json) {
    final id = json['instrumentId'];
    final n = json['observations'];
    final good = json['inTune'];
    final sum = json['absoluteCentsSum'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 100 ||
        n is! int ||
        n <= 0 ||
        good is! int ||
        good < 0 ||
        good > n ||
        sum is! num ||
        !sum.isFinite ||
        sum < 0) {
      throw const FormatException('Estadísticas de instrumento inválidas.');
    }
    return TuningInstrumentStatistics(
      instrumentId: id,
      observations: n,
      inTune: good,
      absoluteCentsSum: sum.toDouble(),
    );
  }
}

class TuningSessionStatistics {
  static const int maxInstruments = 32;
  final DateTime startedAt;
  final DateTime endedAt;
  final List<TuningInstrumentStatistics> instruments;

  TuningSessionStatistics({
    required this.startedAt,
    required this.endedAt,
    required List<TuningInstrumentStatistics> instruments,
  }) : instruments = List.unmodifiable(instruments);

  Map<String, Object> toJson() => {
    'startedAt': startedAt.toUtc().toIso8601String(),
    'endedAt': endedAt.toUtc().toIso8601String(),
    'instruments': instruments.map((e) => e.toJson()).toList(),
  };

  factory TuningSessionStatistics.fromJson(Map<String, dynamic> json) {
    final start = DateTime.tryParse(json['startedAt'] as String? ?? '');
    final end = DateTime.tryParse(json['endedAt'] as String? ?? '');
    final items = json['instruments'];
    if (start == null ||
        end == null ||
        end.isBefore(start) ||
        items is! List ||
        items.isEmpty ||
        items.length > maxInstruments) {
      throw const FormatException('Sesión de afinación inválida.');
    }
    return TuningSessionStatistics(
      startedAt: start,
      endedAt: end,
      instruments: items
          .map(
            (e) => TuningInstrumentStatistics.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }
}

/// Acumula contadores; no realiza E/S en la ruta de muestras.
class TuningStatisticsAccumulator {
  DateTime? _started;
  final Map<String, ({int n, int good, double sum})> _counts = {};

  void start(DateTime now) {
    _started = now.toUtc();
    _counts.clear();
  }

  void observe(String instrumentId, double cents) {
    if (_started == null ||
        instrumentId.isEmpty ||
        instrumentId.length > 100 ||
        !cents.isFinite) {
      return;
    }
    final previous = _counts[instrumentId];
    if (previous == null &&
        _counts.length >= TuningSessionStatistics.maxInstruments) {
      return;
    }
    final count = previous ?? (n: 0, good: 0, sum: 0.0);
    _counts[instrumentId] = (
      n: count.n + 1,
      good:
          count.good +
          (cents.abs() <= TuningInstrumentStatistics.toleranceCents ? 1 : 0),
      sum: count.sum + cents.abs(),
    );
  }

  TuningSessionStatistics? finish(DateTime now) {
    final start = _started;
    _started = null;
    if (start == null || _counts.isEmpty) {
      _counts.clear();
      return null;
    }
    final end = now.toUtc();
    final result = TuningSessionStatistics(
      startedAt: start,
      endedAt: end.isBefore(start) ? start : end,
      instruments: [
        for (final e in _counts.entries)
          TuningInstrumentStatistics(
            instrumentId: e.key,
            observations: e.value.n,
            inTune: e.value.good,
            absoluteCentsSum: e.value.sum,
          ),
      ],
    );
    _counts.clear();
    return result;
  }
}

abstract interface class ITuningStatisticsStore {
  static const int maxSessions = 200;
  Future<List<TuningSessionStatistics>> load();
  Future<void> append(TuningSessionStatistics session);
}

class MemoryTuningStatisticsStore implements ITuningStatisticsStore {
  final List<TuningSessionStatistics> _sessions = [];
  @override
  Future<List<TuningSessionStatistics>> load() async =>
      List.unmodifiable(_sessions);
  @override
  Future<void> append(TuningSessionStatistics session) async {
    _sessions.add(session);
    if (_sessions.length > ITuningStatisticsStore.maxSessions) {
      _sessions.removeAt(0);
    }
  }
}
