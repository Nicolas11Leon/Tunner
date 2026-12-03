import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/presentation/panels/master_strip_panel.dart';
import 'package:tunner/core/audio/presentation/panels/mastering_chain_panel.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/tunner_acoustic_soundfont_bank.dart';
import 'package:tunner/features/dj_console/presentation/dj_vertical_channel_strip.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';

void main() {
  group('A2-US-2.4 Regression Tests: Truthful Labels and Hidden Placebos', () {
    test('SYN-02: soundfont bank presets use Procedural prefix', () {
      final bank = TunnerAcousticSoundFontBank.buildAcousticEssentialsBank();
      expect(bank.soundFontName, contains('Procedural'));
      for (final preset in bank.presets) {
        expect(preset.name, startsWith('Procedural'));
      }
    });

    test(
      'SYN-46: StudioAudioDeviceMatrixService has no VU simulation timer',
      () async {
        final inputEngine = MemoryStudioAudioInputEngine();
        final outputEngine = MemoryStudioAudioEngine();
        final matrixService = StudioAudioDeviceMatrixService(
          outputEngine: outputEngine,
          inputEngine: inputEngine,
          headless: false,
        );

        expect(matrixService.isVuMeterActive, isFalse);
        matrixService.processMasterStereoSamples([0.1, 0.2], [0.1, 0.2]);
        expect(matrixService.isVuMeterActive, isFalse);

        matrixService.dispose();
        inputEngine.dispose();
        await outputEngine.dispose();
      },
    );

    testWidgets(
      'SYN-17: Master console shows FASE 4 placeholders for EQ and Comp while REC MASTER is reactivated (A2-US-4.9)',
      (tester) async {
        final inputEngine = MemoryStudioAudioInputEngine();
        final outputEngine = MemoryStudioAudioEngine();
        final matrixService = StudioAudioDeviceMatrixService(
          outputEngine: outputEngine,
          inputEngine: inputEngine,
          headless: true,
        );

        const tokens = StudioDesignTokens.studioDark;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    MasterStripPanel(
                      tokens: tokens,
                      matrix: matrixService.matrix,
                      matrixService: matrixService,
                    ),
                    MasteringChainPanel(
                      tokens: tokens,
                      matrix: matrixService.matrix,
                      matrixService: matrixService,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('REC MASTER'), findsOneWidget);
        expect(find.text('REC MASTER (FASE 4)'), findsNothing);
        expect(find.text('ECUALIZADOR PARAMÉTRICO (FASE 4)'), findsOneWidget);
        expect(find.text('COMPRESOR MASTER (FASE 4)'), findsOneWidget);

        matrixService.dispose();
        inputEngine.dispose();
        await outputEngine.dispose();
      },
    );

    testWidgets(
      'SYN-20: DJ vertical channel strip exposes real-time EQ and filter without Solo grabacion label',
      (tester) async {
        final viewModel = DjConsoleViewModel();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DjVerticalChannelStrip(
                deckId: 'A',
                deck: const DjDeckEntity(deckId: 'A'),
                viewModel: viewModel,
                accentColor: Colors.blue,
              ),
            ),
          ),
        );

        expect(find.textContaining('SOLO GRABACION'), findsNothing);
        expect(find.text('HIGH'), findsOneWidget);
        expect(find.text('MID'), findsOneWidget);
        expect(find.text('LOW'), findsOneWidget);
        expect(find.text('FILTER'), findsOneWidget);

        viewModel.dispose();
      },
    );
  });
}
