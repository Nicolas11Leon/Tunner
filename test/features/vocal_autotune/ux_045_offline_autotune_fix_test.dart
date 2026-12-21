import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/guided_lessons/domain/guided_lesson_evaluator.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/practice_recorder/domain/multitrack_session_entity.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/vocal_autotune/data/local_vocal_take_file_gateway.dart';
import 'package:tunner/features/vocal_autotune/domain/autotune_config_entity.dart';
import 'package:tunner/features/vocal_autotune/domain/i_vocal_take_file_gateway.dart';
import 'package:tunner/features/vocal_autotune/domain/vocal_autotune_processor.dart';
import 'package:tunner/features/vocal_autotune/presentation/vocal_autotune_modal.dart';
import 'package:tunner/features/vocal_autotune/presentation/vocal_pedagogy_controller.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _FakeMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

class _StubVocalTakeFileGateway implements IVocalTakeFileGateway {
  final Future<Uint8List?> Function(String filePath) onRead;
  final Future<String?> Function({
    required String originalFilePath,
    required String takeId,
    required Uint8List bytes,
  })
  onSave;

  int readCalls = 0;
  int saveCalls = 0;

  _StubVocalTakeFileGateway({required this.onRead, required this.onSave});

  @override
  Future<Uint8List?> readTakeBytes(String filePath) {
    readCalls++;
    return onRead(filePath);
  }

  @override
  Future<String?> saveAutoTunedWavBytes({
    required String originalFilePath,
    required String takeId,
    required Uint8List bytes,
  }) {
    saveCalls++;
    return onSave(
      originalFilePath: originalFilePath,
      takeId: takeId,
      bytes: bytes,
    );
  }
}

Uint8List _buildPcm16MonoWav({
  required double frequencyHz,
  required int sampleRate,
  required double durationSeconds,
}) {
  final totalSamples = (sampleRate * durationSeconds).round();
  final dataSize = totalSamples * 2;
  final wav = Uint8List(44 + dataSize);
  final view = ByteData.sublistView(wav);

  wav.setRange(0, 4, 'RIFF'.codeUnits);
  view.setUint32(4, 36 + dataSize, Endian.little);
  wav.setRange(8, 12, 'WAVE'.codeUnits);
  wav.setRange(12, 16, 'fmt '.codeUnits);
  view.setUint32(16, 16, Endian.little);
  view.setUint16(20, 1, Endian.little);
  view.setUint16(22, 1, Endian.little);
  view.setUint32(24, sampleRate, Endian.little);
  view.setUint32(28, sampleRate * 2, Endian.little);
  view.setUint16(32, 2, Endian.little);
  view.setUint16(34, 16, Endian.little);
  wav.setRange(36, 40, 'data'.codeUnits);
  view.setUint32(40, dataSize, Endian.little);

  for (var i = 0; i < totalSamples; i++) {
    final s = 0.65 * math.sin(2.0 * math.pi * frequencyHz * (i / sampleRate));
    final pcm16 = (s * 32767.0).round().clamp(-32768, 32767);
    view.setInt16(44 + i * 2, pcm16, Endian.little);
  }
  return wav;
}

double _estimateDominantFreqByZeroCrossings(
  Uint8List wavBytes,
  int sampleRate,
) {
  final totalFrames = (wavBytes.length - 44) ~/ 2;
  final view = ByteData.sublistView(wavBytes, 44);
  final samples = Float64List(totalFrames);
  for (var i = 0; i < totalFrames; i++) {
    samples[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
  }
  const start = 200;
  final end = math.max(start, samples.length - 200);
  var crossings = 0;
  for (var i = start + 1; i < end; i++) {
    if (samples[i - 1] <= 0.0 && samples[i] > 0.0) {
      crossings++;
    }
  }
  final durationSec = (end - start) / sampleRate;
  return durationSec > 0 ? crossings / durationSec : 0.0;
}

PracticeTakeEntity _buildOffPitchTake({
  required String id,
  required String filePath,
  double frequencyHz = 430.0,
}) {
  return PracticeTakeEntity(
    id: id,
    name: 'Toma Desafinada',
    timestamp: DateTime(2026, 12, 20),
    duration: const Duration(milliseconds: 400),
    filePath: filePath,
    pitchTrack: List.generate(
      8,
      (i) => TimedPitchSample(
        timeMs: i * 50,
        frequencyHz: frequencyHz,
        centsDeviation: -39.8,
        targetNoteName: 'La4',
      ),
    ),
  );
}

Widget _wrapModal(TunerViewModel viewModel) {
  return MaterialApp(
    home: Scaffold(
      body: ChangeNotifierProvider<TunerViewModel>.value(
        value: viewModel,
        child: const VocalAutoTuneModal(),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UX-045 (#1323): Offline AutoTune no-op, error & progress fixes', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('ux_045_autotune_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'applyAutoTuneToRecordingTake tunes WAV samples even when Live AutoTune switch is OFF',
      () async {
        const sampleRate = 44100;
        final rawWav = _buildPcm16MonoWav(
          frequencyHz: 430.0,
          sampleRate: sampleRate,
          durationSeconds: 0.40,
        );
        final rawFile = File('${tempDir.path}/raw_off_switch.wav')
          ..writeAsBytesSync(rawWav, flush: true);

        final take = _buildOffPitchTake(
          id: 'take_live_off',
          filePath: rawFile.path,
        );
        final session = MultiTrackSessionEntity(
          id: 'sess_off',
          title: 'Test',
          createdAt: DateTime(2026, 12, 20),
          bpm: 120,
          takes: [take],
        );

        final processor = VocalAutoTuneProcessor(
          config: const AutoTuneConfigEntity(
            isEnabled: false,
            scaleRoot: 0,
            scaleType: VocalScaleType.chromatic,
            retuneSpeedMs: 0.0,
            correctionAmount: 1.0,
            formantPreservation: true,
          ),
        );

        final controller = VocalPedagogyController(
          guidedLessonEvaluator: GuidedLessonEvaluator(),
          autoTuneProcessor: processor,
          vocalTakeFileGateway: const LocalVocalTakeFileGateway(),
          logger: const NoOpStudioLogger(),
          onNotify: () {},
          onAutoSave: () {},
        );

        expect(controller.isAutoTuneActive, isFalse);

        final result = await controller.applyAutoTuneToRecordingTake(
          session: session,
          takeId: take.id,
        );

        expect(result, isNotNull);
        expect(controller.isAutoTuneActive, isFalse);
        expect(result!.tunedTake.filePath, endsWith('_autotuned.wav'));
        expect(result.tunedTake.filePath, isNot(equals(rawFile.path)));

        final tunedBytes = File(result.tunedTake.filePath).readAsBytesSync();
        expect(tunedBytes, isNot(equals(rawWav)));

        final origFreq = _estimateDominantFreqByZeroCrossings(
          rawWav,
          sampleRate,
        );
        final tunedFreq = _estimateDominantFreqByZeroCrossings(
          tunedBytes,
          sampleRate,
        );
        expect(origFreq, closeTo(430.0, 5.0));
        expect(tunedFreq, closeTo(440.0, 6.0));
      },
    );

    test(
      'applyAutoTuneToRecordingTake propagates gateway write and read errors instead of fake success',
      () async {
        final rawWav = _buildPcm16MonoWav(
          frequencyHz: 430.0,
          sampleRate: 44100,
          durationSeconds: 0.25,
        );
        final take = _buildOffPitchTake(
          id: 'take_io_fail',
          filePath: '${tempDir.path}/source.wav',
        );
        final session = MultiTrackSessionEntity(
          id: 'sess_err',
          title: 'Err',
          createdAt: DateTime(2026, 12, 20),
          bpm: 120,
          takes: [take],
        );

        final throwingWriteGateway = _StubVocalTakeFileGateway(
          onRead: (_) async => rawWav,
          onSave:
              ({
                required originalFilePath,
                required takeId,
                required bytes,
              }) async => throw const FileSystemException('Disk full'),
        );

        final controllerWriteThrow = VocalPedagogyController(
          guidedLessonEvaluator: GuidedLessonEvaluator(),
          autoTuneProcessor: VocalAutoTuneProcessor(
            config: const AutoTuneConfigEntity(isEnabled: false),
          ),
          vocalTakeFileGateway: throwingWriteGateway,
          onNotify: () {},
          onAutoSave: () {},
        );

        await expectLater(
          controllerWriteThrow.applyAutoTuneToRecordingTake(
            session: session,
            takeId: take.id,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(session.takes, hasLength(1));

        final nullWriteGateway = _StubVocalTakeFileGateway(
          onRead: (_) async => rawWav,
          onSave:
              ({
                required originalFilePath,
                required takeId,
                required bytes,
              }) async => null,
        );

        final controllerNullWrite = VocalPedagogyController(
          guidedLessonEvaluator: GuidedLessonEvaluator(),
          autoTuneProcessor: VocalAutoTuneProcessor(
            config: const AutoTuneConfigEntity(isEnabled: false),
          ),
          vocalTakeFileGateway: nullWriteGateway,
          onNotify: () {},
          onAutoSave: () {},
        );

        await expectLater(
          controllerNullWrite.applyAutoTuneToRecordingTake(
            session: session,
            takeId: take.id,
          ),
          throwsStateError,
        );

        final missingReadGateway = _StubVocalTakeFileGateway(
          onRead: (_) async => null,
          onSave:
              ({
                required originalFilePath,
                required takeId,
                required bytes,
              }) async => '${tempDir.path}/should_not_save.wav',
        );

        final controllerMissingRead = VocalPedagogyController(
          guidedLessonEvaluator: GuidedLessonEvaluator(),
          autoTuneProcessor: VocalAutoTuneProcessor(
            config: const AutoTuneConfigEntity(isEnabled: false),
          ),
          vocalTakeFileGateway: missingReadGateway,
          onNotify: () {},
          onAutoSave: () {},
        );

        await expectLater(
          controllerMissingRead.applyAutoTuneToRecordingTake(
            session: session,
            takeId: take.id,
          ),
          throwsStateError,
        );
        expect(missingReadGateway.saveCalls, equals(0));
      },
    );

    testWidgets(
      'Modal tapping Afinar with Live OFF tunes WAV and displays success SnackBar',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        const sampleRate = 44100;
        final rawWav = _buildPcm16MonoWav(
          frequencyHz: 430.0,
          sampleRate: sampleRate,
          durationSeconds: 0.35,
        );
        final rawFile = File('${tempDir.path}/modal_live_off.wav')
          ..writeAsBytesSync(rawWav, flush: true);

        final viewModel = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
          vocalTakeFileGateway: const LocalVocalTakeFileGateway(),
        );
        addTearDown(viewModel.dispose);

        viewModel.updateAutoTuneConfig(
          const AutoTuneConfigEntity(
            isEnabled: false,
            retuneSpeedMs: 0.0,
            correctionAmount: 1.0,
          ),
        );
        final take = _buildOffPitchTake(
          id: 'modal_off_take',
          filePath: rawFile.path,
        );
        viewModel.addPracticeTake(take);

        await tester.pumpWidget(_wrapModal(viewModel));
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.isAutoTuneActive, isFalse);

        final afinarBtn = find.byKey(Key('autotune_take_btn_${take.id}'));
        await tester.ensureVisible(afinarBtn);
        await tester.tap(afinarBtn);
        await tester.pump();
        for (
          var i = 0;
          i < 100 && viewModel.multiTrackSession.takes.length < 2;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.multiTrackSession.takes, hasLength(2));
        final tunedTake = viewModel.multiTrackSession.takes.last;
        expect(tunedTake.filePath, endsWith('_autotuned.wav'));
        final tunedBytes = File(tunedTake.filePath).readAsBytesSync();
        expect(tunedBytes, isNot(equals(rawWav)));
        expect(
          _estimateDominantFreqByZeroCrossings(tunedBytes, sampleRate),
          closeTo(440.0, 6.0),
        );
        expect(find.textContaining('Toma afinada creada:'), findsOneWidget);
      },
    );

    testWidgets(
      'Modal shows error SnackBar and avoids fake take when gateway write fails',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final rawWav = _buildPcm16MonoWav(
          frequencyHz: 430.0,
          sampleRate: 44100,
          durationSeconds: 0.25,
        );
        final failingGateway = _StubVocalTakeFileGateway(
          onRead: (_) async => rawWav,
          onSave:
              ({
                required originalFilePath,
                required takeId,
                required bytes,
              }) async => throw const FileSystemException('Read-only disk'),
        );

        final viewModel = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
          vocalTakeFileGateway: failingGateway,
        );
        addTearDown(viewModel.dispose);

        final take = _buildOffPitchTake(
          id: 'modal_fail_take',
          filePath: '${tempDir.path}/modal_fail.wav',
        );
        viewModel.addPracticeTake(take);

        await tester.pumpWidget(_wrapModal(viewModel));
        await tester.pump(const Duration(milliseconds: 50));

        final afinarBtn = find.byKey(Key('autotune_take_btn_${take.id}'));
        await tester.ensureVisible(afinarBtn);
        await tester.tap(afinarBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.multiTrackSession.takes, hasLength(1));
        expect(find.textContaining('Toma afinada creada'), findsNothing);
        expect(find.textContaining('Error al afinar'), findsOneWidget);
      },
    );

    testWidgets(
      'Modal disables Afinar button and shows CircularProgressIndicator while tuning is in flight',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final rawWav = _buildPcm16MonoWav(
          frequencyHz: 430.0,
          sampleRate: 44100,
          durationSeconds: 0.25,
        );
        final saveCompleter = Completer<String?>();
        final delayedGateway = _StubVocalTakeFileGateway(
          onRead: (_) async => rawWav,
          onSave:
              ({required originalFilePath, required takeId, required bytes}) =>
                  saveCompleter.future,
        );

        final viewModel = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
          vocalTakeFileGateway: delayedGateway,
        );
        addTearDown(viewModel.dispose);

        final take = _buildOffPitchTake(
          id: 'modal_flight_take',
          filePath: '${tempDir.path}/modal_flight.wav',
        );
        viewModel.addPracticeTake(take);

        await tester.pumpWidget(_wrapModal(viewModel));
        await tester.pump(const Duration(milliseconds: 50));

        final btnFinder = find.byKey(Key('autotune_take_btn_${take.id}'));
        await tester.ensureVisible(btnFinder);
        await tester.tap(btnFinder);
        await tester.pump();

        // While in flight: button disabled, progress indicator shown, duplicate tap ignored.
        final inFlightButton = tester.widget<ElevatedButton>(btnFinder);
        expect(inFlightButton.onPressed, isNull);
        expect(inFlightButton.enabled, isFalse);
        expect(
          find.descendant(
            of: btnFinder,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(find.text('Afinando...'), findsOneWidget);

        await tester.tap(btnFinder, warnIfMissed: false);
        await tester.pump();
        expect(delayedGateway.saveCalls, equals(1));

        saveCompleter.complete('${tempDir.path}/modal_flight_autotuned.wav');
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 50));

        final completedButton = tester.widget<ElevatedButton>(btnFinder);
        expect(completedButton.onPressed, isNotNull);
        expect(completedButton.enabled, isTrue);
        expect(
          find.descendant(
            of: btnFinder,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: btnFinder, matching: find.text('Afinar')),
          findsOneWidget,
        );
        expect(viewModel.multiTrackSession.takes, hasLength(2));
        expect(find.textContaining('Toma afinada creada:'), findsOneWidget);
      },
    );
  });
}
