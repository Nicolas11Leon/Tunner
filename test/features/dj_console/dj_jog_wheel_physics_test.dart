import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_jog_wheel_physics.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/vector_jog_wheel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DjJogWheelPhysics domain unit tests (DJ-16)', () {
    test('clamps sensitivity and torque within valid bounds', () {
      expect(DjJogWheelPhysics.clampSensitivity(0.01), 0.1);
      expect(DjJogWheelPhysics.clampSensitivity(25.0), 10.0);
      expect(DjJogWheelPhysics.clampSensitivity(double.nan), 1.0);
      expect(DjJogWheelPhysics.clampSensitivity(2.5), 2.5);

      expect(DjJogWheelPhysics.clampTorque(0.0), 0.2);
      expect(DjJogWheelPhysics.clampTorque(5.0), 2.5);
      expect(DjJogWheelPhysics.clampTorque(double.infinity), 1.0);
      expect(DjJogWheelPhysics.clampTorque(1.8), 1.8);
    });

    test('shouldHoldPlaybackOnTouch distinguishes vinyl vs cdj', () {
      expect(
        DjJogWheelPhysics.shouldHoldPlaybackOnTouch(
          mode: DjJogMode.vinyl,
          isPlaying: true,
        ),
        isTrue,
      );
      expect(
        DjJogWheelPhysics.shouldHoldPlaybackOnTouch(
          mode: DjJogMode.vinyl,
          isPlaying: false,
        ),
        isFalse,
      );
      expect(
        DjJogWheelPhysics.shouldHoldPlaybackOnTouch(
          mode: DjJogMode.cdj,
          isPlaying: true,
        ),
        isFalse,
      );
    });

    test(
      'vinyl backspin decays exponentially and higher torque settles faster',
      () {
        final lowTorqueState = DjJogDeckState();
        final highTorqueState = DjJogDeckState();

        DjJogWheelPhysics.beginTouch(
          lowTorqueState,
          mode: DjJogMode.vinyl,
          isPlaying: true,
        );
        DjJogWheelPhysics.endTouch(
          lowTorqueState,
          releaseAngularVelocityRadPerSec: -15.0,
          mode: DjJogMode.vinyl,
          sensitivity: 1.0,
        );

        DjJogWheelPhysics.beginTouch(
          highTorqueState,
          mode: DjJogMode.vinyl,
          isPlaying: true,
        );
        DjJogWheelPhysics.endTouch(
          highTorqueState,
          releaseAngularVelocityRadPerSec: -15.0,
          mode: DjJogMode.vinyl,
          sensitivity: 1.0,
        );

        expect(lowTorqueState.isCoasting, isTrue);
        expect(highTorqueState.isCoasting, isTrue);

        double totalLowDelta = 0.0;
        double totalHighDelta = 0.0;
        for (int i = 0; i < 15; i++) {
          totalLowDelta += DjJogWheelPhysics.stepInertia(
            state: lowTorqueState,
            mode: DjJogMode.vinyl,
            torque: 0.4,
            dtSeconds: 0.033,
          ).deltaRadians;
          totalHighDelta += DjJogWheelPhysics.stepInertia(
            state: highTorqueState,
            mode: DjJogMode.vinyl,
            torque: 2.2,
            dtSeconds: 0.033,
          ).deltaRadians;
        }

        // Backspin moves backwards (negative radians)
        expect(totalLowDelta, lessThan(0.0));
        expect(totalHighDelta, lessThan(0.0));
        // Low torque coasts further and retains higher residual speed
        expect(
          lowTorqueState.angularVelocityRadPerSec.abs(),
          greaterThan(highTorqueState.angularVelocityRadPerSec.abs()),
        );
        expect(totalLowDelta.abs(), greaterThan(totalHighDelta.abs()));
      },
    );

    test('cdj mode dampens release faster than vinyl mode', () {
      final vinyl = DjJogDeckState();
      final cdj = DjJogDeckState();

      DjJogWheelPhysics.endTouch(
        vinyl,
        releaseAngularVelocityRadPerSec: 12.0,
        mode: DjJogMode.vinyl,
      );
      DjJogWheelPhysics.endTouch(
        cdj,
        releaseAngularVelocityRadPerSec: 12.0,
        mode: DjJogMode.cdj,
      );

      expect(
        cdj.angularVelocityRadPerSec.abs(),
        lessThan(vinyl.angularVelocityRadPerSec.abs()),
      );

      final stepCdj = DjJogWheelPhysics.stepInertia(
        state: cdj,
        mode: DjJogMode.cdj,
        torque: 1.0,
        dtSeconds: 0.25,
      );
      final stepVinyl = DjJogWheelPhysics.stepInertia(
        state: vinyl,
        mode: DjJogMode.vinyl,
        torque: 1.0,
        dtSeconds: 0.25,
      );

      expect(
        stepCdj.nextAngularVelocityRadPerSec.abs(),
        lessThan(stepVinyl.nextAngularVelocityRadPerSec.abs()),
      );
    });
  });

  group('DjConsoleViewModel jog sensitivity & physics integration', () {
    test('loads persisted jogSensitivity and persists updates', () async {
      double persistedValue = 2.5;
      final vm = DjConsoleViewModel(
        loadJogSensitivity: () async => persistedValue,
        onJogSensitivityChanged: (val) async => persistedValue = val,
      );

      // Allow async initPersistenceAndKeyHandler to complete
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(vm.jogSensitivity, equals(2.5));

      vm.seekDeck('A', 10000);
      vm.scratchDeck('A', 1.0);
      // With 2.5x sensitivity, angle advances by 2.5 rad and position by 2000 ms
      expect(vm.rotationAngleA, closeTo(2.5, 0.001));
      expect(vm.deckA.currentPositionMs, equals(12000));

      vm.setJogSensitivity(4.0);
      expect(vm.jogSensitivity, equals(4.0));
      expect(persistedValue, equals(4.0));

      vm.dispose();
    });

    test(
      'vinyl touch-stop holds audio and backspin coasts on release',
      () async {
        final player = MemoryDjDeckAudioPlayer();
        final vm = DjConsoleViewModel(deckAudioPlayer: player);

        vm.playDeck('A');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(player.isDeckPlaying('A'), isTrue);

        vm.beginJogTouch('A');
        expect(vm.isJogTouching('A'), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(player.isDeckPlaying('A'), isFalse);

        vm.endJogTouch('A', angularVelocity: -10.0);
        expect(vm.isJogTouching('A'), isFalse);
        expect(vm.isJogCoasting('A'), isTrue);
        expect(vm.isTickerActive, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(player.isDeckPlaying('A'), isTrue);

        vm.dispose();
      },
    );

    test('cdj mode pitch-bends without pausing audio on touch', () async {
      final player = MemoryDjDeckAudioPlayer();
      final vm = DjConsoleViewModel(deckAudioPlayer: player);
      vm.setJogMode(DjJogMode.cdj);
      vm.setJogTorque(1.5);
      expect(vm.jogMode, DjJogMode.cdj);
      expect(vm.jogTorque, 1.5);

      vm.playDeck('A');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(player.isDeckPlaying('A'), isTrue);

      vm.beginJogTouch('A');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      // CDJ mode must NOT touch-stop playback
      expect(player.isDeckPlaying('A'), isTrue);

      vm.scratchDeck('A', 0.3);
      expect(player.playbackRateA, greaterThan(1.0));
      expect(player.playbackRateA, lessThan(1.5));

      vm.endJogTouch('A', angularVelocity: 0.0);
      vm.dispose();
    });
  });

  group('VectorJogWheel touch & release velocity widget tests', () {
    testWidgets('emits onTouchStart, onScratch, and onTouchEnd on drag', (
      tester,
    ) async {
      bool touchStarted = false;
      double? releaseVelocity;
      double totalDelta = 0.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: VectorJogWheel(
                deckLabel: 'A',
                accentColor: const Color(0xFF00E5FF),
                isPlaying: true,
                rotationAngle: 0.0,
                jogMode: DjJogMode.vinyl,
                onTouchStart: () => touchStarted = true,
                onScratch: (d) => totalDelta += d,
                onTouchEnd: (v) => releaseVelocity = v,
              ),
            ),
          ),
        ),
      );

      final wheel = find.byType(VectorJogWheel);
      final center = tester.getCenter(wheel);

      await tester.fling(wheel, const Offset(-60, 0), 1200);
      await tester.pump();

      expect(touchStarted, isTrue);
      expect(totalDelta.abs(), greaterThan(0.0));
      expect(releaseVelocity, isNotNull);
      // Verify center is valid
      expect(center.dx, greaterThan(0));
    });
  });
}
