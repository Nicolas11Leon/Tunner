import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/domain/i_studio_master_clock_service.dart';
import 'package:tunner/features/audio_synthesizer/data/native_studio_audio_engine.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/domain/dj_audio_processor.dart';
import 'package:tunner/features/dj_console/domain/dj_live_mix_recorder_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_context.dart';
import 'package:tunner/features/dj_console/presentation/dj_studio_workstation_view.dart';
import 'package:tunner/features/modular_rack/presentation/modular_studio_rack_view.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/home_dashboard_screen.dart';
import 'package:tunner/features/navigation/presentation/main_app_shell.dart';
import 'package:tunner/features/navigation/presentation/widgets/lazy_indexed_stack.dart';
import 'package:tunner/features/tuner/presentation/tuner_screen.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _SpyDjAudioProcessor extends DjAudioProcessor {
  int generateDemoGrooveCalls = 0;

  @override
  Float32List generateDemoGroove({
    required double bpm,
    required double frequencyHz,
    int durationMs = 4000,
  }) {
    generateDemoGrooveCalls++;
    return super.generateDemoGroove(
      bpm: bpm,
      frequencyHz: frequencyHz,
      durationMs: durationMs,
    );
  }
}

class _TabProbe extends StatefulWidget {
  final String label;
  final VoidCallback onMount;
  final VoidCallback onBuild;
  final VoidCallback onDispose;

  const _TabProbe({
    required this.label,
    required this.onMount,
    required this.onBuild,
    required this.onDispose,
  });

  @override
  State<_TabProbe> createState() => _TabProbeState();
}

class _TabProbeState extends State<_TabProbe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    widget.onBuild();
    return Text(widget.label);
  }
}

class _LazyStackHarness extends StatefulWidget {
  final List<Widget> children;
  final void Function(void Function(int)) onReady;

  const _LazyStackHarness({required this.children, required this.onReady});

  @override
  State<_LazyStackHarness> createState() => _LazyStackHarnessState();
}

class _LazyStackHarnessState extends State<_LazyStackHarness> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    widget.onReady((next) => setState(() => _index = next));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LazyIndexedStack(index: _index, children: widget.children),
    );
  }
}

Future<void> _deleteDirectoryWithRetry(Directory dir) async {
  for (var attempt = 0; attempt < 6; attempt++) {
    if (!dir.existsSync()) return;
    try {
      dir.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      if (attempt == 5) return;
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PERF-US-6.3 Performance Budget Regression Suite', () {
    test(
      'Budget 1: DjLiveMixRecorderEntity.appendChunk scales O(1) across 10,000 chunks',
      () {
        var recorder = const DjLiveMixRecorderEntity().start(0);
        final chunk = Float32List(128);

        final firstHalfWatch = Stopwatch()..start();
        for (int i = 0; i < 5000; i++) {
          recorder = recorder.appendChunk(chunk, i * 10);
        }
        firstHalfWatch.stop();

        final secondHalfWatch = Stopwatch()..start();
        for (int i = 5000; i < 10000; i++) {
          recorder = recorder.appendChunk(chunk, i * 10);
        }
        secondHalfWatch.stop();

        final totalUs =
            firstHalfWatch.elapsedMicroseconds +
            secondHalfWatch.elapsedMicroseconds;
        expect(recorder.totalChunks, 10000);
        expect(recorder.totalRecordedSamples, 1280000);
        expect(recorder.durationMs, 99990);
        expect(recorder.consolidateBuffer().length, 1280000);
        expect(totalUs, lessThan(500000));
        // Second 5,000 chunks must stay linear (O(1) amortized, not O(N^2)).
        expect(
          secondHalfWatch.elapsedMicroseconds,
          lessThan((firstHalfWatch.elapsedMicroseconds + 5000) * 4),
        );
        expect(
          () => recorder.recordedChunks.add(Float32List(1)),
          throwsUnsupportedError,
        );
      },
    );

    test(
      'Budget 2: DjVmContext.getVuLevel() runs in O(1) without hidden synthesis',
      () {
        final spyProcessor = _SpyDjAudioProcessor();
        final orchestrator = DjPerformanceOrchestrator();
        orchestrator.togglePlay('A');
        final vmCtx = DjVmContext(
          orchestrator: orchestrator,
          audioProcessor: spyProcessor,
        );
        vmCtx.isExplicitDemoMode = true;
        vmCtx.deckSamplesA = null;

        // Without loaded samples, getVuLevel must return 0.0 and never synthesize.
        for (int i = 0; i < 1000; i++) {
          expect(vmCtx.getVuLevel('A'), 0.0);
        }
        expect(spyProcessor.generateDemoGrooveCalls, 0);

        // With a 60-second (2.646M-sample) buffer, getVuLevel scans only 33 ms in O(1).
        final longTrack = Float32List(44100 * 60);
        for (int i = 0; i < longTrack.length; i++) {
          longTrack[i] = 0.5;
        }
        vmCtx.deckSamplesA = longTrack;

        final stopwatch = Stopwatch()..start();
        double lastVu = 0.0;
        for (int i = 0; i < 1000; i++) {
          lastVu = vmCtx.getVuLevel('A');
        }
        stopwatch.stop();

        expect(lastVu, greaterThan(0.0));
        expect(spyProcessor.generateDemoGrooveCalls, 0);
        expect(stopwatch.elapsedMilliseconds, lessThan(200));

        vmCtx.isDisposed = true;
        vmCtx.playbackTicker?.cancel();
        vmCtx.momentaryLedTimer?.cancel();
        vmCtx.showcaseTimer?.cancel();
      },
    );

    testWidgets(
      'Budget 3: LazyIndexedStack and MainAppShell do not build or hydrate unvisited tabs',
      (WidgetTester tester) async {
        final mountCounts = <int>[0, 0, 0, 0];
        final buildCounts = <int>[0, 0, 0, 0];
        final disposeCounts = <int>[0, 0, 0, 0];
        late void Function(int) selectTab;

        await tester.pumpWidget(
          MaterialApp(
            home: _LazyStackHarness(
              onReady: (fn) => selectTab = fn,
              children: List<Widget>.generate(
                4,
                (i) => _TabProbe(
                  label: 'Tab $i',
                  onMount: () => mountCounts[i]++,
                  onBuild: () => buildCounts[i]++,
                  onDispose: () => disposeCounts[i]++,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(mountCounts, [1, 0, 0, 0]);
        expect(buildCounts, [1, 0, 0, 0]);

        selectTab(2);
        await tester.pump();

        expect(mountCounts, [1, 0, 1, 0]);
        expect(buildCounts[1], 0);
        expect(buildCounts[3], 0);
        expect(disposeCounts[0], 0);

        // Verify full MainAppShell boot at tab 0 leaves unvisited tabs unbuilt & VMs null.
        final tempDir = Directory.systemTemp.createTempSync(
          'tunner_perf_shell_',
        );
        addTearDown(() => _deleteDirectoryWithRetry(tempDir));
        final root = StudioCompositionRoot.create(
          workspaceRootOverride: tempDir,
          disablePlatformPlugins: true,
        );
        final tunerVm = root.createTunerViewModel(seedDefaults: false);
        addTearDown(() {
          tunerVm.dispose();
          root.dispose();
        });

        MainShellContext? capturedCtx;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<TunerViewModel>.value(value: tunerVm),
              Provider<IStudioAudioDeviceMatrixService>.value(
                value: root.audioMatrixService,
              ),
              Provider<IStudioMasterClockService>.value(
                value: root.masterClockService,
              ),
            ],
            child: MaterialApp(
              home: MainAppShell(
                initialIndex: 0,
                onContextCreated: (ctx) => capturedCtx = ctx,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(HomeDashboardScreen), findsOneWidget);
        expect(find.byType(TunerScreen), findsNothing);
        expect(find.byType(ModularStudioRackView), findsNothing);
        expect(find.byType(DjStudioWorkstationView), findsNothing);
        expect(capturedCtx, isNotNull);
        expect(capturedCtx!.testModularRackViewModel, isNull);
        expect(capturedCtx!.testDjConsoleViewModel, isNull);
        expect(capturedCtx!.testMediaVaultViewModel, isNull);
      },
    );

    test(
      'Budget 4: StudioCompositionRoot shares single native FFI engine and DSP bridge across subsystems',
      () {
        final tempDir = Directory.systemTemp.createTempSync('tunner_perf_ffi_');
        addTearDown(() => _deleteDirectoryWithRetry(tempDir));

        final root = StudioCompositionRoot.create(
          workspaceRootOverride: tempDir,
          disablePlatformPlugins: false,
          useNativeAudioEngine: true,
          autoStartNativeDuplex: false,
        );
        final djVm = root.createDjConsoleViewModel();
        final vaultVm = root.createMediaVaultViewModel();
        final tunerVm = root.createTunerViewModel(seedDefaults: false);
        final rackVm = root.createModularRackViewModel(tunerViewModel: tunerVm);

        addTearDown(() {
          rackVm.dispose();
          tunerVm.dispose();
          vaultVm.dispose();
          djVm.dispose();
          root.dispose();
        });

        // Single DSP bridge shared with master DSP chain.
        expect(root.masterDspChain.bridge, same(root.nativeDspBridge));
        expect(root.dspBridge, same(root.nativeDspBridge));

        // Single native FFI audio engine and sequencer shared across engine, synth, and DJ graph.
        expect(
          root.audioSynthesizerService.nativeAudioEngine,
          same(root.nativeAudioEngine),
        );
        expect(
          root.audioSynthesizerService.nativeSequencer,
          same(root.nativeSequencer),
        );
        expect(
          root.audioSynthesizerService.audioEngine,
          same(root.audioEngine),
        );

        final audioEngine = root.audioEngine;
        if (audioEngine is NativeStudioAudioEngine) {
          expect(audioEngine.nativeEngine, same(root.nativeAudioEngine));
          expect(audioEngine.sequencer, same(root.nativeSequencer));
        }

        final deckAudio = djVm.deckAudioPlayer;
        expect(deckAudio, isA<DjDeckAudioService>());
        final djAudioService = deckAudio as DjDeckAudioService;
        expect(djAudioService.audioEngine, same(root.audioEngine));
        expect(djAudioService.graphEngine, same(root.nativeAudioEngine));

        // Shared matrix and patchbay instances across ViewModels.
        expect(tunerVm.audioDeviceMatrixService, same(root.audioMatrixService));
      },
    );
  });
}
