import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/dj_console/data/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/domain/dj_midi_mapping_entity.dart';
import 'package:tunner/features/dj_console/domain/i_dj_midi_device_port.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_midi_controller_modal.dart';

void main() {
  group('DjMidiControllerModal Widget Tests', () {
    late InMemoryDjMidiDevicePort port;
    late DjConsoleViewModel viewModel;

    setUp(() {
      port = InMemoryDjMidiDevicePort(
        initialDevices: const [
          DjMidiDeviceInfo(
            id: 'usb_1',
            name: 'DDJ-FLX4',
            manufacturer: 'Pioneer',
          ),
        ],
      );
      viewModel = DjConsoleViewModel(
        deckAudioPlayer: MemoryDjDeckAudioPlayer(),
        audioSynthesizer: MemoryAudioSynthesizerService(),
        midiDevicePort: port,
      );
    });

    tearDown(() => viewModel.dispose());

    testWidgets(
      'connects USB MIDI device, runs MIDI Learn, and resolves conflicts',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DjMidiControllerModal(
                viewModel: viewModel,
                palette: TunnerThemePalette.obsidianStudio,
              ),
            ),
          ),
        );
        await tester.runAsync(() => viewModel.refreshMidiDevices());
        await tester.pumpAndSettle();

        expect(
          find.text('Controladores MIDI USB y MIDI Learn'),
          findsOneWidget,
        );
        expect(find.text('0/1 USB conectado'), findsOneWidget);

        await tester.tap(find.byKey(const Key('toggle_first_midi_device_btn')));
        await tester.pumpAndSettle();
        expect(find.text('1/1 USB conectado'), findsOneWidget);

        // Start MIDI Learn for Deck A Volume fader
        await tester.tap(
          find.byKey(
            Key('midi_learn_param_${DjMidiContinuousParam.deckAVolume.name}'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('midi_learn_active_banner')),
          findsOneWidget,
        );

        // Inject conflicting CC (midi:ch1:cc:8 is already bound to crossfader)
        port.emitRawBytes([0xB0, 8, 90], deviceId: 'usb_1');
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('midi_conflict_banner')), findsOneWidget);

        // Replace existing binding
        await tester.tap(find.byKey(const Key('midi_conflict_replace_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('midi_conflict_banner')), findsNothing);
        expect(
          viewModel.midiProfile.findBinding('midi:ch1:cc:8')?.continuousParam,
          DjMidiContinuousParam.deckAVolume,
        );
      },
    );
  });
}
