import 'dart:math' as math;

import 'musical_duration.dart';
import 'timing_constants.dart';

/// Tipo de transicion de tempo entre un evento de [TempoMap] y el siguiente.
enum TempoCurveType { step, linear }

/// Evento inmutable de tempo en la linea temporal absoluta (en ticks PPQ 960).
class TempoEvent {
  final int tick;
  final double bpm;
  final TempoCurveType curve;
  final MusicalDuration beatUnit;

  const TempoEvent.raw({
    required this.tick,
    required this.bpm,
    this.curve = TempoCurveType.step,
    this.beatUnit = MusicalDuration.quarter,
  }) : assert(tick >= 0),
       assert(bpm > 0);

  factory TempoEvent({
    required int tick,
    required double bpm,
    TempoCurveType curve = TempoCurveType.step,
    MusicalDuration beatUnit = MusicalDuration.quarter,
  }) {
    if (tick < 0) {
      throw ArgumentError.value(tick, 'tick', 'tick debe ser >= 0.');
    }
    if (!bpm.isFinite || bpm <= 0.0) {
      throw ArgumentError.value(
        bpm,
        'bpm',
        'bpm debe ser finito y mayor que cero.',
      );
    }
    return TempoEvent.raw(
      tick: tick,
      bpm: bpm,
      curve: curve,
      beatUnit: beatUnit,
    );
  }

  /// Tempo equivalente en negras por minuto:
  /// $$B_{\text{quarter}} = B \cdot \frac{\text{beatUnit.ticks}}{\text{PPQ}}$$
  double get quarterBpm => bpm * (beatUnit.ticks / ppq);

  /// Microsegundos por negra estandar MIDI (`0xFF 0x51`).
  int get microsecondsPerQuarter => (60000000.0 / quarterBpm).round();

  Map<String, dynamic> toJson() => <String, dynamic>{
    'tick': tick,
    'bpm': bpm,
    'curve': curve.name,
    'beatUnit': beatUnit.toJson(),
  };

  factory TempoEvent.fromJson(Map<String, dynamic> json) {
    final curveName = json['curve'] as String? ?? 'step';
    final curve = TempoCurveType.values.firstWhere(
      (c) => c.name == curveName,
      orElse: () => TempoCurveType.step,
    );
    final rawBeat = json['beatUnit'];
    return TempoEvent(
      tick: (json['tick'] as num?)?.toInt() ?? 0,
      bpm: (json['bpm'] as num?)?.toDouble() ?? 120.0,
      curve: curve,
      beatUnit: rawBeat is Map<String, dynamic>
          ? MusicalDuration.fromJson(rawBeat)
          : MusicalDuration.quarter,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TempoEvent &&
          runtimeType == other.runtimeType &&
          tick == other.tick &&
          bpm == other.bpm &&
          curve == other.curve &&
          beatUnit == other.beatUnit;

  @override
  int get hashCode => Object.hash(tick, bpm, curve, beatUnit);
}

/// Mapa inmutable de cambios de tempo sobre la linea temporal absoluta PPQ 960.
///
/// Garantiza siempre al menos un evento ancla en `tick = 0` y orden estricto
/// creciente en ticks. Soporta cambios instantaneos (`step`) y rampas lineales
/// (`linear`, accelerando/ritardando) mediante integracion logaritmica exacta.
class TempoMap {
  final List<TempoEvent> events;

  const TempoMap._(this.events);

  /// Construye un mapa de tempo constante desde `tick = 0`.
  factory TempoMap.constant(
    double bpm, {
    MusicalDuration beatUnit = MusicalDuration.quarter,
  }) {
    return TempoMap._(
      List<TempoEvent>.unmodifiable(<TempoEvent>[
        TempoEvent(tick: 0, bpm: bpm, beatUnit: beatUnit),
      ]),
    );
  }

  /// Construye un [TempoMap] normalizado y ordenado a partir de [rawEvents].
  factory TempoMap.fromEvents(
    List<TempoEvent> rawEvents, {
    double defaultBpm = 120.0,
  }) {
    if (rawEvents.isEmpty) {
      return TempoMap.constant(defaultBpm);
    }

    final byTick = <int, TempoEvent>{};
    for (final ev in rawEvents) {
      byTick[ev.tick] = ev;
    }

    if (!byTick.containsKey(0)) {
      final first =
          (byTick.values.toList()..sort((a, b) => a.tick.compareTo(b.tick)))
              .first;
      byTick[0] = TempoEvent(
        tick: 0,
        bpm: defaultBpm > 0 ? defaultBpm : first.bpm,
        beatUnit: first.beatUnit,
      );
    }

    final sorted = byTick.values.toList()
      ..sort((a, b) => a.tick.compareTo(b.tick));
    return TempoMap._(List<TempoEvent>.unmodifiable(sorted));
  }

  /// Tempo nominal (en la unidad del segmento activo) para un [tick] dado.
  double bpmAtTick(int tick) {
    if (tick <= 0 || events.length == 1) return events.first.bpm;
    final idx = _segmentIndexForTick(tick);
    final current = events[idx];
    if (current.curve == TempoCurveType.linear && idx + 1 < events.length) {
      final next = events[idx + 1];
      final span = next.tick - current.tick;
      if (span > 0) {
        final alpha = ((tick - current.tick) / span).clamp(0.0, 1.0);
        return current.bpm + ((next.bpm - current.bpm) * alpha);
      }
    }
    return current.bpm;
  }

  /// Tempo efectivo en negras por minuto en un [tick] dado.
  double quarterBpmAtTick(int tick) {
    if (tick <= 0 || events.length == 1) return events.first.quarterBpm;
    final idx = _segmentIndexForTick(tick);
    final current = events[idx];
    if (current.curve == TempoCurveType.linear && idx + 1 < events.length) {
      final next = events[idx + 1];
      final span = next.tick - current.tick;
      if (span > 0) {
        final alpha = ((tick - current.tick) / span).clamp(0.0, 1.0);
        return current.quarterBpm +
            ((next.quarterBpm - current.quarterBpm) * alpha);
      }
    }
    return current.quarterBpm;
  }

  /// Microsegundos por negra (`0xFF 0x51`) correspondientes al [tick] indicado.
  int microsecondsPerQuarterAtTick(int tick) =>
      (60000000.0 / quarterBpmAtTick(tick)).round();

  /// Convierte un tiempo absoluto en [tick] (PPQ 960) a milisegundos acumulados desde `tick = 0`.
  ///
  /// Derivacion matematica (AGENTS §5.3):
  /// - Tramo constante (`step`):
  ///   $$\Delta t_{\text{ms}} = \frac{\Delta \tau \cdot 60\,000}{B_{\text{quarter}} \cdot \text{PPQ}}$$
  /// - Tramo lineal (`linear`, $B_0 \neq B_1$):
  ///   $$\Delta t_{\text{ms}}(t) = \frac{60\,000 \cdot (t_1 - t_0)}{\text{PPQ} \cdot (B_1 - B_0)} \ln\left(\frac{B(t)}{B_0}\right)$$
  double ticksToMs(int tick) {
    if (tick <= 0) return 0.0;

    var totalMs = 0.0;
    for (int i = 0; i < events.length; i++) {
      final current = events[i];
      if (tick <= current.tick) break;

      final hasNext = i + 1 < events.length;
      final segmentEndTick = hasNext
          ? math.min(tick, events[i + 1].tick)
          : tick;
      final deltaTicks = segmentEndTick - current.tick;
      if (deltaTicks <= 0) continue;

      if (hasNext && current.curve == TempoCurveType.linear) {
        final next = events[i + 1];
        final fullSpan = next.tick - current.tick;
        final b0 = current.quarterBpm;
        final b1 = next.quarterBpm;
        if (fullSpan > 0 && (b1 - b0).abs() > 1e-9) {
          final bt = b0 + ((b1 - b0) * (deltaTicks / fullSpan));
          totalMs +=
              ((60000.0 * fullSpan) / (ppq * (b1 - b0))) * math.log(bt / b0);
          continue;
        }
      }

      totalMs += (deltaTicks * 60000.0) / (current.quarterBpm * ppq);
    }
    return totalMs;
  }

  /// Duracion en milisegundos del intervalo `[startTick, endTick]`.
  double spanToMs(int startTick, int endTick) {
    if (endTick <= startTick) return 0.0;
    return ticksToMs(endTick) - ticksToMs(startTick);
  }

  /// Convierte un instante en milisegundos a su tick entero mas cercano en [ppq] = 960.
  int msToTicks(double ms) {
    if (!ms.isFinite || ms <= 0.0) return 0;

    var elapsedMs = 0.0;
    for (int i = 0; i < events.length; i++) {
      final current = events[i];
      final hasNext = i + 1 < events.length;
      if (!hasNext) {
        final remainingMs = ms - elapsedMs;
        final ticks = (remainingMs * current.quarterBpm * ppq) / 60000.0;
        return current.tick + ticks.round();
      }

      final next = events[i + 1];
      final spanTicks = next.tick - current.tick;
      if (spanTicks <= 0) continue;

      final double segDurationMs;
      final b0 = current.quarterBpm;
      final b1 = next.quarterBpm;
      final isLinearRamp =
          current.curve == TempoCurveType.linear && (b1 - b0).abs() > 1e-9;

      if (isLinearRamp) {
        segDurationMs =
            ((60000.0 * spanTicks) / (ppq * (b1 - b0))) * math.log(b1 / b0);
      } else {
        segDurationMs = (spanTicks * 60000.0) / (b0 * ppq);
      }

      if (ms <= elapsedMs + segDurationMs) {
        final localMs = ms - elapsedMs;
        if (isLinearRamp) {
          final k = (ppq * (b1 - b0)) / (60000.0 * spanTicks);
          final bt = b0 * math.exp(k * localMs);
          final localTicks = ((bt - b0) / (b1 - b0)) * spanTicks;
          return current.tick + localTicks.round();
        }
        final localTicks = (localMs * b0 * ppq) / 60000.0;
        return current.tick + localTicks.round();
      }

      elapsedMs += segDurationMs;
    }

    return events.last.tick;
  }

  int _segmentIndexForTick(int tick) {
    var low = 0;
    var high = events.length - 1;
    var result = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (events[mid].tick <= tick) {
        result = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }

  /// Convierte un valor MIDI `0xFF 0x51` (microsegundos por negra) a BPM.
  static double bpmFromMicrosecondsPerQuarter(int microsecondsPerQuarter) {
    if (microsecondsPerQuarter <= 0) return 120.0;
    return 60000000.0 / microsecondsPerQuarter;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'events': events.map((e) => e.toJson()).toList(),
  };

  factory TempoMap.fromJson(Map<String, dynamic> json) {
    final raw = json['events'] as List<dynamic>? ?? const [];
    final parsed = raw
        .whereType<Map<String, dynamic>>()
        .map(TempoEvent.fromJson)
        .toList();
    return TempoMap.fromEvents(parsed);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TempoMap || runtimeType != other.runtimeType) return false;
    if (events.length != other.events.length) return false;
    for (int i = 0; i < events.length; i++) {
      if (events[i] != other.events[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(events);
}

/// Funcion canonica unica para convertir una posicion en ticks (PPQ = 960)
/// a milisegundos acumulados utilizando el [tempoMap] de la obra.
double ticksToMs(int tick, TempoMap tempoMap) => tempoMap.ticksToMs(tick);

/// Calcula la duracion exacta en milisegundos de un span de [durationTicks]
/// comenzando en [startTick] dentro de [tempoMap].
double tickDurationToMs(
  int durationTicks,
  TempoMap tempoMap, {
  int startTick = 0,
}) => tempoMap.spanToMs(startTick, startTick + durationTicks);

/// Funcion inversa canonica: convierte milisegundos acumulados a tick entero en PPQ = 960.
int msToTicks(double ms, TempoMap tempoMap) => tempoMap.msToTicks(ms);
