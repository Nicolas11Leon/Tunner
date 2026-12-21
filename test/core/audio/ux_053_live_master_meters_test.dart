import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/studio_master_audio_mixer.dart';
import 'package:tunner/core/audio/infrastructure/memory_audio_hardware_persistence_service.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_master_capture_service.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/infrastructure/studio_master_clock_service.dart';
import 'package:tunner/core/audio/presentation/panels/master_strip_panel.dart';
import 'package:tunner/core/audio/presentation/panels/mastering_chain_panel.dart';
import 'package:tunner/core/audio/presentation/studio_master_hardware_console_widget.dart';
import 'package:tunner/core/design_system/atoms/studio_stereo_vu_meter.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';

class _ControllableMeterMatrixService extends StudioAudioDeviceMatrixService {
  final StreamController<StudioStereoLevelMeterData> testMeterController =
      StreamController<StudioStereoLevelMeterData>.broadcast();

  StudioStereoLevelMeterData _testMeterData = StudioStereoLevelMeterData.zero;
  int notifyCount = 0;

  _ControllableMeterMatrixService()
    : super(
        outputEngine: MemoryStudioAudioEngine(),
        inputEngine: MemoryStudioAudioInputEngine(),
        persistenceService: MemoryAudioHardwarePersistenceService(),
        captureService: MemoryStudioMasterCaptureService(),
        headless: true,
      );

  @override
  StudioStereoLevelMeterData get masterMeterData => _testMeterData;

  @override
  Stream<StudioStereoLevelMeterData> get masterMeterStream =>
      testMeterController.stream;

  void emitMeter(StudioStereoLevelMeterData data) {
    _testMeterData = data;
    testMeterController.add(data);
  }

  @override
  void notifyListeners() {
    notifyCount++;
    super.notifyListeners();
  }

  @override
  void dispose() {
    unawaited(testMeterController.close());
    super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UX-053 (#1332): Live Master VU & Compressor GR Meters', () {
    const tokens = StudioDesignTokens.studioDark;

    testWidgets(
      'MasterStripPanel updates L/R VU levels, L/R peak dB, RMS dB, and clip color live from masterMeterStream without notifyListeners',
      (tester) async {
        final matrixService = _ControllableMeterMatrixService();
        addTearDown(matrixService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MasterStripPanel(
                tokens: tokens,
                matrix: matrixService.matrix,
                matrixService: matrixService,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('L: -96.0 dB'), findsOneWidget);
        expect(find.text('R: -96.0 dB'), findsOneWidget);
        expect(find.text('RMS: -96.0 / -96.0 dB'), findsOneWidget);

        final initialVu = tester.widget<StudioStereoVuMeter>(
          find.byKey(const Key('master_stereo_vu_meter')),
        );
        expect(initialVu.levelLeft, 0.0);
        expect(initialVu.levelRight, 0.0);

        final notifyBaseline = matrixService.notifyCount;

        // Emit asymmetric stereo levels without notifying ChangeNotifier listeners.
        matrixService.emitMeter(
          const StudioStereoLevelMeterData(
            leftRms: 0.5,
            rightRms: 0.25,
            leftPeakDb: -3.2,
            rightPeakDb: -9.4,
            isClipping: false,
            gainReductionDb: 0.0,
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(matrixService.notifyCount, notifyBaseline);
        expect(find.text('L: -3.2 dB'), findsOneWidget);
        expect(find.text('R: -9.4 dB'), findsOneWidget);
        expect(find.text('RMS: -6.0 / -12.0 dB'), findsOneWidget);

        final updatedVu = tester.widget<StudioStereoVuMeter>(
          find.byKey(const Key('master_stereo_vu_meter')),
        );
        expect(updatedVu.levelLeft, 0.5);
        expect(updatedVu.levelRight, 0.25);
        expect(updatedVu.peakLeft, closeTo((-3.2 + 60.0) / 60.0, 1e-6));
        expect(updatedVu.peakRight, closeTo((-9.4 + 60.0) / 60.0, 1e-6));

        // Emit clipping sample and verify danger accent color.
        matrixService.emitMeter(
          const StudioStereoLevelMeterData(
            leftRms: 0.9,
            rightRms: 0.85,
            leftPeakDb: 0.0,
            rightPeakDb: -0.8,
            isClipping: true,
            gainReductionDb: -2.0,
          ),
        );
        await tester.pump();
        await tester.pump();

        final leftClipText = tester.widget<Text>(
          find.byKey(const Key('master_vu_left_peak_db')),
        );
        final rightClipText = tester.widget<Text>(
          find.byKey(const Key('master_vu_right_peak_db')),
        );
        expect(leftClipText.data, 'L: 0.0 dB');
        expect(rightClipText.data, 'R: -0.8 dB');
        expect(leftClipText.style?.color, tokens.accentDanger);
        expect(rightClipText.style?.color, tokens.accentDanger);
      },
    );

    testWidgets(
      'MasteringChainPanel updates Compressor GR meter live from masterMeterStream without rebuilding full controls',
      (tester) async {
        final matrixService = _ControllableMeterMatrixService();
        addTearDown(matrixService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MasteringChainPanel(
                tokens: tokens,
                matrix: matrixService.matrix,
                matrixService: matrixService,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('0.0 dB'), findsOneWidget);
        final initialBar = tester.widget<FractionallySizedBox>(
          find.byKey(const Key('master_comp_gr_bar')),
        );
        expect(initialBar.widthFactor, 0.0);

        // Capture a Slider widget instance from the controls panel to prove it is not rebuilt.
        final sliderBefore = tester.widget<Slider>(find.byType(Slider).first);
        final notifyBaseline = matrixService.notifyCount;

        matrixService.emitMeter(
          const StudioStereoLevelMeterData(
            leftRms: 0.6,
            rightRms: 0.6,
            leftPeakDb: -2.0,
            rightPeakDb: -2.0,
            isClipping: false,
            gainReductionDb: -7.5,
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(matrixService.notifyCount, notifyBaseline);
        final sliderAfter = tester.widget<Slider>(find.byType(Slider).first);
        expect(identical(sliderBefore, sliderAfter), isTrue);

        final grText = tester.widget<Text>(
          find.byKey(const Key('master_comp_gr_db')),
        );
        expect(grText.data, '-7.5 dB');
        expect(grText.style?.color, tokens.accentWarning);

        final grBar = tester.widget<FractionallySizedBox>(
          find.byKey(const Key('master_comp_gr_bar')),
        );
        expect(grBar.widthFactor, closeTo(0.5, 1e-6));
      },
    );

    testWidgets(
      'StudioMasterHardwareConsoleWidget receives live asymmetric stereo VU and GR updates from processMasterStereoSamples',
      (tester) async {
        final outEngine = MemoryStudioAudioEngine();
        final inEngine = MemoryStudioAudioInputEngine();
        final matrixService = StudioAudioDeviceMatrixService(
          outputEngine: outEngine,
          inputEngine: inEngine,
          persistenceService: MemoryAudioHardwarePersistenceService(),
          captureService: MemoryStudioMasterCaptureService(),
        );
        final clockService = StudioMasterClockService(initialBpm: 120.0);
        final themeController = StudioThemeController();

        addTearDown(() {
          matrixService.dispose();
          clockService.dispose();
          themeController.dispose();
          inEngine.dispose();
          unawaited(outEngine.dispose());
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: StudioThemeScope(
              controller: themeController,
              child: Scaffold(
                body: StudioMasterHardwareConsoleWidget(
                  matrixService: matrixService,
                  clockService: clockService,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Allow async hardware endpoint init to settle before configuring compressor and processing samples.
        await tester.pump(const Duration(milliseconds: 50));
        matrixService.setCompThreshold(-18.0);
        matrixService.setCompRatio(4.0);
        await tester.pump();

        final leftSamples = List<double>.filled(512, 0.8);
        final rightSamples = List<double>.filled(512, 0.2);
        matrixService.processMasterStereoSamples(leftSamples, rightSamples);
        await tester.pump();
        await tester.pump();

        final meter = matrixService.masterMeterData;
        expect(meter.leftPeakDb, greaterThan(meter.rightPeakDb));
        expect(meter.gainReductionDb, lessThan(-0.1));

        expect(
          find.text('L: ${meter.leftPeakDb.toStringAsFixed(1)} dB'),
          findsOneWidget,
        );
        expect(
          find.text('R: ${meter.rightPeakDb.toStringAsFixed(1)} dB'),
          findsOneWidget,
        );
        expect(
          find.text('${meter.gainReductionDb.toStringAsFixed(1)} dB'),
          findsOneWidget,
        );
      },
    );
  });
}
