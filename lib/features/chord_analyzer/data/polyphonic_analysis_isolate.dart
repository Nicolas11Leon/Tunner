import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import '../domain/polyphonic_analysis_worker.dart';
import '../domain/polyphonic_multitone_detector.dart';
import '../domain/polyphonic_pitch_entity.dart';

typedef _Request = ({
  Float64List samples,
  double sampleRate,
  double a4Ref,
  PolyphonicResultCallback callback,
});

/// A persistent worker with at most one active and one pending PCM window.
class IsolatePolyphonicAnalysisWorker implements IPolyphonicAnalysisWorker {
  Isolate? _isolate;
  ReceivePort? _port;
  SendPort? _sender;
  _Request? _active;
  _Request? _pending;
  bool _disposed = false;
  bool _starting = false;

  @override
  void submit({
    required List<double> samples,
    required double sampleRate,
    required double a4Ref,
    required PolyphonicResultCallback onResult,
  }) {
    if (_disposed || samples.isEmpty) return;
    _pending = (
      samples: Float64List.fromList(samples),
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      callback: onResult,
    );
    if (_sender != null) {
      _dispatch();
    } else if (!_starting) {
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    _starting = true;
    final port = ReceivePort();
    _port = port;
    port.listen((dynamic message) {
      if (_disposed || _port != port) return;
      if (message is SendPort) {
        _sender = message;
        _dispatch();
      } else if (message is (PolyphonicMultiToneAnalysisResult, double)) {
        final callback = _active?.callback;
        _active = null;
        callback?.call(message.$1, message.$2);
        _dispatch();
      } else if (message is List || message == null) {
        _reset();
      }
    });
    try {
      final isolate = await Isolate.spawn(
        _entry,
        port.sendPort,
        onError: port.sendPort,
        onExit: port.sendPort,
      );
      if (_disposed || _port != port) {
        isolate.kill(priority: Isolate.immediate);
      } else {
        _isolate = isolate;
      }
    } catch (_) {
      if (_port == port) _reset();
    } finally {
      _starting = false;
    }
  }

  void _dispatch() {
    final request = _pending;
    final sender = _sender;
    if (request == null || sender == null || _active != null) return;
    _pending = null;
    _active = request;
    sender.send((
      data: TransferableTypedData.fromList([request.samples]),
      sampleRate: request.sampleRate,
      a4Ref: request.a4Ref,
    ));
  }

  void _reset() {
    _port?.close();
    _port = null;
    _sender = null;
    _active = null;
    _pending = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }

  @override
  Future<PolyphonicAnalysis> analyzeFile({
    required List<double> samples,
    required double sampleRate,
    required double a4Ref,
  }) {
    final data = TransferableTypedData.fromList([
      Float64List.fromList(samples),
    ]);
    return Isolate.run(() => _analyzeFile(data, sampleRate, a4Ref));
  }

  static Future<PolyphonicAnalysis> _analyzeFile(
    TransferableTypedData data,
    double sampleRate,
    double a4Ref,
  ) {
    return InlinePolyphonicAnalysisWorker(
      PolyphonicMultiToneDetector(),
    ).analyzeFile(
      samples: data.materialize().asFloat64List(),
      sampleRate: sampleRate,
      a4Ref: a4Ref,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _reset();
  }

  static void _entry(SendPort output) {
    final input = ReceivePort();
    final analyzer = InlinePolyphonicAnalysisWorker(
      PolyphonicMultiToneDetector(),
    );
    output.send(input.sendPort);
    input.listen((dynamic message) {
      if (message
          is ({TransferableTypedData data, double sampleRate, double a4Ref})) {
        final samples = message.data.materialize().asFloat64List();
        analyzer.submit(
          samples: samples,
          sampleRate: message.sampleRate,
          a4Ref: message.a4Ref,
          onResult: (result, rms) => output.send((result, rms)),
        );
      }
    });
  }
}
