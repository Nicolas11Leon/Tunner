import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/audio/domain/audio_device_matrix_entity.dart';
import '../../../core/audio/domain/audio_pcm_frame.dart';
import '../../../core/audio/domain/i_studio_audio_channel.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../domain/i_vault_overdub_service.dart';
import '../domain/vault_loopback_profile.dart';
import '../domain/vault_loopback_signal.dart';

/// Coordina exclusivamente la captura que inicia y el canal precargado de la Bóveda.
class VaultOverdubService implements IVaultOverdubService {
  static const profilePath = 'media_vault/loopback_profiles.json';
  static const maxTakeSeconds = 300;

  final IStudioAudioInputEngine input;
  final IStudioAudioEngine output;
  final AudioDeviceMatrixEntity Function() matrix;
  final StudioFileSystemRepository storage;

  VaultOverdubService({
    required this.input,
    required this.output,
    required this.matrix,
    required this.storage,
  });

  StreamSubscription<AudioPcmFrame>? _subscription;
  IStudioAudioChannel? _channel;
  BytesBuilder? _pcm;
  VaultAudioRoute? _activeRoute;
  Object? _failure;
  bool _ownsCapture = false;
  bool _busy = false;
  bool _taking = false;
  int _anchor = 0;
  int _delay = 0;
  int _generation = 0;
  Duration _countIn = Duration.zero;

  VaultAudioRoute get _route {
    final m = matrix();
    return VaultAudioRoute(
      m.activeInputDevice.id,
      m.activeOutputDevice.id,
      m.sampleRate,
      m.bufferSize,
    );
  }

  void _checkRoute(VaultAudioRoute route) {
    if (_route.key != route.key) {
      throw StateError('Cambió la ruta de audio. Vuelve a calibrar.');
    }
  }

  Future<Map<String, dynamic>> _profiles() async {
    Uint8List bytes;
    try {
      bytes = await storage.readFile(profilePath);
    } catch (_) {
      return {};
    }
    if (bytes.isEmpty) return {};
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Perfiles de retorno inválidos.');
    }
    return data;
  }

  @override
  Future<VaultLoopbackProfile?> currentProfile() async {
    final route = _route;
    if (!route.identifiable) return null;
    return VaultLoopbackProfile.fromJson(
      (await _profiles())[route.key],
      route.sampleRate,
    );
  }

  Future<void> _open(
    VaultAudioRoute route,
    Uint8List wav,
    int generation,
  ) async {
    if (!route.identifiable) {
      throw StateError(
        'Selecciona dispositivos de entrada y salida identificables.',
      );
    }
    if (input.isCapturing) {
      throw StateError(
        'La entrada está siendo utilizada por otra herramienta.',
      );
    }
    final devices = await input.listInputDevices();
    if (!devices.any((d) => d.id == route.inputId)) {
      throw StateError('La entrada seleccionada no está disponible.');
    }
    await input.setInputDevice(route.inputId);
    _checkRoute(route);
    final channel = output.getChannel('media-vault-overdub');
    _channel = channel;
    await channel.loadSource(bytes: wav, title: 'Bóveda: toma');
    // Preparar el slot antes de medir: copiar un acompañamiento largo al motor
    // puede tardar mucho más que copiar la señal de referencia.
    await channel.setVolume(0);
    await channel.play();
    await channel.pause();
    await channel.seek(Duration.zero);
    await channel.setVolume(0.85);
    _checkRoute(route);
    if (generation != _generation || input.isCapturing) {
      throw StateError('La captura fue cancelada o está ocupada.');
    }
    _activeRoute = route;
    final pcm = BytesBuilder();
    _pcm = pcm;
    _failure = null;
    final first = Completer<void>();
    _subscription = input.pcmFrameStream.listen(
      (frame) {
        if (frame.sampleRate != route.sampleRate ||
            frame.channels != 1 ||
            frame.rawBytes.length.isOdd) {
          _failure = StateError(
            'La entrada no entrega PCM mono a la frecuencia calibrada.',
          );
        } else if (pcm.length + frame.rawBytes.length >
            ((maxTakeSeconds + 3) * route.sampleRate +
                    (_countIn.inMicroseconds * route.sampleRate / 1000000)
                        .ceil()) *
                2) {
          _failure = StateError('La toma superó el límite de cinco minutos.');
        } else if (_failure == null) {
          pcm.add(frame.rawBytes);
        }
        if (!first.isCompleted) first.complete();
      },
      onError: (Object error) {
        _failure = error;
        if (!first.isCompleted) first.completeError(error);
      },
      onDone: () {
        _failure = StateError('La entrada de audio se desconectó.');
        if (!first.isCompleted) first.completeError(_failure!);
      },
    );
    await input.startCapture(
      sampleRate: route.sampleRate,
      bufferSize: route.bufferSize,
    );
    _ownsCapture = input.isCapturing;
    if (!_ownsCapture) throw StateError('No se pudo iniciar la entrada.');
    await first.future.timeout(const Duration(seconds: 4));
    if (_failure != null) throw _failure!;
    if (generation != _generation) throw StateError('Captura cancelada.');
    _checkRoute(route);
    _anchor = pcm.length;
  }

  Future<void> _release() async {
    final sub = _subscription;
    _subscription = null;
    await sub?.cancel();
    if (_ownsCapture) {
      _ownsCapture = false;
      await input.stopCapture();
    }
    final channel = _channel;
    _channel = null;
    await channel?.stop();
    _pcm = null;
    _activeRoute = null;
    _taking = false;
    _countIn = Duration.zero;
  }

  @override
  Future<VaultLoopbackProfile> calibrate() async {
    if (_busy || _taking) {
      throw StateError('Hay una operación de audio activa.');
    }
    _busy = true;
    final generation = _generation;
    final route = _route;
    try {
      if (!route.identifiable) {
        throw StateError(
          'Selecciona dispositivos de entrada y salida identificables.',
        );
      }
      final reference = VaultLoopbackSignal.reference(route.sampleRate);
      await _open(
        route,
        VaultLoopbackSignal.wav(reference, route.sampleRate),
        generation,
      );
      await _channel!.play();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (generation != _generation) throw StateError('Calibración cancelada.');
      _checkRoute(route);
      if (_failure != null) throw _failure!;
      final captured = _pcm!.takeBytes();
      final afterAnchor = Uint8List.sublistView(captured, _anchor);
      await _release();
      final result = await Isolate.run(
        () => VaultLoopbackSignal.estimate(
          reference,
          afterAnchor,
          route.sampleRate,
        ),
      );
      if (result == null) {
        throw StateError(
          'No se detectó un retorno fiable. Revisa la conexión física y el nivel.',
        );
      }
      if (generation != _generation) throw StateError('Calibración cancelada.');
      _checkRoute(route);
      final profile = VaultLoopbackProfile(result.delay, result.score);
      final profiles = await _profiles();
      profiles[route.key] = profile.toJson();
      await storage.saveFile(
        relativePath: profilePath,
        bytes: Uint8List.fromList(utf8.encode(jsonEncode(profiles))),
      );
      return profile;
    } finally {
      await _release();
      _busy = false;
    }
  }

  @override
  Future<void> startTake(
    Uint8List backingWav, {
    Duration countIn = Duration.zero,
  }) async {
    if (_busy || _taking) {
      throw StateError('Hay una operación de audio activa.');
    }
    if (countIn.isNegative || countIn > const Duration(seconds: 384)) {
      throw ArgumentError.value(countIn, 'countIn');
    }
    _countIn = countIn;
    _busy = true;
    final generation = _generation;
    try {
      final route = _route;
      final profile = await currentProfile();
      if (profile == null) {
        throw StateError('Calibra primero esta ruta de audio.');
      }
      _delay = profile.delayFrames;
      await _open(route, backingWav, generation);
      await _channel!.play();
      if (generation != _generation) throw StateError('Toma cancelada.');
      _taking = true;
    } catch (_) {
      await _release();
      rethrow;
    } finally {
      _busy = false;
    }
  }

  @override
  Future<Uint8List> stopTake({int? maxDurationMs}) async {
    if (!_taking || _busy) throw StateError('No hay una toma activa.');
    _busy = true;
    try {
      final route = _activeRoute!;
      _checkRoute(route);
      if (_failure != null) throw _failure!;
      final channel = _channel;
      _channel = null;
      await channel?.stop();
      // La última muestra interpretada todavía está atravesando la entrada.
      if (_delay > 0) {
        await Future<void>.delayed(
          Duration(microseconds: (_delay * 1000000 / route.sampleRate).ceil()),
        );
      }
      _checkRoute(route);
      if (_failure != null) throw _failure!;
      await _subscription?.cancel();
      _subscription = null;
      final bytes = _pcm!.takeBytes();
      final countInFrames =
          (_countIn.inMicroseconds * route.sampleRate / 1000000).round();
      final start = _anchor + (_delay + countInFrames) * 2;
      if (start >= bytes.length) {
        throw StateError('La toma no contiene audio después del retardo.');
      }
      final end = maxDurationMs == null
          ? bytes.length
          : (start + (maxDurationMs * route.sampleRate ~/ 1000) * 2).clamp(
              start,
              bytes.length,
            );
      final wav = VaultLoopbackSignal.wav(
        Uint8List.sublistView(bytes, start, end),
        route.sampleRate,
      );
      return wav;
    } finally {
      await _release();
      _busy = false;
    }
  }

  @override
  Future<void> cancel() async {
    _generation++;
    // Una operación en curso libera sus propios recursos al observar la cancelación.
    if (_busy) return;
    await _release();
  }
}
