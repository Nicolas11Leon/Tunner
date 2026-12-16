import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_context.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_ticker_telemetry_controller.dart';

void main() {
  group('QA-01 DjVmTickerTelemetryController', () {
    late DjVmContext context;
    late DjVmTickerTelemetryController controller;
    var notifications = 0;

    setUp(() {
      notifications = 0;
      context = DjVmContext();
      context.onNotifyListeners = () => notifications++;
      controller = DjVmTickerTelemetryController(context);
    });

    tearDown(() {
      context.playbackTicker?.cancel();
      context.telemetryNotifier.dispose();
    });

    test('beat phase uses effective tempo and remains within one beat', () {
      context.orchestrator.seekDeckPlayback('A', 250);

      expect(
        controller.computeBeatPhase(context.deckA),
        closeTo(250 / (60000 / context.deckA.effectiveBpm), 0.001),
      );
      expect(controller.computeBeatPhase(context.deckB), 0);
    });

    test('telemetry snapshot publishes VU and phase only while visible', () {
      context.orchestrator.togglePlay('A');
      context.deckSamplesA = Float32List(4096)..fillRange(0, 4096, 0.5);

      controller.publishTelemetrySnapshot();
      expect(context.telemetryNotifier.value.vuA, greaterThan(0));

      final visibleSnapshot = context.telemetryNotifier.value;
      context.isUiTelemetryVisible = false;
      context.deckSamplesA = Float32List(4096);
      controller.publishTelemetrySnapshot();
      expect(context.telemetryNotifier.value, visibleSnapshot);

      context.isUiTelemetryVisible = true;
      context.isDisposed = true;
      controller.publishTelemetrySnapshot();
      expect(context.telemetryNotifier.value, visibleSnapshot);
    });

    test(
      'persistence initializes keymap and skips notification after dispose',
      () async {
        await controller.initPersistenceAndKeyHandler();
        expect(notifications, 1);

        context.isDisposed = true;
        await controller.initPersistenceAndKeyHandler();
        expect(notifications, 1);
      },
    );

    testWidgets('ticker advances both playing decks and publishes telemetry', (
      tester,
    ) async {
      context.orchestrator.togglePlay('A');
      context.orchestrator.togglePlay('B');
      controller.startTicker();

      await tester.pump(const Duration(milliseconds: 34));

      expect(context.deckA.currentPositionMs, greaterThan(0));
      expect(context.deckB.currentPositionMs, greaterThan(0));
      expect(context.rotationAngleA, greaterThan(0));
      expect(context.rotationAngleB, greaterThan(0));
      expect(context.telemetryNotifier.value.phaseA, greaterThan(0));
      expect(notifications, 0);
      context.playbackTicker?.cancel();
    });

    testWidgets('recording tick mixes available deck samples into a chunk', (
      tester,
    ) async {
      context.orchestrator.togglePlay('A');
      context.deckSamplesA = Float32List(4096)..fillRange(0, 4096, 0.25);
      context.orchestrator.startRecording(0);
      controller.startTicker();

      await tester.pump(const Duration(milliseconds: 34));

      expect(context.recorder.isRecording, isTrue);
      expect(context.recorder.totalSampleCount, greaterThan(0));
      expect(context.recorder.recordedChunks, hasLength(1));
      expect(notifications, 0);
      context.playbackTicker?.cancel();
    });

    testWidgets('idle ticker does not notify and can be cancelled', (
      tester,
    ) async {
      controller.startTicker();
      await tester.pump(const Duration(milliseconds: 34));

      expect(notifications, 0);
      context.playbackTicker?.cancel();
      expect(context.playbackTicker?.isActive, isFalse);
    });
  });
}
