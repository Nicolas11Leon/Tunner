import 'dart:async';
import 'dart:isolate';

/// Implementacion nativa (VM/AOT): ejecuta [job] en un Isolate secundario con
/// `Isolate.run`. El resultado regresa con `Isolate.exit`, sin copia profunda.
Future<R> runInBackground<R>(FutureOr<R> Function() job) => Isolate.run<R>(job);
