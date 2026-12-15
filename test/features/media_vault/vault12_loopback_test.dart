import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_device_matrix_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_channel.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/features/media_vault/data/vault_overdub_service.dart';
import 'package:tunner/features/media_vault/domain/vault_loopback_profile.dart';
import 'package:tunner/features/media_vault/domain/vault_loopback_signal.dart';

void main() {
  test('rechaza silencio, señales ambiguas y perfiles inválidos', () {
    const rate = 32000;
    final ref = VaultLoopbackSignal.reference(rate);
    expect(
      VaultLoopbackSignal.estimate(ref, Uint8List(ref.length + 200), rate),
      isNull,
    );
    final ambiguous = Uint8List(ref.length * 2 + 200)
      ..setRange(0, ref.length, ref)
      ..setRange(ref.length + 200, ref.length * 2 + 200, ref);
    expect(VaultLoopbackSignal.estimate(ref, ambiguous, rate), isNull);
    expect(
      VaultLoopbackProfile.fromJson({
        'delayFrames': -1,
        'correlation': 1,
      }, rate),
      isNull,
    );
    expect(
      const VaultAudioRoute('default', 'out', rate, 256).identifiable,
      isFalse,
    );
  });

  test(
    'calibra por ruta, recorta la toma y libera recursos al cambiar ruta',
    () async {
      final input = _Input();
      final channel = _Channel(input);
      final storage = _Storage();
      var matrix = AudioDeviceMatrixEntity.defaultConfiguration().copyWith(
        activeInputDevice: const AudioDeviceEntity(id: 'in', label: 'Entrada'),
        activeOutputDevice: const AudioDeviceEntity(id: 'out', label: 'Salida'),
        sampleRate: 32000,
        bufferSize: 256,
      );
      final service = VaultOverdubService(
        input: input,
        output: _Output(channel),
        matrix: () => matrix,
        storage: storage,
      );
      expect(await service.currentProfile(), isNull);
      final profile = await service.calibrate();
      expect(profile.delayFrames, channel.delay);
      expect(profile.correlation, closeTo(1, 0.001));
      expect(input.isCapturing, isFalse);
      expect((await service.currentProfile())?.delayFrames, channel.delay);
      expect(
        jsonDecode(utf8.decode(storage.bytes)),
        isA<Map<String, dynamic>>(),
      );
      final ref = VaultLoopbackSignal.reference(32000);
      await service.startTake(VaultLoopbackSignal.wav(ref, 32000));
      final wav = await service.stopTake(maxDurationMs: 160);
      expect(wav.sublist(44), orderedEquals(ref));
      final doubled = Uint8List(ref.length * 2)
        ..setRange(0, ref.length, ref)
        ..setRange(ref.length, ref.length * 2, ref);
      final prefix = Duration(
        microseconds: (ref.length ~/ 2) * 1000000 ~/ 32000,
      );
      await service.startTake(
        VaultLoopbackSignal.wav(doubled, 32000),
        countIn: prefix,
      );
      final trimmed = await service.stopTake(maxDurationMs: 160);
      expect(trimmed.sublist(44), orderedEquals(ref));
      await service.startTake(VaultLoopbackSignal.wav(ref, 32000));
      matrix = matrix.copyWith(bufferSize: 512);
      expect(await service.currentProfile(), isNull);
      await expectLater(service.stopTake(), throwsStateError);
      expect(input.isCapturing, isFalse);
      expect(channel.stops, greaterThanOrEqualTo(3));
      await input.controller.close();
    },
  );

  test('no toma posesión de una captura ajena', () async {
    final input = _Input()..capturing = true;
    final matrix = AudioDeviceMatrixEntity.defaultConfiguration().copyWith(
      activeInputDevice: const AudioDeviceEntity(id: 'in', label: 'Entrada'),
      activeOutputDevice: const AudioDeviceEntity(id: 'out', label: 'Salida'),
    );
    final service = VaultOverdubService(
      input: input,
      output: _Output(_Channel(input)),
      matrix: () => matrix,
      storage: _Storage(),
    );
    await expectLater(service.calibrate(), throwsStateError);
    expect(input.isCapturing, isTrue);
    await input.controller.close();
  });
}

class _Input implements IStudioAudioInputEngine {
  final controller = StreamController<AudioPcmFrame>.broadcast(sync: true);
  bool capturing = false;
  @override
  bool get isCapturing => capturing;
  @override
  Stream<AudioPcmFrame> get pcmFrameStream => controller.stream;
  @override
  Future<List<AudioDeviceEntity>> listInputDevices() async => [
    const AudioDeviceEntity(id: 'in', label: 'Entrada'),
  ];
  @override
  Future<void> setInputDevice(String deviceId) async {}
  @override
  Future<void> startCapture({
    int sampleRate = 44100,
    int bufferSize = 1024,
  }) async {
    capturing = true;
    scheduleMicrotask(
      () => controller.add(
        AudioPcmFrame.silence(numSamples: 32, sampleRate: sampleRate),
      ),
    );
  }

  @override
  Future<void> stopCapture() async {
    capturing = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Channel implements IStudioAudioChannel {
  final _Input input;
  final int delay = 347;
  Uint8List wav = Uint8List(0);
  int stops = 0;
  _Channel(this.input);
  @override
  Future<void> loadSource({
    String? filePath,
    Uint8List? bytes,
    bool loop = false,
    String? title,
  }) async {
    wav = bytes!;
  }

  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> play() async {
    if (!input.isCapturing) return;
    final pcm = Uint8List(delay * 2 + wav.length - 44);
    pcm.setRange(delay * 2, pcm.length, wav, 44);
    input.controller.add(
      AudioPcmFrame.fromPcm16Bytes(bytes: pcm, sampleRate: 32000),
    );
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Output implements IStudioAudioEngine {
  final _Channel channel;
  _Output(this.channel);
  @override
  IStudioAudioChannel getChannel(String channelId) => channel;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Storage extends NoOpStudioFileSystemRepository {
  Uint8List bytes = Uint8List(0);
  @override
  Future<Uint8List> readFile(String relativePath) async => bytes;
  @override
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  }) async {
    this.bytes = bytes;
  }
}
