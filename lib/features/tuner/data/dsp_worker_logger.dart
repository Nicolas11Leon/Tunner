import 'dart:isolate';

import '../../../core/logging/domain/i_studio_logger.dart';

/// Aviso del hilo DSP camino del registrador de la sesion.
///
/// Los hilos de Dart no comparten objetos: un registrador enviado al hilo DSP
/// seria una copia. El error y la traza viajan como texto porque no todo objeto
/// puede cruzar de un hilo a otro.
class DspWorkerLogMessage {
  final String tag;
  final String message;
  final String? error;
  final String? stackTrace;
  final bool isError;

  const DspWorkerLogMessage({
    required this.tag,
    required this.message,
    this.error,
    this.stackTrace,
    required this.isError,
  });

  void writeTo(IStudioLogger logger) {
    final trace = stackTrace == null
        ? null
        : StackTrace.fromString(stackTrace!);
    if (isError) {
      logger.error(tag, message, error: error, stackTrace: trace);
    } else {
      logger.warning(tag, message, error: error, stackTrace: trace);
    }
  }
}

/// Registrador del hilo DSP: manda cada aviso al hilo principal.
class DspWorkerLogger implements IStudioLogger {
  final SendPort _toMainPort;

  const DspWorkerLogger(this._toMainPort);

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) => _send(tag, message, error, stackTrace, isError: false);

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) => _send(tag, message, error, stackTrace, isError: true);

  void _send(
    String tag,
    String message,
    Object? error,
    StackTrace? stackTrace, {
    required bool isError,
  }) => _toMainPort.send(
    DspWorkerLogMessage(
      tag: tag,
      message: message,
      error: error?.toString(),
      stackTrace: stackTrace?.toString(),
      isError: isError,
    ),
  );
}
