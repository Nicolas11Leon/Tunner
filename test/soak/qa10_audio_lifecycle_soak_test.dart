import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_practice_recorder_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_audio_playback_service.dart';
import 'package:tunner/features/practice_recorder/domain/offline_practice_take_analyzer.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recorder_controller.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';

import '../helpers/studio_test_fakes.dart';

const _maxWaveformSamples = 16384;
const _maxRssGrowthBytes = 128 * 1024 * 1024;

class _SoakRecorderService implements IPracticeRecorderService {
  final StreamController<double> _amplitude =
      StreamController<double>.broadcast();
  bool _recording = false;
  int starts = 0;
  int stops = 0;
  int activeListeners = 0;
  bool get amplitudeStreamClosed => _amplitude.isClosed;

  _SoakRecorderService() {
    _amplitude.onListen = () => activeListeners++;
    _amplitude.onCancel = () => activeListeners--;
  }

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get amplitudeStream => _amplitude.stream;

  void emitAmplitude(double value) => _amplitude.add(value);

  @override
  Future<void> startRecording({required String destinationPath}) async {
    if (_recording) throw StateError('Recording already active');
    _recording = true;
    starts++;
  }

  @override
  Future<String?> stopRecording() async {
    if (!_recording) return null;
    _recording = false;
    stops++;
    return '/in-memory/qa10_take.wav';
  }

  @override
  Future<void> pauseRecording() async {
    _recording = false;
  }

  @override
  Future<void> resumeRecording() async {
    _recording = true;
  }

  @override
  void dispose() {
    unawaited(_amplitude.close());
  }
}

Uint8List _sineWav() {
  const sampleRate = 44100;
  const durationSeconds = 0.2;
  final samples = Float32List((sampleRate * durationSeconds).round());
  for (var index = 0; index < samples.length; index++) {
    samples[index] = 0.4 * math.sin(2 * math.pi * 440 * index / sampleRate);
  }
  return CanonicalWavCodec.encodeInterleaved(
    samples: samples,
    sampleRate: sampleRate,
    numChannels: 1,
  );
}

void main() {
  final environment = Platform.environment;
  final smoke = environment['TUNNER_QA10_SOAK_SMOKE'] == '1';
  final enabled = smoke || environment['TUNNER_QA10_SOAK'] == '1';
  final requestedSeconds =
      int.tryParse(environment['TUNNER_QA10_SOAK_SECONDS'] ?? '') ?? 1800;
  final duration = smoke
      ? const Duration(seconds: 2)
      : Duration(seconds: math.max(1800, requestedSeconds));

  test(
    'QA-10 sustains recording, take switching, and analysis for 30 minutes',
    () async {
      final recorder = _SoakRecorderService();
      var notifications = 0;
      var saves = 0;
      var analyses = 0;
      var takeSwitches = 0;
      var amplitudeEvents = 0;
      final controller = PracticeRecorderController(
        recorderService: recorder,
        playbackService: const NoOpAudioPlaybackService(),
        persistenceService: MemoryPersistenceService(),
        platformFileGateway: const StudioFakePlatformFileGateway(),
        initialTitle: 'QA-10 soak',
        initialBpm: 120,
        onNotify: () => notifications++,
        onAutoSave: () => saves++,
        recordingPathProvider: () async => '/in-memory/qa10_take.wav',
        logger: const NoOpStudioLogger(),
      );
      final amplitudeSubscription = recorder.amplitudeStream.listen((_) {
        amplitudeEvents++;
      });

      await controller.loadSettingsInto((AppUserSettingsEntity _) {});
      controller.initDefaultMultiTrackSession(title: 'QA-10 soak', bpm: 120);
      await controller.startPracticeRecording();
      final initialRss = ProcessInfo.currentRss;
      final soakClock = Stopwatch()..start();
      var lastAnalysis = Duration.zero;
      final analysisCadence = smoke
          ? const Duration(milliseconds: 400)
          : const Duration(seconds: 15);
      final audioSamples = Float64List(256);
      for (var index = 0; index < audioSamples.length; index++) {
        audioSamples[index] = 0.3 * math.sin(2 * math.pi * 440 * index / 44100);
      }
      final wav = _sineWav();
      const analyzer = OfflinePracticeTakeAnalyzer();

      try {
        while (soakClock.elapsed < duration) {
          final cycle = (soakClock.elapsedMilliseconds ~/ 100) % 2;
          final pitch = cycle == 0 ? 220.0 : 440.0;
          final noteName = cycle == 0 ? 'A3' : 'A4';
          recorder.emitAmplitude(0.3);
          controller.addWaveformPeak(0.3);
          controller.recordSampleForMultiTrack(
            pitch: pitch,
            cents: 2.0,
            noteName: noteName,
            isAutoTuneEnabled: false,
            autoTuneTargetHz: 0.0,
            autoTuneCentsDev: 0.0,
            autoTuneTargetNote: noteName,
            expectedNoteName: noteName,
            audioSamples: audioSamples,
            sampleRate: 44100,
          );

          if (soakClock.elapsed - lastAnalysis >= analysisCadence) {
            final index = analyses++;
            final analyzedTake = analyzer.analyzeWavBytes(
              wav,
              takeId: 'qa10_analysis_$index',
              takeName: 'Análisis $index',
              timestamp: DateTime.utc(2026).add(Duration(seconds: index)),
            );
            controller.addPracticeTake(analyzedTake);
            final takes = controller.multiTrackSession.takes;
            if (takes.length >= 2) {
              final previous = takes[takes.length - 2];
              final latest = takes.last;
              controller.selectComparisonTakes(
                takeAId: index.isEven ? latest.id : previous.id,
                takeBId: index.isEven ? previous.id : latest.id,
              );
              takeSwitches++;
            }
            lastAnalysis = soakClock.elapsed;
          }

          await Future<void>.delayed(const Duration(milliseconds: 100));
        }

        await controller.stopPracticeRecording(
          songTitle: 'QA-10 soak',
          bpm: 120,
        );
        final finalRss = ProcessInfo.currentRss;
        expect(recorder.isRecording, isFalse);
        expect(recorder.starts, 1);
        expect(recorder.stops, 1);
        expect(controller.recordingHistory, hasLength(1));
        // The stop operation appends the final recording as an additional take.
        expect(controller.multiTrackSession.takes, hasLength(analyses + 1));
        expect(analyses, greaterThan(1));
        expect(takeSwitches, analyses - 1);
        expect(amplitudeEvents, greaterThan(1));
        expect(
          controller.rawWaveformPeaks.length,
          lessThan(_maxWaveformSamples),
        );
        expect(
          controller.currentWaveformPeaks.length,
          lessThanOrEqualTo(PracticeRecorderController.maxWaveformPeaks),
        );
        expect(
          finalRss - initialRss,
          lessThan(_maxRssGrowthBytes),
          reason: 'RSS growth must stay below the documented 128 MiB budget',
        );
        stderr.writeln(
          'QA-10 elapsed=${soakClock.elapsed}, analyses=$analyses, '
          'takeSwitches=$takeSwitches, rssStart=$initialRss, rssEnd=$finalRss',
        );
      } finally {
        if (controller.isAudioRecording) {
          await controller.stopPracticeRecording(
            songTitle: 'QA-10 soak cleanup',
            bpm: 120,
          );
        }
        controller.dispose();
        await amplitudeSubscription.cancel();
        recorder.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 1100));
      }

      expect(recorder.activeListeners, 0);
      expect(recorder.amplitudeStreamClosed, isTrue);
      expect(recorder.isRecording, isFalse);
      expect(recorder.starts, recorder.stops);
      expect(notifications, greaterThan(0));
      final notificationsAfterDispose = notifications;
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(notifications, notificationsAfterDispose);
    },
    skip: !enabled,
    timeout: Timeout(duration + const Duration(minutes: 2)),
  );
}
