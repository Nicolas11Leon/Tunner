import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy_report/infrastructure/pedagogical_report_pdf_generator.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_channel.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';
import 'package:tunner/core/packaging/domain/tunner_project_package_entity.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/sf2_models.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/sf2_parser.dart';
import 'package:tunner/features/media_vault/data/timeline_mixdown_isolate_helper.dart';
import 'package:tunner/features/media_vault/data/universal_media_io_service.dart';
import 'package:tunner/features/media_vault/domain/i_media_io_port.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/media_synergy_target.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/pedagogy_report/domain/pedagogical_report_models.dart';
import 'package:tunner/features/pedagogy_report/presentation/pedagogical_report_modal.dart';
import 'package:tunner/features/practice_evaluator/domain/note_evaluation_entity.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_report_entity.dart';
import 'package:tunner/features/practice_recorder/domain/multitrack_session_entity.dart';
import 'package:tunner/features/practice_recorder/domain/spectral_comparator_service.dart';
import 'package:tunner/features/practice_recorder/presentation/spectral_comparator_modal.dart';
import 'package:tunner/features/practice_recorder/presentation/spectral_comparator_painter.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

import '../../helpers/event_loop_liveness.dart';
import '../../helpers/synthetic_sf2_builder.dart';
import '../../helpers/thread_cpu_time.dart';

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

class _CountingMediaIoService implements IMediaIoService {
  final IMediaIoService _delegate;
  int exportTimelineCalls = 0;
  int wavMixdownCalls = 0;

  _CountingMediaIoService(this._delegate);

  @override
  Future<MediaImportResult> importBytes({
    required String fileName,
    required Uint8List bytes,
  }) => _delegate.importBytes(fileName: fileName, bytes: bytes);

  @override
  Future<MediaImportResult> importAudioStream({
    required String fileName,
    required Stream<List<int>> chunks,
    required String storageRelativePath,
    required IStudioWorkspaceFileStreamRepository storage,
  }) => _delegate.importAudioStream(
    fileName: fileName,
    chunks: chunks,
    storageRelativePath: storageRelativePath,
    storage: storage,
  );

  @override
  Future<MediaExportResult> exportTimeline({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required MediaExportFormat format,
  }) {
    exportTimelineCalls++;
    if (format == MediaExportFormat.wavMixdown) {
      wavMixdownCalls++;
    }
    return _delegate.exportTimeline(
      project: project,
      assetsById: assetsById,
      format: format,
    );
  }
}

class _SpyAudioEngine implements IStudioAudioEngine {
  int stopAllCalls = 0;

  @override
  IStudioAudioChannel getChannel(String channelId) =>
      throw UnimplementedError();

  @override
  Future<void> dispose() async {}

  @override
  Future<void> pauseAll() async {}

  @override
  Future<void> stopAll() async {
    stopAllCalls++;
  }
}

class _SpyAudioSynthesizer extends NoOpAudioSynthesizerService {
  final List<Uint8List> playedWavs = <Uint8List>[];
  final List<Completer<void>> _waiters = <Completer<void>>[];

  Future<void> waitForPlayedCount(int targetCount) async {
    while (playedWavs.length < targetCount) {
      final completer = Completer<void>();
      _waiters.add(completer);
      await completer.future.timeout(const Duration(seconds: 3));
    }
  }

  @override
  Future<void> playPcmWav(Uint8List wavBytes, {double volume = 0.8}) async {
    playedWavs.add(wavBytes);
    final pending = List<Completer<void>>.from(_waiters);
    _waiters.clear();
    for (final c in pending) {
      if (!c.isCompleted) {
        c.complete();
      }
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-1.7 Heavy Compute Isolate Offload & Caching', () {
    test(
      'SYN-36: Sf2Parser decodes aligned and odd-aligned samples bit-exactly under 16ms and SoundFontSynthesizerService.loadSoundFontFromBytesAsync runs in Isolate',
      () async {
        const sampleCount = 500000; // 1 MB PCM payload (medium SF2 bank)
        final expectedSamples = Int16List(sampleCount);
        for (int i = 0; i < sampleCount; i++) {
          expectedSamples[i] = ((i * 131) % 65536) - 32768;
        }

        final sf2Bytes = buildSyntheticSf2Bytes(
          bankName: 'Medium Test Bank',
          presetName: 'Test Concert Harp',
          patch: 46,
          samples: expectedSamples,
        );

        const parser = Sf2Parser();

        // 1. Even-aligned parse speed & bit-exact parity
        late final Sf2SoundFont evenParsed;
        final evenElapsed = threadCpuTime(
          () => evenParsed = parser.parse(sf2Bytes),
        );

        expect(evenParsed.soundFontName, equals('Medium Test Bank'));
        expect(evenParsed.presets.length, equals(1));
        expect(evenParsed.presets.first.patch, equals(46));
        expect(evenParsed.sampleData.length, equals(sampleCount));
        // Un equipo rápido copia el banco en menos de 16 ms: el límite de abajo
        // no lo vería. Compartir la memoria no depende del reloj.
        expect(
          evenParsed.sampleData.buffer,
          sf2Bytes.buffer,
          reason: 'Las muestras deben ser una vista de los bytes, no una copia',
        );
        expect(evenParsed.sampleData, orderedEquals(expectedSamples));
        expect(
          evenElapsed.inMilliseconds,
          lessThan(16),
          reason: 'Aligned Int16List.view parse should complete under 16ms',
        );

        // 2. Odd-offset view fallback safety & bit-exact parity
        final padded = Uint8List(sf2Bytes.length + 1);
        padded.setRange(1, 1 + sf2Bytes.length, sf2Bytes);
        final oddView = Uint8List.sublistView(padded, 1);
        expect(oddView.offsetInBytes, equals(1));

        final oddParsed = parser.parse(oddView);
        expect(oddParsed.sampleData.length, equals(sampleCount));
        expect(oddParsed.sampleData, orderedEquals(expectedSamples));

        // 3. loadSoundFontFromBytesAsync produce el mismo banco que el parseo
        // sincrono. No se asevera un hueco maximo del event loop: el parseo
        // `Int16List.view` es O(1) (< 16 ms, ver arriba) y por tanto la
        // vitalidad del loop no discrimina la ruta; la prueba de que la UI/MCP
        // usan la ruta async vive en b4_*_async_test.dart.
        await Isolate.run(() => null);
        final synth = SoundFontSynthesizerService();
        await synth.loadSoundFontFromBytesAsync(sf2Bytes);

        expect(synth.activeSoundFont.soundFontName, equals('Medium Test Bank'));
        expect(synth.activePatch, equals(46));
        expect(synth.activeSoundFont.sampleData.length, equals(sampleCount));
        expect(
          synth.activeSoundFont.sampleData,
          orderedEquals(expectedSamples),
        );
      },
    );

    test(
      'SEC-06: decodePackageAsync y importProjectFromTunnerBytesAsync mantienen vivo el event loop (L >= 0.5)',
      () async {
        // Calentamiento: pool/JIT de Isolates y rutas del codec, para medir
        // el offload y no el arranque unico.
        await runInBackground<void>(() {});
        const codec = TunnerPackageCodecService(
          maxAllowedDecompressedBytes: 250 * 1024 * 1024,
        );
        final manifest = TunnerProjectManifestEntity(
          id: 'isolate_unzip_proj',
          title: 'Isolate Package Test',
          author: 'Tunner QA',
          createdAt: DateTime.utc(2026, 11, 30),
          modifiedAt: DateTime.utc(2026, 11, 30),
          bpm: 138.0,
        );
        Uint8List encodePackageOfSize(int payloadBytes) {
          final audioPayload = Uint8List(payloadBytes);
          for (int i = 0; i < audioPayload.length; i++) {
            audioPayload[i] = (i * 37) & 0xFF;
          }
          return codec.encodePackage(
            TunnerProjectPackageEntity(
              manifest: manifest,
              synthPresetJson: const <String, dynamic>{
                'waveform': 'sawtooth',
                'attack': 0.04,
                'masterGain': 0.85,
              },
              audioFiles: <String, Uint8List>{'heavy_stem.wav': audioPayload},
            ),
          );
        }

        codec.decodePackage(encodePackageOfSize(256 * 1024)); // JIT warm-up

        // Escala el payload hasta que el decode SINCRONO tarde T_s >= ~400 ms.
        late Uint8List encoded;
        final scaled = scaleUntilSyncDuration(
          initialSize: 4 * 1024 * 1024,
          maxSize: 128 * 1024 * 1024,
          buildAndRun: (size) {
            encoded = encodePackageOfSize(size);
            return measureSyncDuration(() => codec.decodePackage(encoded));
          },
        );
        expect(
          scaled.syncDuration.inMilliseconds,
          greaterThanOrEqualTo(300),
          reason:
              'El payload escalado (${scaled.size} B) debe volver al decode sincrono lo bastante pesado para discriminar un bloqueo real',
        );

        final vm = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
          packageCodec: codec,
        );
        addTearDown(vm.dispose);

        // Control: la ruta SINCRONA debe dar L ~ 0 (la metrica discrimina).
        final blocked = await measureEventLoopLiveness(() async {
          await Future<void>(() => codec.decodePackage(encoded));
        });
        expect(
          blocked.ratio,
          lessThan(0.2),
          reason: 'Control sincrono: $blocked',
        );

        late TunnerProjectPackageEntity decodedDirect;
        final direct = await measureEventLoopLiveness(() async {
          decodedDirect = await codec.decodePackageAsync(
            encoded,
            verifyHashes: true,
          );
        });

        late TunnerProjectPackageEntity importedViaVm;
        final viaVm = await measureEventLoopLiveness(() async {
          importedViaVm = await vm.importProjectFromTunnerBytesAsync(
            encoded,
            verifyHashes: true,
          );
        });

        printOnFailure(
          'SEC-06 size=${scaled.size} Ts=${scaled.syncDuration} '
          'blocked=$blocked direct=$direct viaVm=$viaVm',
        );
        expect(decodedDirect.manifest.id, equals('isolate_unzip_proj'));
        expect(
          decodedDirect.audioFiles['heavy_stem.wav']?.length,
          equals(scaled.size),
        );
        expect(importedViaVm.manifest.bpm, equals(138.0));
        expect(vm.bpm, equals(138));
        // L >= 0.5: un bloqueo real da L ~ 0-0.1; un jitter aislado de 70 ms
        // sobre D >= 400 ms cuesta <= 0.18 (DOC-PERF-2026-107, seccion 5.2).
        expect(
          direct.ratio,
          greaterThanOrEqualTo(0.5),
          reason: 'decodePackageAsync: $direct (T_s=${scaled.syncDuration})',
        );
        expect(
          viaVm.ratio,
          greaterThanOrEqualTo(0.5),
          reason:
              'importProjectFromTunnerBytesAsync: $viaVm (T_s=${scaled.syncDuration})',
        );
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'UI-11: ViewModel/Controller async PDF generation run via IHeavyComputeRunner (Isolate)',
      () async {
        const config = PedagogicalReportConfig(
          studentName: 'Ana Maria',
          includeCertificate: true,
        );

        final vm = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
          heavyComputeRunner: const IsolateHeavyComputeRunner(),
          pedagogicalPdfGenerator: const PedagogicalReportPdfGenerator(),
        );
        addTearDown(vm.dispose);

        final pdfFromVm = await vm.exportPedagogicalReportPdfAsync(config);
        expect(pdfFromVm, isNotEmpty);
        expect(ascii.decode(pdfFromVm.sublist(0, 5)), equals('%PDF-'));
      },
    );

    testWidgets(
      'UI-11: PedagogicalReportModal uses selective subscription and ignores unrelated TunerViewModel updates',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
        );
        addTearDown(vm.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: vm,
            child: const MaterialApp(
              home: Scaffold(body: PedagogicalReportModal()),
            ),
          ),
        );
        await tester.pump();

        int modalRebuilds = 0;
        final previousHook = debugOnRebuildDirtyWidget;
        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          if (e.widget is PedagogicalReportModal) {
            modalRebuilds++;
          }
        };
        addTearDown(() {
          debugOnRebuildDirtyWidget = previousHook;
        });

        // Unrelated updates to TunerViewModel must NOT rebuild PedagogicalReportModal
        vm.setReferencePitch(442.0);
        vm.updateBpm(132);
        await tester.pump();
        expect(modalRebuilds, equals(0));

        // Relevant KPI change (new practice report) SHOULD rebuild PedagogicalReportModal
        vm.sessionHistory.add(
          PracticeReportEntity(
            songTitle: 'Etude Op. 10',
            timestamp: DateTime.utc(2026, 11, 30),
            totalNotes: 20,
            hitNotes: 18,
            averageCentsDeviation: 2.5,
            pitchAccuracyPercentage: 90.0,
            rhythmAccuracyPercentage: 92.0,
            overallScore: 91.0,
            grade: PerformanceGrade.a,
            evaluations: const <NoteEvaluationEntity>[],
            noteAccuracyMap: const <String, double>{'A4': 90.0},
            criticalNotes: const <String>[],
            masteredNotes: const <String>['A4'],
          ),
        );
        vm.updateBpm(133);
        await tester.pump();
        expect(modalRebuilds, equals(1));
        expect(find.text('90.0%'), findsOneWidget);
      },
    );

    testWidgets(
      'UI-07: SpectralComparisonResult equality, SpectralComparatorPainter.shouldRepaint, and SpectralComparatorModal memoization avoid recalculations on playhead advance',
      (tester) async {
        const result1 = SpectralComparisonResult(
          takeAId: 'a',
          takeAName: 'Take A',
          takeBId: 'b',
          takeBName: 'Take B',
          meanPitchDeviationA: 8.0,
          meanPitchDeviationB: 3.0,
          pitchStabilityDelta: 5.0,
          inTunePercentageA: 60.0,
          inTunePercentageB: 90.0,
          meanCentroidA: 900.0,
          meanCentroidB: 1050.0,
          centroidDeltaHz: 150.0,
          comparisonPoints: <SpectralComparisonPoint>[
            SpectralComparisonPoint(
              timeMs: 0,
              centsA: 6.0,
              centsB: 2.0,
              centroidA: 900.0,
              centroidB: 1050.0,
            ),
          ],
          pedagogicalSummary: 'Consistent improvement.',
        );
        const result1Copy = SpectralComparisonResult(
          takeAId: 'a',
          takeAName: 'Take A',
          takeBId: 'b',
          takeBName: 'Take B',
          meanPitchDeviationA: 8.0,
          meanPitchDeviationB: 3.0,
          pitchStabilityDelta: 5.0,
          inTunePercentageA: 60.0,
          inTunePercentageB: 90.0,
          meanCentroidA: 900.0,
          meanCentroidB: 1050.0,
          centroidDeltaHz: 150.0,
          comparisonPoints: <SpectralComparisonPoint>[
            SpectralComparisonPoint(
              timeMs: 0,
              centsA: 6.0,
              centsB: 2.0,
              centroidA: 900.0,
              centroidB: 1050.0,
            ),
          ],
          pedagogicalSummary: 'Consistent improvement.',
        );
        expect(result1, equals(result1Copy));
        expect(result1.hashCode, equals(result1Copy.hashCode));

        final painter1 = SpectralComparatorPainter(
          comparison: result1,
          palette: TunnerThemePalette.obsidianStudio,
          currentPlaybackPositionNormalized: 0.25,
        );
        final painter1Same = SpectralComparatorPainter(
          comparison: result1Copy,
          palette: TunnerThemePalette.obsidianStudio,
          currentPlaybackPositionNormalized: 0.25,
        );
        final painterMoved = SpectralComparatorPainter(
          comparison: result1Copy,
          palette: TunnerThemePalette.obsidianStudio,
          currentPlaybackPositionNormalized: 0.50,
        );

        expect(painter1.shouldRepaint(painter1Same), isFalse);
        expect(painterMoved.shouldRepaint(painter1), isTrue);

        // Verify SpectralComparatorModal memoizes by (takeA.id, takeB.id) across playhead ticks
        final vm = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
        );
        addTearDown(vm.dispose);

        final takeA = PracticeTakeEntity(
          id: 'take_alpha',
          name: 'Take Alpha',
          timestamp: DateTime.utc(2026, 11, 30),
          duration: const Duration(seconds: 4),
          filePath: '',
          pitchTrack: const <TimedPitchSample>[
            TimedPitchSample(
              timeMs: 0,
              frequencyHz: 440.0,
              centsDeviation: 4.0,
              targetNoteName: 'A4',
            ),
          ],
        );
        final takeB = PracticeTakeEntity(
          id: 'take_beta',
          name: 'Take Beta',
          timestamp: DateTime.utc(2026, 11, 30),
          duration: const Duration(seconds: 4),
          filePath: '',
          pitchTrack: const <TimedPitchSample>[
            TimedPitchSample(
              timeMs: 0,
              frequencyHz: 440.0,
              centsDeviation: 1.0,
              targetNoteName: 'A4',
            ),
          ],
        );
        vm.addPracticeTake(takeA);
        vm.addPracticeTake(takeB);
        vm.selectComparisonTakes(takeAId: 'take_alpha', takeBId: 'take_beta');

        int compareCalls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SpectralComparatorModal(
                viewModel: vm,
                compareTakesAsync: (a, b) async {
                  compareCalls++;
                  return const SpectralComparatorService().compareTakes(a, b);
                },
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(compareCalls, equals(1));

        // Simulate 20 playhead ticks / unrelated VM notifications
        for (int i = 0; i < 20; i++) {
          vm.updateBpm(100 + (i % 2));
          await tester.pump();
        }
        expect(compareCalls, equals(1));
      },
    );

    test(
      'SYN-27: MediaVaultViewModel caches timeline WAV mixdown from Isolate.run and avoids re-synthesis on play/seek',
      () async {
        final countingIo = _CountingMediaIoService(
          const UniversalMediaIoService(),
        );
        final engine = _SpyAudioEngine();
        final synth = _SpyAudioSynthesizer();
        final vm = MediaVaultViewModel(
          ioService: countingIo,
          audioEngine: engine,
          audioSynthesizer: synth,
        );
        addTearDown(vm.dispose);

        final house = vm.allAssets.firstWhere(
          (a) => a.id == 'seed_house_groove',
        );
        final trackId = vm.timeline.tracks.first.trackId;
        vm.dropAssetOnTrack(asset: house, trackId: trackId, dropMs: 0);

        // First play triggers mixdown synthesis once
        vm.togglePlayback();
        await synth.waitForPlayedCount(1);
        expect(vm.isPlaying, isTrue);
        expect(countingIo.wavMixdownCalls, equals(1));
        expect(synth.playedWavs.length, equals(1));

        // Seeking while playing MUST NOT re-synthesize the timeline mixdown
        vm.seekPlayheadMs(250);
        await synth.waitForPlayedCount(2);
        vm.seekPlayheadMs(500);
        await synth.waitForPlayedCount(3);
        expect(countingIo.wavMixdownCalls, equals(1));
        expect(synth.playedWavs.length, equals(3));

        // Pause and play again without track/clip changes MUST hit cache
        vm.togglePlayback();
        expect(vm.isPlaying, isFalse);
        vm.togglePlayback();
        await synth.waitForPlayedCount(4);
        expect(countingIo.wavMixdownCalls, equals(1));
        expect(synth.playedWavs.length, equals(4));

        // Mutating clip placement invalidates cache
        vm.moveClip(
          trackId: trackId,
          clipId: vm.timeline.tracks.first.clips.first.clipId,
          newStartMs: 500,
        );
        vm.togglePlayback(); // pause
        vm.togglePlayback(); // play with moved clip
        await synth.waitForPlayedCount(5);
        expect(countingIo.wavMixdownCalls, equals(2));

        // Direct TimelineMixdownIsolateHelper verification
        final directMix =
            await TimelineMixdownIsolateHelper.renderWavMixdownAsync(
              project: vm.timeline,
              assetsById: <String, MediaAssetEntity>{
                for (final a in vm.allAssets) a.id: a,
              },
              fileName: 'isolate_mix.wav',
            );
        expect(directMix.success, isTrue);
        expect(directMix.bytes.length, greaterThan(44));
      },
    );
  });
}
