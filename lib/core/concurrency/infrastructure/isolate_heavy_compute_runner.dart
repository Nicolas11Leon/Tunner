import 'dart:async';

import '../domain/i_heavy_compute_runner.dart';
import 'run_in_background_io.dart'
    if (dart.library.js_interop) 'run_in_background_web.dart'
    as impl;

/// Ejecuta [job] fuera del hilo de UI.
///
/// En plataformas nativas usa `Isolate.run`; en Flutter web (donde los
/// Isolates no existen) ejecuta [job] en el mismo hilo (degradacion explicita,
/// `DOC-PERF-2026-107`, seccion 4.6). Es Dart puro: no importa `package:flutter`
/// para que el servidor MCP AOT (`dart build cli`) pueda compilarlo.
Future<R> runInBackground<R>(FutureOr<R> Function() job) =>
    impl.runInBackground<R>(job);

/// Implementacion de produccion de [IHeavyComputeRunner].
class IsolateHeavyComputeRunner implements IHeavyComputeRunner {
  const IsolateHeavyComputeRunner();

  @override
  Future<R> run<R>(FutureOr<R> Function() job) => runInBackground<R>(job);
}
