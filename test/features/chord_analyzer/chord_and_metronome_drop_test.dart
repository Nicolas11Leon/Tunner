import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/domain/i_studio_master_clock_service.dart';
import 'package:tunner/core/audio/infrastructure/studio_master_clock_service.dart';
import 'package:tunner/core/audio/presentation/panels/master_clock_panel.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/features/chord_analyzer/presentation/chord_analyzer_modal.dart';
import 'package:tunner/features/metronome/presentation/tap_tempo_modal.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

Uint8List _synthesizeCMajorTriadWav() {
  const sampleRate = 44100;
  const numSamples = 4096;
  const freqs = <double>[261.63, 329.63, 392.00]; // C4, E4, G4
  final samples = Float64List.fromList(
    List<double>.generate(numSamples, (i) {
      final t = i / sampleRate;
      var sum = 0.0;
      for (final f in freqs) {
        sum += math.sin(2.0 * math.pi * f * t);
      }
      return (sum / freqs.length) * 0.8;
    }),
  );
  return CanonicalWavCodec.encodeMono(samples, sampleRate: sampleRate);
}

void main() {
  group('DND-US-6.2 ChordAnalyzer & Metronome Audio Drop Tests (#521)', () {
    Widget buildHarness({
      required StudioDragDropRouter router,
      required StudioDragSessionController sessionController,
      required StudioDragPayload dragPayload,
      required Widget target,
      IStudioMasterClockService? clockService,
    }) {
      return MultiProvider(
        providers: [
          Provider<StudioDragDropRouter>.value(value: router),
          Provider<StudioDragSessionController>.value(value: sessionController),
          if (clockService != null)
            Provider<IStudioMasterClockService>.value(value: clockService),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  height: 60,
                  child: Center(
                    child: StudioDraggableCard(
                      key: const Key('test_audio_source'),
                      payload: dragPayload,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(dragPayload.title),
                      ),
                    ),
                  ),
                ),
                Expanded(child: target),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets(
      'dropping an audioFile WAV onto ChordAnalyzerModal activates recognition and detects chord',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = TunerViewModel();
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          vm.dispose();
        });

        final wavBytes = _synthesizeCMajorTriadWav();
        final payload = StudioDragPayload(
          id: 'audio_c_major',
          kind: StudioDragPayloadKind.audioFile,
          title: 'C_Major_Triad.wav',
          extension: 'wav',
          bytes: wavBytes,
        );

        await tester.pumpWidget(
          buildHarness(
            router: router,
            sessionController: session,
            dragPayload: payload,
            target: ChordAnalyzerModal(viewModel: vm),
          ),
        );
        await tester.pumpAndSettle();

        expect(vm.isChordRecognitionActive, isFalse);

        final source = find.byKey(const Key('test_audio_source'));
        final target = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_chord_analyzer'),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(vm.isChordRecognitionActive, isTrue);
        expect(vm.recognizedChord.isRecognized, isTrue);
        expect(vm.recognizedChord.symbol, 'C');
      },
    );

    testWidgets(
      'dropping a mediaClip with BPM onto TapTempoModal syncs TunerViewModel and StudioMasterClockService',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = TunerViewModel();
        final clockService = StudioMasterClockService(initialBpm: 100.0);
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          clockService.dispose();
          vm.dispose();
        });

        final payload = StudioDragPayload(
          id: 'clip_house_128',
          kind: StudioDragPayloadKind.mediaClip,
          title: 'House_Loop_128.wav',
          extension: 'wav',
          bpm: 128.0,
        );

        await tester.pumpWidget(
          buildHarness(
            router: router,
            sessionController: session,
            dragPayload: payload,
            clockService: clockService,
            target: TapTempoModal(viewModel: vm, clockService: clockService),
          ),
        );
        await tester.pumpAndSettle();

        final source = find.byKey(const Key('test_audio_source'));
        final target = find.byKey(
          const ValueKey<String>('studio_drop_zone_border_metronome_bpm'),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(vm.bpm, 128);
        expect(clockService.bpm, closeTo(128.0, 0.01));
      },
    );

    testWidgets(
      'dropping an audioFile with BPM onto MasterClockPanel syncs StudioMasterClockService',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final clockService = StudioMasterClockService(initialBpm: 120.0);
        final router = StudioDragDropRouter();
        final session = StudioDragSessionController(router: router);
        addTearDown(() {
          session.dispose();
          clockService.dispose();
        });

        final payload = StudioDragPayload(
          id: 'audio_dnb_140',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Breakbeat_140.wav',
          extension: 'wav',
          bpm: 140.0,
        );

        await tester.pumpWidget(
          buildHarness(
            router: router,
            sessionController: session,
            dragPayload: payload,
            target: Center(
              child: SizedBox(
                width: 360,
                child: MasterClockPanel(
                  tokens: StudioDesignTokens.studioOledMonochrome,
                  clockService: clockService,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final source = find.byKey(const Key('test_audio_source'));
        final target = find.byKey(
          const ValueKey<String>(
            'studio_drop_zone_border_master_clock_metronome_bpm',
          ),
        );
        await tester.drag(
          source,
          tester.getCenter(target) - tester.getCenter(source),
        );
        await tester.pumpAndSettle();

        expect(clockService.bpm, closeTo(140.0, 0.01));
      },
    );
  });
}
