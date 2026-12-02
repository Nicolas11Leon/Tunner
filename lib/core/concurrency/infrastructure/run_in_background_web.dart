import 'dart:async';

/// Implementacion web: `Isolate.run` y `Isolate.spawn` lanzan
/// `UnsupportedError` en dart2js/dart2wasm, por lo que [job] se ejecuta en el
/// mismo hilo tras ceder un turno al event loop. La funcionalidad se conserva;
/// se pierde unicamente la descarga de computo (`DOC-PERF-2026-107`, 4.6).
Future<R> runInBackground<R>(FutureOr<R> Function() job) async {
  await Future<void>.delayed(Duration.zero);
  return job();
}
