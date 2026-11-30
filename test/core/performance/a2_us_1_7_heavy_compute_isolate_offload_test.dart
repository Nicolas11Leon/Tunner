import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_channel.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';
import 'package:tunner/core/packaging/domain/tunner_project_package_entity.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_audio_synthesizer_service.dart';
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
import 'package:tunner/features/pedagogy_report/presentation/pedagogical_report_pdf_isolate_helper.dart';
import 'package:tunner/features/practice_evaluator/domain/note_evaluation_entity.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_report_entity.dart';
import 'package:tunner/features/practice_recorder/domain/multitrack_session_entity.dart';
import 'package:tunner/features/practice_recorder/domain/spectral_comparator_service.dart';
import 'package:tunner/features/practice_recorder/presentation/spectral_comparator_modal.dart';
import 'package:tunner/features/practice_recorder/presentation/spectral_comparator_painter.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

Uint8List _buildSyntheticSf2Bytes({
  required String bankName,
  required String presetName,
  required int patch,
  required Int16List samples,
}) {
  void writeFourCC(BytesBuilder b, String tag) {
    final codes = ascii.encode(tag.padRight(4).substring(0, 4));
    b.add(codes);
  }

  void writeUint32(BytesBuilder b, int val) {
    final d = ByteData(4)..setUint32(0, val, Endian.little);
    b.add(d.buffer.asUint8List());
  }

  void writeUint16(BytesBuilder b, int val) {
    final d = ByteData(2)..setUint16(0, val, Endian.little);
    b.add(d.buffer.asUint8List());
  }

  void writeFixed20(BytesBuilder b, String s) {
    final out = Uint8List(20);
    final raw = ascii.encode(s);
    final len = math.min(raw.length, 19);
    out.setRange(0, len, raw);
    b.add(out);
  }

  Uint8List makeChunk(String tag, Uint8List payload) {
    final b = BytesBuilder(copy: false);
    writeFourCC(b, tag);
    writeUint32(b, payload.length);
    b.add(payload);
    if (payload.length.isOdd) b.addByte(0);
    return b.takeBytes();
  }

  Uint8List makeList(String listType, List<Uint8List> subChunks) {
    final inner = BytesBuilder(copy: false);
    writeFourCC(inner, listType);
    for (final c in subChunks) {
      inner.add(c);
    }
    return makeChunk('LIST', inner.takeBytes());
  }

  // INFO
  final nameRaw = Uint8List.fromList([...ascii.encode(bankName), 0]);
  final infoList = makeList('INFO', [makeChunk('INAM', nameRaw)]);

  // sdta/smpl (little endian 16-bit PCM)
  final smplBytes = Uint8List(samples.length * 2);
  final smplData = ByteData.sublistView(smplBytes);
  for (int i = 0; i < samples.length; i++) {
    smplData.setInt16(i * 2, samples[i], Endian.little);
  }
  final sdtaList = makeList('sdta', [makeChunk('smpl', smplBytes)]);

  // pdta chunks (minimal valid 1 preset -> 1 inst -> 1 sample + EOP/EOI/EOS)
  final phdr = BytesBuilder();
  writeFixed20(phdr, presetName);
  writeUint16(phdr, patch);
  writeUint16(phdr, 0); // bank
  writeUint16(phdr, 0); // bagNdx
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);
  // EOP
  writeFixed20(phdr, 'EOP');
  writeUint16(phdr, 0);
  writeUint16(phdr, 0);
  writeUint16(phdr, 1);
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);

  final pbag = BytesBuilder();
  writeUint16(pbag, 0);
  writeUint16(pbag, 0);
  writeUint16(pbag, 1);
  writeUint16(pbag, 0);

  final pgen = BytesBuilder();
  writeUint16(pgen, 41); // instrument
  writeUint16(pgen, 0);

  final inst = BytesBuilder();
  writeFixed20(inst, 'Inst0');
  writeUint16(inst, 0);
  writeFixed20(inst, 'EOI');
  writeUint16(inst, 1);

  final ibag = BytesBuilder();
  writeUint16(ibag, 0);
  writeUint16(ibag, 0);
  writeUint16(ibag, 1);
  writeUint16(ibag, 0);

  final igen = BytesBuilder();
  writeUint16(igen, 53); // sampleID
  writeUint16(igen, 0);

  final shdr = BytesBuilder();
  writeFixed20(shdr, 'Sample0');
  writeUint32(shdr, 0);
  writeUint32(shdr, samples.length);
  writeUint32(shdr, 0);
  writeUint32(shdr, samples.length);
  writeUint32(shdr, 44100);
  shdr.addByte(60); // originalPitch
  shdr.addByte(0); // pitchCorrection
  writeUint16(shdr, 0);
  writeUint16(shdr, 1);
  // EOS
  writeFixed20(shdr, 'EOS');
  for (int i = 0; i < 26; i++) {
    shdr.addByte(0);
  }

  final pdtaList = makeList('pdta', [
    makeChunk('phdr', phdr.takeBytes()),
    makeChunk('pbag', pbag.takeBytes()),
    makeChunk('pgen', pgen.takeBytes()),
    makeChunk('inst', inst.takeBytes()),
    makeChunk('ibag', ibag.takeBytes()),
    makeChunk('igen', igen.takeBytes()),
    makeChunk('shdr', shdr.takeBytes()),
  ]);

  final riffBody = BytesBuilder(copy: false);
  writeFourCC(riffBody, 'sfbk');
  riffBody.add(infoList);
  riffBody.add(sdtaList);
  riffBody.add(pdtaList);
  return makeChunk('RIFF', riffBody.takeBytes());
}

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

        final sf2Bytes = _buildSyntheticSf2Bytes(
          bankName: 'Medium Test Bank',
          presetName: 'Test Concert Harp',
          patch: 46,
          samples: expectedSamples,
        );

        const parser = Sf2Parser();

        // 1. Even-aligned parse speed & bit-exact parity
        final swEven = Stopwatch()..start();
        final evenParsed = parser.parse(sf2Bytes);
        swEven.stop();

        expect(evenParsed.soundFontName, equals('Medium Test Bank'));
        expect(evenParsed.presets.length, equals(1));
        expect(evenParsed.presets.first.patch, equals(46));
        expect(evenParsed.sampleData.length, equals(sampleCount));
        expect(evenParsed.sampleData, orderedEquals(expectedSamples));
        expect(
          swEven.elapsedMilliseconds,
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

        // 3. Async loadSoundFontFromBytesAsync in Isolate.run without blocking main event loop
        await Isolate.run(() => null);
        final synth = SoundFontSynthesizerService();
        int maxTickGapMs = 0;
        final loopWatch = Stopwatch()..start();
        int lastTickMs = 0;
        final ticker = Timer.periodic(const Duration(milliseconds: 2), (_) {
          final nowMs = loopWatch.elapsedMilliseconds;
          final gap = nowMs - lastTickMs;
          if (lastTickMs > 0 && gap > maxTickGapMs) {
            maxTickGapMs = gap;
          }
          lastTickMs = nowMs;
        });

        try {
          await synth.loadSoundFontFromBytesAsync(sf2Bytes);
        } finally {
          ticker.cancel();
        }

        expect(synth.activeSoundFont.soundFontName, equals('Medium Test Bank'));
        expect(synth.activePatch, equals(46));
        expect(synth.activeSoundFont.sampleData.length, equals(sampleCount));
        expect(maxTickGapMs, lessThan(16));
      },
    );

    test(
      'SEC-06: TunnerPackageCodecService.decodePackageAsync and TunerViewModel.importProjectFromTunnerBytesAsync offload ZIP + SHA-256 to Isolate.run',
      () async {
        // Warm up Isolate.run so timer measures offload rather than one-time isolate pool spin-up
        await Isolate.run(() => null);

        // Build a substantial package (~512 KB audio stem) to exercise DEFLATE + SHA-256
        final audioPayload = Uint8List(512 * 1024);
        for (int i = 0; i < audioPayload.length; i++) {
          audioPayload[i] = (i * 37) & 0xFF;
        }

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
        final pkg = TunnerProjectPackageEntity(
          manifest: manifest,
          synthPresetJson: const <String, dynamic>{
            'waveform': 'sawtooth',
            'attack': 0.04,
            'masterGain': 0.85,
          },
          audioFiles: <String, Uint8List>{'heavy_stem.wav': audioPayload},
        );
        final encoded = codec.encodePackage(pkg);

        final vm = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
          packageCodec: codec,
        );
        addTearDown(vm.dispose);

        int maxLoopGapMs = 0;
        final watch = Stopwatch()..start();
        int lastMs = 0;
        final timer = Timer.periodic(const Duration(milliseconds: 2), (_) {
          final now = watch.elapsedMilliseconds;
          if (lastMs > 0) {
            final gap = now - lastMs;
            if (gap > maxLoopGapMs) maxLoopGapMs = gap;
          }
          lastMs = now;
        });

        late TunnerProjectPackageEntity decodedDirect;
        late TunnerProjectPackageEntity importedViaVm;
        try {
          decodedDirect = await codec.decodePackageAsync(
            encoded,
            verifyHashes: true,
          );
          importedViaVm = await vm.importProjectFromTunnerBytesAsync(
            encoded,
            verifyHashes: true,
          );
        } finally {
          timer.cancel();
        }

        expect(decodedDirect.manifest.id, equals('isolate_unzip_proj'));
        expect(
          decodedDirect.audioFiles['heavy_stem.wav']?.length,
          equals(audioPayload.length),
        );
        expect(importedViaVm.manifest.bpm, equals(138.0));
        expect(vm.bpm, equals(138));
        expect(maxLoopGapMs, lessThan(24));
      },
    );

    test(
      'UI-11: PedagogicalReportPdfIsolateHelper and ViewModel/Controller async PDF generation run in Isolate.run',
      () async {
        final session = PedagogicalSessionData.sample();
        const config = PedagogicalReportConfig(
          studentName: 'Ana Maria',
          includeCertificate: true,
        );

        final pdfDirect =
            await PedagogicalReportPdfIsolateHelper.generateReportPdfAsync(
              session: session,
              config: config,
            );
        expect(pdfDirect, isNotEmpty);
        expect(ascii.decode(pdfDirect.sublist(0, 5)), equals('%PDF-'));

        final vm = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetroService(),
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
