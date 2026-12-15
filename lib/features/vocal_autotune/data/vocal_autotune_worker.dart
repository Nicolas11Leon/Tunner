import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import '../domain/autotune_config_entity.dart';
import '../domain/i_vocal_autotune_worker.dart';
import '../domain/vocal_autotune_processor.dart';

/// Serializes vocal DSP in a persistent isolate. At most one block waits
/// behind the active block; superseded blocks complete with null.
class VocalAutoTuneWorker implements IVocalAutoTuneWorker {
  ReceivePort? _receive;
  Isolate? _isolate;
  SendPort? _port;
  _VocalBlock? _active;
  _VocalBlock? _pending;
  AutoTuneConfigEntity? _lastConfig;
  int _revision = 0;
  bool _closed = false;

  @override
  bool get isClosed => _closed;

  @override
  Future<Float64List?> process({
    required Float64List samples,
    required double pitchHz,
    required int sampleRate,
    required AutoTuneConfigEntity config,
  }) {
    if (_closed) return Future.value(null);
    if (!identical(config, _lastConfig)) {
      _lastConfig = config;
      _revision++;
    }
    final block = _VocalBlock(samples, pitchHz, sampleRate, config, _revision);
    _pending?.result.complete(null);
    _pending = block;
    if (_receive == null) {
      unawaited(_start());
    }
    _dispatch();
    return block.result.future;
  }

  Future<void> _start() async {
    final receive = ReceivePort();
    _receive = receive;
    receive.listen((message) {
      if (_closed) return;
      if (message is SendPort) {
        _port = message;
        _dispatch();
      } else if (message is List &&
          message.length == 2 &&
          message.first is int) {
        final active = _active;
        _active = null;
        active?.result.complete(message[1] as Float64List?);
        _dispatch();
      } else {
        dispose();
      }
    });
    try {
      final isolate = await Isolate.spawn(
        _vocalWorkerEntry,
        receive.sendPort,
        onError: receive.sendPort,
        onExit: receive.sendPort,
      );
      if (_closed) {
        isolate.kill(priority: Isolate.immediate);
      } else {
        _isolate = isolate;
      }
    } catch (_) {
      dispose();
    }
  }

  void _dispatch() {
    final port = _port;
    if (port == null || _active != null || _pending == null) return;
    final block = _pending!;
    _pending = null;
    _active = block;
    port.send([
      block.samples,
      block.pitchHz,
      block.sampleRate,
      block.config,
      block.revision,
    ]);
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    _active?.result.complete(null);
    _pending?.result.complete(null);
    _active = null;
    _pending = null;
    _receive?.close();
    _isolate?.kill(priority: Isolate.immediate);
    _port = null;
  }
}

class _VocalBlock {
  final Float64List samples;
  final double pitchHz;
  final int sampleRate;
  final AutoTuneConfigEntity config;
  final int revision;
  final result = Completer<Float64List?>();
  _VocalBlock(
    this.samples,
    this.pitchHz,
    this.sampleRate,
    this.config,
    this.revision,
  );
}

void _vocalWorkerEntry(SendPort output) {
  final input = ReceivePort();
  final processor = VocalAutoTuneProcessor();
  int revision = -1;
  int sequence = 0;
  output.send(input.sendPort);
  input.listen((dynamic message) {
    final id = sequence++;
    try {
      final block = message as List;
      final nextRevision = block[4] as int;
      if (nextRevision != revision) {
        processor.updateConfig(block[3] as AutoTuneConfigEntity);
        revision = nextRevision;
      }
      final samples = processor.processAudioBlock(
        pcmSamples: block[0] as Float64List,
        detectedPitchHz: block[1] as double,
        sampleRate: block[2] as int,
      );
      output.send([id, samples]);
    } catch (_) {
      output.send([id, null]);
    }
  });
}
