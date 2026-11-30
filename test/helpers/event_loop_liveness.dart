import 'dart:async';

/// Resultado de medir cuanto progreso hizo el event loop principal mientras
/// corria una operacion. Ver `DOC-PERF-2026-107`, seccion 5.2 para la
/// derivacion de la metrica.
class EventLoopLiveness {
  const EventLoopLiveness({
    required this.duration,
    required this.observedTicks,
    required this.period,
  });

  /// Duracion total D de la operacion medida.
  final Duration duration;

  /// Ticks N_obs entregados por `Timer.periodic(period)` durante la operacion.
  final int observedTicks;

  /// Periodo del latido (5 ms en las pruebas de offload).
  final Duration period;

  /// N_esp = D / periodo: ticks esperados con un event loop libre.
  double get expectedTicks =>
      duration.inMicroseconds / period.inMicroseconds.toDouble();

  /// L = N_obs / N_esp, acotado a [0, 1]. Un bloqueo continuo da L ~ 0; un
  /// event loop libre da L ~ 1.
  double get ratio {
    final expected = expectedTicks;
    if (expected <= 0) return 1.0;
    return (observedTicks / expected).clamp(0.0, 1.0);
  }

  @override
  String toString() =>
      'EventLoopLiveness(D=${duration.inMilliseconds} ms, '
      'N_obs=$observedTicks, N_esp=${expectedTicks.toStringAsFixed(1)}, '
      'L=${ratio.toStringAsFixed(3)})';
}

/// Ejecuta [operation] mientras un `Timer.periodic(period)` cuenta ticks en el
/// isolate principal y devuelve la metrica de vitalidad del event loop.
///
/// A diferencia de medir el hueco maximo entre ticks (sensible a un unico
/// tirón del planificador del SO o del GC), la razon L integra todo el
/// intervalo: un jitter aislado de J ms cuesta como maximo J / D de L.
Future<EventLoopLiveness> measureEventLoopLiveness(
  Future<void> Function() operation, {
  Duration period = const Duration(milliseconds: 5),
}) async {
  var ticks = 0;
  final timer = Timer.periodic(period, (_) => ticks++);
  final watch = Stopwatch()..start();
  try {
    await operation();
  } finally {
    watch.stop();
    timer.cancel();
  }
  return EventLoopLiveness(
    duration: watch.elapsed,
    observedTicks: ticks,
    period: period,
  );
}

/// Mide la duracion de [work] ejecutado de forma sincrona en el isolate actual.
Duration measureSyncDuration(void Function() work) {
  final watch = Stopwatch()..start();
  work();
  watch.stop();
  return watch.elapsed;
}

/// Escala un parametro de tamano hasta que el trabajo sincrono tarde al menos
/// [target]. Devuelve el tamano final y la duracion sincrona T_s medida.
///
/// [buildAndRun] recibe el tamano candidato y debe devolver la duracion
/// sincrona del trabajo para ese tamano. El tamano crece multiplicativamente
/// segun el cociente target / T_s (con holgura [headroom] y factor maximo
/// [maxGrowth] por iteracion) hasta alcanzar [maxSize].
({int size, Duration syncDuration}) scaleUntilSyncDuration({
  required int initialSize,
  required int maxSize,
  required Duration Function(int size) buildAndRun,
  Duration target = const Duration(milliseconds: 400),
  double headroom = 1.25,
  double maxGrowth = 8.0,
  int maxIterations = 6,
}) {
  var size = initialSize;
  var duration = buildAndRun(size);
  for (var i = 0; i < maxIterations; i++) {
    if (duration >= target || size >= maxSize) break;
    final measuredUs = duration.inMicroseconds.clamp(1, 1 << 40);
    final growth = (target.inMicroseconds * headroom / measuredUs).clamp(
      1.5,
      maxGrowth,
    );
    size = (size * growth).round().clamp(initialSize, maxSize);
    duration = buildAndRun(size);
  }
  return (size: size, syncDuration: duration);
}
