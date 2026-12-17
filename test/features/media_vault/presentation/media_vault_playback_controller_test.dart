import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_playback_controller.dart';

class _FakeStopwatch implements Stopwatch {
  int _elapsedMs = 0;
  bool _running = false;

  void advanceMs(int ms) {
    if (_running) {
      _elapsedMs += ms;
    }
  }

  @override
  int get elapsedMilliseconds => _elapsedMs;

  @override
  int get elapsedMicroseconds => _elapsedMs * 1000;

  @override
  Duration get elapsed => Duration(milliseconds: _elapsedMs);

  @override
  int get elapsedTicks => _elapsedMs * 1000;

  @override
  int get frequency => 1000000;

  @override
  bool get isRunning => _running;

  @override
  void reset() {
    _elapsedMs = 0;
  }

  @override
  void start() {
    _running = true;
  }

  @override
  void stop() {
    _running = false;
  }
}

void main() {
  group('MediaVaultPlaybackController monotonic clock', () {
    testWidgets(
      'reconciles playhead to real monotonic elapsed time when timer ticks are delayed',
      (tester) async {
        final stopwatch = _FakeStopwatch();
        final controller = MediaVaultPlaybackController(
          stopwatchFactory: () => stopwatch,
        )..setUiTelemetryVisible(true);
        final syncCalls = <int>[];

        controller.start(
          durationMs: () => 4000,
          syncAudio: (fromMs) async => syncCalls.add(fromMs),
        );
        expect(syncCalls, <int>[0]);
        expect(controller.isPlaying, isTrue);

        // Normal 33 ms tick.
        stopwatch.advanceMs(33);
        await tester.pump(const Duration(milliseconds: 33));
        expect(controller.playheadMs, 33);
        expect(controller.playheadNotifier.value, 33);

        // Simulate a 250 ms UI/timer stall before the next 33 ms callback fires.
        stopwatch.advanceMs(250);
        await tester.pump(const Duration(milliseconds: 33));
        expect(controller.playheadMs, 283);
        expect(controller.playheadNotifier.value, 283);
        expect(syncCalls, <int>[0]);

        // Seeking while playing re-anchors the monotonic clock without losing delta.
        controller.seek(1000, restartAudio: () async => syncCalls.add(1000));
        expect(controller.playheadMs, 1000);
        expect(syncCalls, <int>[0, 1000]);

        stopwatch.advanceMs(45);
        await tester.pump(const Duration(milliseconds: 33));
        expect(controller.playheadMs, 1045);

        controller.stop();
        expect(controller.isPlaying, isFalse);
        expect(stopwatch.isRunning, isFalse);
      },
    );

    testWidgets(
      'wraps playhead and restarts audio accurately when a stall crosses loop end',
      (tester) async {
        final stopwatch = _FakeStopwatch();
        final controller = MediaVaultPlaybackController(
          stopwatchFactory: () => stopwatch,
        )..setUiTelemetryVisible(true);
        final syncCalls = <int>[];

        controller.seek(800, restartAudio: () async {});
        controller.start(
          durationMs: () => 1000,
          syncAudio: (fromMs) async => syncCalls.add(fromMs),
        );
        expect(syncCalls, <int>[800]);

        // Stall 450 ms across the 1000 ms loop boundary: 800 + 450 = 1250 -> 250 ms.
        stopwatch.advanceMs(450);
        await tester.pump(const Duration(milliseconds: 33));
        expect(controller.isPlaying, isTrue);
        expect(controller.playheadMs, 250);
        expect(controller.playheadNotifier.value, 250);
        expect(syncCalls, <int>[800, 250]);

        // Multi-loop stall: 250 + 2150 = 2400 -> 400 ms.
        stopwatch.advanceMs(2150);
        await tester.pump(const Duration(milliseconds: 33));
        expect(controller.playheadMs, 400);
        expect(syncCalls, <int>[800, 250, 400]);

        // Exact boundary wrap: 400 + 600 = 1000 -> 0 ms.
        stopwatch.advanceMs(600);
        await tester.pump(const Duration(milliseconds: 33));
        expect(controller.playheadMs, 0);
        expect(syncCalls, <int>[800, 250, 400, 0]);

        controller.stop();
      },
    );

    testWidgets(
      'stops and clamps playhead at duration when non-looping playback crosses end',
      (tester) async {
        final stopwatch = _FakeStopwatch();
        final controller = MediaVaultPlaybackController(
          stopwatchFactory: () => stopwatch,
        )..setUiTelemetryVisible(true);

        controller.seek(700, restartAudio: () async {});
        controller.start(
          durationMs: () => 1000,
          syncAudio: (_) async {},
          loop: false,
        );

        stopwatch.advanceMs(450);
        await tester.pump(const Duration(milliseconds: 33));

        expect(controller.isPlaying, isFalse);
        expect(controller.isTimerActive, isFalse);
        expect(controller.playheadMs, 1000);
        expect(controller.playheadNotifier.value, 1000);
      },
    );
  });
}
