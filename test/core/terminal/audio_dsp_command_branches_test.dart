import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_device_matrix_entity.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/audio/domain/i_studio_master_clock_service.dart';
import 'package:tunner/core/audio/domain/studio_transport_status.dart';
import 'package:tunner/core/audio/domain/reverb/schroeder_reverb_engine.dart';
import 'package:tunner/core/audio/domain/spatial/binaural_panner_engine.dart';
import 'package:tunner/core/concurrency/domain/i_heavy_compute_runner.dart';
import 'package:tunner/core/terminal/application/handlers/audio_dsp_command_handler.dart';

class _Matrix implements IStudioAudioDeviceMatrixService {
  @override
  AudioDeviceMatrixEntity matrix =
      AudioDeviceMatrixEntity.defaultConfiguration();
  String? route;
  String? input;
  @override
  void setMasterGainDb(double db) => matrix = matrix.copyWith(masterGain: 0.5);
  @override
  void toggleMute() => matrix = matrix.copyWith(isMuted: !matrix.isMuted);
  @override
  void toggleDim() => matrix = matrix.copyWith(isDimmed: !matrix.isDimmed);
  @override
  void toggleMono() => matrix = matrix.copyWith(isMono: !matrix.isMono);
  @override
  void setEqLow(double db) => matrix = matrix.copyWith(eqLowDb: db);
  @override
  void setEqMid(double db) => matrix = matrix.copyWith(eqMidDb: db);
  @override
  void setEqHigh(double db) => matrix = matrix.copyWith(eqHighDb: db);
  @override
  void toggleEqBypass() =>
      matrix = matrix.copyWith(isEqBypassed: !matrix.isEqBypassed);
  @override
  void setCompThreshold(double db) =>
      matrix = matrix.copyWith(compThresholdDb: db);
  @override
  void setCompRatio(double ratio) => matrix = matrix.copyWith(compRatio: ratio);
  @override
  void toggleCompBypass() =>
      matrix = matrix.copyWith(isCompBypassed: !matrix.isCompBypassed);
  @override
  void setChannelRouting(String channel, String destination) =>
      route = '$channel:$destination';
  @override
  Future<void> startMasterRecording(String path) async {}
  @override
  Future<String?> stopMasterRecording() async => 'recording.wav';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Output implements IStudioAudioEngine {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Input implements IStudioAudioInputEngine {
  String? selected;
  @override
  Future<List<AudioDeviceEntity>> listInputDevices() async => [
    AudioDeviceEntity.systemDefault(),
  ];
  @override
  Future<void> setInputDevice(String id) async => selected = id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Clock implements IStudioMasterClockService {
  @override
  double bpm = 120;
  @override
  int currentBeat = 1;
  @override
  int currentMeasure = 1;
  @override
  StudioTransportStatus status = StudioTransportStatus.stopped;
  @override
  void setBpm(double value) => bpm = value;
  @override
  void startTransport({double? bpm}) => status = StudioTransportStatus.playing;
  @override
  void pauseTransport() => status = StudioTransportStatus.paused;
  @override
  void stopTransport() => status = StudioTransportStatus.stopped;
  @override
  void registerTap() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Matrix matrix;
  late _Input input;
  late _Clock clock;
  late SchroederReverbEngine reverb;
  late BinauralPannerEngine spatial;
  late AudioDspCommandHandler handler;

  setUp(() {
    matrix = _Matrix();
    input = _Input();
    clock = _Clock();
    reverb = SchroederReverbEngine();
    spatial = BinauralPannerEngine();
    handler = AudioDspCommandHandler(
      getOutputEngine: () => _Output(),
      getInputEngine: () => input,
      getMatrixService: () => matrix,
      getClockService: () => clock,
      getReverbEngine: () => reverb,
      getSpatialEngine: () => spatial,
      getNativeDspBridge: () => null,
      getMasterDspChain: () => null,
      heavyComputeRunner: const InlineHeavyComputeRunner(),
    );
  });

  Future<bool> run(String domain, List<String> args) async =>
      (await handler.execute(domain, args, '')).isSuccess;

  test(
    'controls hardware, master, EQ and compressor with input validation',
    () async {
      expect(await run('io', ['list']), isTrue);
      expect(await run('io', ['set-input', 'usb']), isTrue);
      expect(input.selected, 'usb');
      expect(await run('io', []), isFalse);
      expect(await run('io', ['set-input']), isFalse);
      expect(await run('io', ['unknown']), isFalse);
      expect(await run('dsp', []), isTrue);
      expect(await run('dsp', ['bench']), isFalse);
      expect(await run('master', []), isTrue);
      for (final action in ['mute', 'dim', 'mono', 'rec', 'stop-rec']) {
        expect(await run('master', [action]), isTrue);
      }
      expect(await run('master', ['gain', '-3']), isTrue);
      expect(await run('master', ['gain', 'bad']), isFalse);
      expect(await run('master', ['gain']), isFalse);
      expect(await run('master', ['bad']), isFalse);
      expect(await run('eq', []), isTrue);
      for (final band in ['low', 'mid', 'high']) {
        expect(await run('eq', [band, '2']), isTrue);
      }
      expect(matrix.matrix.eqHighDb, 2);
      expect(await run('eq', ['bypass']), isTrue);
      expect(await run('eq', ['low']), isFalse);
      expect(await run('eq', ['low', 'bad']), isFalse);
      expect(await run('eq', ['bad', '1']), isFalse);
      expect(await run('comp', []), isTrue);
      expect(await run('comp', ['thresh', '-12']), isTrue);
      expect(await run('comp', ['ratio', '4']), isTrue);
      expect(await run('comp', ['bypass']), isTrue);
      expect(matrix.matrix.compRatio, 4);
      expect(await run('comp', ['ratio']), isFalse);
      expect(await run('comp', ['thresh', 'bad']), isFalse);
      expect(await run('comp', ['bad']), isFalse);
      expect(await run('route', ['drums', 'cue']), isTrue);
      expect(matrix.route, 'drums:cue');
      expect(await run('route', ['drums', 'bad']), isFalse);
      expect(await run('route', []), isFalse);
    },
  );

  test('controls transport, reverb and spatial position', () async {
    expect(await run('clock', []), isTrue);
    for (final action in ['play', 'pause', 'stop', 'tap']) {
      expect(await run('clock', [action]), isTrue);
    }
    expect(await run('clock', ['bpm', '95']), isTrue);
    expect(clock.bpm, 95);
    expect(await run('clock', ['bpm', 'bad']), isFalse);
    expect(await run('clock', ['bad']), isFalse);
    expect(await run('reverb', ['status']), isTrue);
    for (final param in ['room', 'damp', 'wet', 'dry', 'width']) {
      expect(await run('reverb', [param, '0.4']), isTrue);
    }
    expect(reverb.wetMix, 0.4);
    expect(await run('reverb', ['wet', 'bad']), isFalse);
    expect(await run('reverb', ['bad', '0.4']), isFalse);
    expect(await run('spatial', []), isTrue);
    for (final param in ['az', 'elev', 'dist']) {
      expect(await run('spatial', [param, '1']), isTrue);
    }
    expect(await run('spatial', ['dist', '0']), isFalse);
    expect(await run('spatial', ['pan', 'bad']), isFalse);
    expect(await run('spatial', ['reset']), isTrue);
    expect(await run('spatial', ['bad', '1']), isFalse);
    expect(await run('unknown', []), isFalse);
  });
}
