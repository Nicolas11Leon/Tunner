import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_resampler.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/domain/i_master_bus_audio_tap.dart';
import 'package:tunner/core/audio/domain/offline_master_limiter.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/infrastructure/studio_master_capture_service.dart';
import 'package:tunner/core/audio/presentation/panels/master_strip_panel.dart';
import 'package:tunner/core/audio/presentation/panels/mastering_chain_panel.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';
import 'package:tunner/core/file_system/data/posix_file_gateway.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_stem_export_persistence_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_audio_synthesizer.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_export_entity.dart';
import 'package:tunner/features/media_vault/data/timeline_mixdown_isolate_helper.dart';
import 'package:tunner/features/media_vault/data/universal_media_io_service.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/media_vault_headless_controller.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/mixer/domain/mixer_track_entity.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/practice_recorder/data/practice_recorder_service.dart';
import 'package:tunner/features/practice_recorder/domain/practice_recording_entity.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recorder_controller.dart';
import 'package:tunner/features/score_editor/presentation/score_editor_controller.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/data/universal_score_importer_service.dart';

import 'mock_recorder_services.dart';

double _computeRms(List<double> samples) {
  if (samples.isEmpty) return 0.0;
  double sumSq = 0.0;
  for (final s in samples) {
    sumSq += s * s;
  }
  return math.sqrt(sumSq / samples.length);
}

double _estimateDominantFrequencyGoertzel(
  Float64List samples,
  int sampleRate,
  List<double> candidateHz,
) {
  double bestHz = candidateHz.first;
  double bestPower = -1.0;
  final n = samples.length;
  for (final freq in candidateHz) {
    final k = (0.5 + (n * freq) / sampleRate).floor();
    final omega = (2.0 * math.pi * k) / n;
    final coeff = 2.0 * math.cos(omega);
    double q0 = 0.0;
    double q1 = 0.0;
    double q2 = 0.0;
    for (int i = 0; i < n; i++) {
      q0 = coeff * q1 - q2 + samples[i];
      q2 = q1;
      q1 = q0;
    }
    final power = q1 * q1 + q2 * q2 - q1 * q2 * coeff;
    if (power > bestPower) {
      bestPower = power;
      bestHz = freq;
    }
  }
  return bestHz;
}

Float64List _buildSine(
  double freqHz,
  int sampleRate,
  int frameCount, {
  double amplitude = 0.5,
}) {
  final out = Float64List(frameCount);
  for (int i = 0; i < frameCount; i++) {
    out[i] = amplitude * math.sin(2.0 * math.pi * freqHz * (i / sampleRate));
  }
  return out;
}

Uint8List _buildMultiInstrumentMidiBytes({
  int gmProgram = 73, // Flute
}) {
  // SMF Type 0: SetTempo, ProgramChange ch0, NoteOn/Off C5 (72), E5 (76), G5 (79),
  // plus Percussion NoteOn/Off Acoustic Bass Drum (36) on ch9.
  final trackData = <int>[
    // Delta 0: Meta Set Tempo (500000 us = 120 BPM)
    0x00, 0xFF, 0x51, 0x03, 0x07, 0xA1, 0x20,
    // Delta 0: Program Change ch 0 -> gmProgram
    0x00, 0xC0, gmProgram & 0x7F,
    // Delta 0: Note On ch 0, C5 (72), vel 100
    0x00, 0x90, 72, 100,
    // Delta 0: Note On ch 9 (percussion), Kick (36), vel 110
    0x00, 0x99, 36, 110,
    // Delta 480 ticks (0x83 0x60 = 1 beat): Note Off C5 & Kick
    0x83, 0x60, 0x80, 72, 0x00,
    0x00, 0x89, 36, 0x00,
    // Delta 0: Note On ch 0, E5 (76), vel 100
    0x00, 0x90, 76, 100,
    // Delta 480 ticks: Note Off E5
    0x83, 0x60, 0x80, 76, 0x00,
    // Delta 0: Note On ch 0, G5 (79), vel 100
    0x00, 0x90, 79, 100,
    // Delta 480 ticks: Note Off G5
    0x83, 0x60, 0x80, 79, 0x00,
    // End of Track
    0x00, 0xFF, 0x2F, 0x00,
  ];
  final header = <int>[
    0x4D, 0x54, 0x68, 0x64, // MThd
    0x00, 0x00, 0x00, 0x06, // len 6
    0x00, 0x00, // format 0
    0x00, 0x01, // 1 track
    0x01, 0xE0, // 480 PPQ
    0x4D, 0x54, 0x72, 0x6B, // MTrk
    (trackData.length >> 24) & 0xFF,
    (trackData.length >> 16) & 0xFF,
    (trackData.length >> 8) & 0xFF,
    trackData.length & 0xFF,
    ...trackData,
  ];
  return Uint8List.fromList(header);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-4.9 REC Master captura real desde bus maestro nativo', () {
    test(
      'NativeAudioEngineFfi expone IMasterBusAudioTap y StudioMasterCaptureService graba WAV real sin buffers vacios',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_us49_master_cap_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 256);
        addTearDown(engine.dispose);
        expect(engine.isNativeAvailable, isTrue);
        expect(engine, isA<IMasterBusAudioTap>());

        final captureService = StudioMasterCaptureService(
          masterBusTap: engine,
          tapPollInterval: const Duration(milliseconds: 10),
        );
        addTearDown(captureService.dispose);

        final destPath = '${tempDir.path}/master_bus_real.wav';
        await captureService.startCapture(
          destinationPath: destPath,
          sampleRate: 48000,
          channels: 2,
        );

        // Renderizar señal real (440 Hz a 0.5) por el grafo nativo tracks -> bus -> master
        expect(
          engine.setTrackSineSource(
            0,
            frequencyHz: 440.0,
            amplitude: 0.5,
            active: true,
          ),
          equals(0),
        );
        expect(engine.setTrackGainDb(0, 0.0, rampMs: 0.0), equals(0));
        expect(engine.setMasterGainDb(0.0, rampMs: 0.0), equals(0));

        final leftOut = Float32List(256);
        final rightOut = Float32List(256);
        // Renderizar ~100 ms (4800 frames = ~19 bloques de 256)
        for (int b = 0; b < 19; b++) {
          expect(
            engine.renderBlock(leftOut: leftOut, rightOut: rightOut),
            equals(0),
          );
        }

        final drained = captureService.drainMasterBusTap();
        expect(drained, greaterThan(0));

        final finalPath = await captureService.stopCapture();
        expect(finalPath, equals(destPath));
        expect(captureService.capturedFrameCount, greaterThanOrEqualTo(4864));

        final wavBytes = await File(destPath).readAsBytes();
        OfflineWavDecoder.validateStrict(wavBytes);
        final decoded = CanonicalWavCodec.decode(wavBytes);

        expect(decoded.sampleRate, equals(48000));
        expect(decoded.channels, equals(2));
        expect(decoded.frameCount, greaterThanOrEqualTo(4864));
        expect(_computeRms(decoded.channelSamples[0]), greaterThan(0.15));
        expect(_computeRms(decoded.channelSamples[1]), greaterThan(0.15));

        final dominantHz = _estimateDominantFrequencyGoertzel(
          decoded.samples,
          decoded.sampleRate,
          const [220.0, 440.0, 660.0, 880.0],
        );
        expect(dominantHz, equals(440.0));
      },
    );

    test(
      'StudioAudioDeviceMatrixService + MasterCaptureService con tap nativo produce WAV no vacio via startMasterRecording/stopMasterRecording',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_us49_matrix_cap_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final engine = NativeAudioEngineFfi(sampleRate: 44100, blockSize: 256);
        addTearDown(engine.dispose);
        final captureService = StudioMasterCaptureService(masterBusTap: engine);
        final outEngine = MemoryStudioAudioEngine();
        final inEngine = MemoryStudioAudioInputEngine();
        final matrixService = StudioAudioDeviceMatrixService(
          outputEngine: outEngine,
          inputEngine: inEngine,
          captureService: captureService,
          headless: true,
        );
        addTearDown(() async {
          matrixService.dispose();
          inEngine.dispose();
          await outEngine.dispose();
        });

        final destPath = '${tempDir.path}/matrix_master_rec.wav';
        await matrixService.startMasterRecording(destPath);
        expect(matrixService.matrix.isMasterRecording, isTrue);

        engine.setTrackSineSource(0, frequencyHz: 523.25, amplitude: 0.45);
        final l = Float32List(512);
        final r = Float32List(512);
        for (int i = 0; i < 8; i++) {
          engine.renderBlock(leftOut: l, rightOut: r);
        }

        final savedPath = await matrixService.stopMasterRecording();
        expect(matrixService.matrix.isMasterRecording, isFalse);
        expect(savedPath, equals(destPath));

        final wavBytes = await File(destPath).readAsBytes();
        OfflineWavDecoder.validateStrict(wavBytes);
        final decoded = CanonicalWavCodec.decode(wavBytes);
        expect(decoded.frameCount, greaterThanOrEqualTo(4096));
        expect(_computeRms(decoded.samples), greaterThan(0.1));
      },
    );
  });

  group(
    'A2-US-4.9 Toma del usuario decodificada, remuestreada e incluida en export/mixdown',
    () {
      test(
        'StemAudioSynthesizer decodifica toma WAV via CanonicalWavCodec, remuestrea de 22050 a 48000 Hz e incluye en mixdown y stem',
        () {
          const takeRate = 22050;
          const targetRate = 48000;
          const takeFreqHz = 660.0;
          // Toma grabada por usuario de 1.0 s a 22050 Hz con tono 660 Hz
          final takeSamples = _buildSine(
            takeFreqHz,
            takeRate,
            takeRate,
            amplitude: 0.55,
          );
          final takeWavBytes = const CanonicalWavCodec().encodeMono16Bit(
            takeSamples,
            sampleRate: takeRate,
          );

          final score = HierarchicalScore(
            title: 'Solo Ensayo',
            baseBpm: 120,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: TimeSignature.commonTime44,
                notes: [HierarchicalNote.rest(startTick: 0, durationTicks: 16)],
              ),
            ],
          );

          const console = MixerConsoleEntity(
            metronomeTrack: AudioTrack(
              id: 'metronome',
              title: 'Metro',
              instrumentIcon: 'timer',
              isMuted: true,
            ),
            stems: [
              AudioTrack(
                id: 'melody',
                title: 'Melodia',
                instrumentIcon: 'music_note',
                isMuted: true,
              ),
              AudioTrack(
                id: 'acc',
                title: 'Acompanamiento',
                instrumentIcon: 'piano',
                isMuted: true,
              ),
            ],
          );

          final takeEntity = PracticeRecordingEntity(
            id: 'take_u1',
            filePath: '/tmp/take_u1.wav',
            recordedAt: DateTime.utc(2026, 12, 2),
            duration: const Duration(seconds: 1),
            songTitle: 'Solo Ensayo',
            bpm: 120,
          );

          const synth = StemAudioSynthesizer();
          final bundle = synth.exportStemsAndMidi(
            score: score,
            mixerConsole: console,
            bpm: 120,
            trackTitle: 'Ensayo Remuestreado',
            config: const StemExportConfig(
              sampleRate: targetRate,
              includeMasterMixdown: true,
              includeIndividualStems: true,
              includeMidiFile: false,
              includeRecordedTake: true,
            ),
            recordedTake: takeEntity,
            recordedPcmBytes: takeWavBytes,
          );

          final masterFile = bundle.files.firstWhere(
            (f) => f.fileName.contains('master_mixdown.wav'),
          );
          final takeStemFile = bundle.files.firstWhere(
            (f) => f.fileName.contains('user_recorded_take.wav'),
          );

          OfflineWavDecoder.validateStrict(masterFile.bytes);
          OfflineWavDecoder.validateStrict(takeStemFile.bytes);

          final decodedTakeStem = CanonicalWavCodec.decode(takeStemFile.bytes);
          expect(decodedTakeStem.sampleRate, equals(targetRate));
          // 1.0 s a 48000 Hz => ~48000 frames (NO 22050 frames sin remuestrear)
          expect(decodedTakeStem.frameCount, closeTo(targetRate, 64));
          expect(_computeRms(decodedTakeStem.samples), greaterThan(0.25));
          expect(
            _estimateDominantFrequencyGoertzel(
              decodedTakeStem.samples,
              targetRate,
              const [330.0, 660.0, 1320.0, 1437.0],
            ),
            equals(660.0),
          );

          // El master_mixdown.wav (con partitura/metronomo muteados) debe contener la toma del usuario
          final decodedMaster = CanonicalWavCodec.decode(masterFile.bytes);
          expect(decodedMaster.sampleRate, equals(targetRate));
          expect(_computeRms(decodedMaster.samples), greaterThan(0.2));
          expect(
            _estimateDominantFrequencyGoertzel(
              Float64List.sublistView(decodedMaster.samples, 0, targetRate),
              targetRate,
              const [330.0, 660.0, 1320.0],
            ),
            equals(660.0),
          );
        },
      );

      test(
        'ScoreEditorController y PracticeRecorderController leen el archivo WAV de activeRecording desde disco e incluyen la toma en exportStemsAndMidi',
        () async {
          final tempDir = await Directory.systemTemp.createTemp(
            'tunner_us49_score_take_',
          );
          addTearDown(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });

          final takePath = '${tempDir.path}/user_take_24bit.wav';
          final takePcm = _buildSine(587.33, 44100, 22050, amplitude: 0.5);
          final takeWav = CanonicalWavCodec.encodeMono(
            takePcm,
            sampleRate: 44100,
            format: WavSampleFormat.pcm24,
          );
          await File(takePath).writeAsBytes(takeWav, flush: true);

          // Verifica lectura directa desde PracticeRecorderService y PracticeRecorderController
          final recorderService = PracticeRecorderService();
          addTearDown(recorderService.dispose);
          final serviceRead = await recorderService.readRecordedWavBytes(
            takePath,
          );
          expect(serviceRead, equals(takeWav));

          final gateway = PosixFileGateway(rootDirectory: tempDir);
          final recorderController = PracticeRecorderController(
            recorderService: MockPracticeRecorderService(),
            playbackService: MockAudioPlaybackService(),
            persistenceService: MemoryPersistenceService(),
            platformFileGateway: gateway,
            initialTitle: 'Ensayo D5',
            initialBpm: 120,
            onNotify: () {},
            onAutoSave: () {},
          );
          addTearDown(recorderController.dispose);

          final controllerRead = await recorderController.readRecordingWavBytes(
            PracticeRecordingEntity(
              id: 'rec_disk',
              filePath: takePath,
              recordedAt: DateTime.utc(2026, 12, 2),
              duration: const Duration(milliseconds: 500),
              songTitle: 'Ensayo D5',
              bpm: 120,
            ),
          );
          expect(controllerRead, equals(takeWav));

          final scoreController = ScoreEditorController(
            audioSynthesizer: MemoryAudioSynthesizerService(),
            scoreImporterService: const UniversalScoreImporterService(),
            stemSynthesizer: const StemAudioSynthesizer(),
            exportPersistenceService: const NoOpStemExportPersistenceService(),
            logger: const NoOpStudioLogger(),
            onNotify: () {},
          );

          final pkg = SongPackage(
            id: 'pkg_take',
            title: 'Ensayo D5',
            composer: 'Usuario',
            genre: MusicGenre.classical,
            difficulty: SongDifficulty.beginner,
            defaultBpm: 120,
            score: HierarchicalScore(
              title: 'Ensayo D5',
              baseBpm: 120,
              measures: [
                MeasureEntity(
                  index: 0,
                  timeSignature: TimeSignature.commonTime44,
                  notes: [
                    HierarchicalNote.rest(startTick: 0, durationTicks: 16),
                  ],
                ),
              ],
            ),
            tracks: const [
              AudioTrack(
                id: 'melody',
                title: 'Melodia',
                instrumentIcon: 'music_note',
                isMuted: true,
              ),
            ],
          );

          final bundle = await scoreController.exportStemsAndMidi(
            activePackage: pkg,
            mixerConsole: MixerConsoleEntity(
              metronomeTrack: const AudioTrack(
                id: 'metronome',
                title: 'Metro',
                instrumentIcon: 'timer',
                isMuted: true,
              ),
              stems: pkg.tracks,
            ),
            bpm: 120,
            recordedTake: PracticeRecordingEntity(
              id: 'rec_disk',
              filePath: takePath,
              recordedAt: DateTime.utc(2026, 12, 2),
              duration: const Duration(milliseconds: 500),
              songTitle: 'Ensayo D5',
              bpm: 120,
            ),
            recordedTakeWavBytes: controllerRead,
            config: const StemExportConfig(
              sampleRate: 48000,
              includeMasterMixdown: true,
              includeIndividualStems: true,
              includeMidiFile: false,
              includeRecordedTake: true,
            ),
          );

          final takeStem = bundle.files.firstWhere(
            (f) => f.fileName.contains('user_recorded_take.wav'),
          );
          final decodedStem = CanonicalWavCodec.decode(takeStem.bytes);
          expect(decodedStem.sampleRate, equals(48000));
          expect(decodedStem.frameCount, closeTo(24000, 64));
          expect(
            _estimateDominantFrequencyGoertzel(
              decodedStem.samples,
              48000,
              const [293.66, 587.33, 880.0],
            ),
            equals(587.33),
          );
        },
      );
    },
  );

  group(
    'A2-US-4.9 Mixdown del media_vault: remuestreo, trim, MIDI real y limitador',
    () {
      test(
        'AudioResampler preserva frecuencia en windowedSinc y linear para distintas tasas',
        () {
          final src22k = _buildSine(440.0, 22050, 11025, amplitude: 0.6);

          final resampledSinc = AudioResampler.resample(
            src22k,
            sourceRate: 22050,
            targetRate: 48000,
            quality: ResampleQuality.windowedSinc,
          );
          final resampledLinear = AudioResampler.resample(
            src22k,
            sourceRate: 22050,
            targetRate: 48000,
            quality: ResampleQuality.linear,
          );

          expect(resampledSinc.length, equals(24000));
          expect(resampledLinear.length, equals(24000));
          expect(
            _estimateDominantFrequencyGoertzel(resampledSinc, 48000, const [
              220.0,
              440.0,
              880.0,
              957.0,
            ]),
            equals(440.0),
          );
          expect(
            _estimateDominantFrequencyGoertzel(resampledLinear, 48000, const [
              220.0,
              440.0,
              880.0,
              957.0,
            ]),
            equals(440.0),
          );
        },
      );

      test(
        'Mixdown del media_vault aplica remuestreo por pista, recorte trimStartMs/trimEndMs y limitador master',
        () async {
          // Pista A a 22050 Hz: primeros 500 ms silencio, 500..1500 ms tono 440 Hz, 1500..2000 ms silencio
          const srA = 22050;
          final pcmA = Float64List(srA * 2);
          final toneA = _buildSine(440.0, srA, srA, amplitude: 0.75);
          pcmA.setRange(srA ~/ 2, (srA * 3) ~/ 2, toneA);

          // Pista B a 48000 Hz: tono 880 Hz de 1000 ms a amplitud alta (0.85)
          const srB = 48000;
          final pcmB = _buildSine(880.0, srB, srB, amplitude: 0.85);

          final assetA = MediaAssetEntity(
            id: 'asset_a_22k',
            title: 'Track A 22k',
            fileName: 'a.wav',
            extensionName: 'wav',
            kind: MediaAssetKind.audioTrack,
            durationMs: 2000,
            sampleRate: srA,
            createdAt: DateTime.utc(2026, 12, 2),
            pcmSamples: Float32List.fromList(pcmA),
          );
          final assetB = MediaAssetEntity(
            id: 'asset_b_48k',
            title: 'Track B 48k',
            fileName: 'b.wav',
            extensionName: 'wav',
            kind: MediaAssetKind.audioTrack,
            durationMs: 1000,
            sampleRate: srB,
            createdAt: DateTime.utc(2026, 12, 2),
            pcmSamples: Float32List.fromList(pcmB),
          );

          final controller = MediaVaultHeadlessController(
            initialProject: TimelineProjectEntity.defaultWorkspace().copyWith(
              snapToBeatgrid: false,
            ),
          );
          controller.registerAssets([assetA, assetB]);

          final clipAId = controller.placeAssetOnTrack(
            assetId: assetA.id,
            trackId: 'track_deck_a',
            rawStartMs: 0,
          );
          expect(clipAId, isNotNull);

          // Recortar clip A exactamente al tramo [500 ms, 1500 ms] (elimina los 500 ms iniciales de silencio)
          controller.trimClip(
            trackId: 'track_deck_a',
            clipId: clipAId!,
            trimStartMs: 500,
            trimEndMs: 1500,
          );
          final trimmedClip = controller.project.tracks
              .firstWhere((t) => t.trackId == 'track_deck_a')
              .clips
              .single;
          expect(trimmedClip.trimStartMs, equals(500));
          expect(trimmedClip.trimEndMs, equals(1500));
          expect(trimmedClip.durationMs, equals(1000));

          // Colocar clip B superpuesto en track_deck_b (suma 0.75 + 0.85 = 1.60 -> activa OfflineMasterLimiter)
          controller.placeAssetOnTrack(
            assetId: assetB.id,
            trackId: 'track_deck_b',
            rawStartMs: 0,
          );

          final mixResult =
              await TimelineMixdownIsolateHelper.renderWavMixdownAsync(
                project: controller.project,
                assetsById: {assetA.id: assetA, assetB.id: assetB},
                fileName: 'vault_mix.wav',
                sampleRate: 44100,
                resampleQuality: ResampleQuality.windowedSinc,
              );

          expect(mixResult.success, isTrue);
          OfflineWavDecoder.validateStrict(mixResult.bytes);
          final decoded = CanonicalWavCodec.decode(mixResult.bytes);
          expect(decoded.sampleRate, equals(44100));

          // Gracias al trimStart=500ms, hay energia inmediata en los primeros 100 ms (no silencio inicial)
          final first100Ms = Float64List.sublistView(decoded.samples, 0, 4410);
          expect(_computeRms(first100Ms), greaterThan(0.2));

          // Todas las muestras acotadas dentro del techo del limitador maestro (<= 1.0)
          double maxAbs = 0.0;
          for (final s in decoded.samples) {
            if (s.abs() > maxAbs) maxAbs = s.abs();
          }
          expect(
            maxAbs,
            lessThanOrEqualTo(OfflineMasterLimiter.defaultCeilingLinear + 1e-3),
          );
          expect(maxAbs, lessThanOrEqualTo(1.0));
          expect(maxAbs, greaterThan(0.95));

          // Verificar que la mezcla contiene energia en 440 Hz (Pista A) Y 880 Hz (Pista B) sin desfasaje de pitch
          final firstHalf = Float64List.sublistView(decoded.samples, 0, 22050);
          final p440 = _estimateDominantFrequencyGoertzel(
            firstHalf,
            44100,
            const [220.0, 440.0, 600.0],
          );
          final p880 = _estimateDominantFrequencyGoertzel(
            firstHalf,
            44100,
            const [700.0, 880.0, 1050.0],
          );
          expect(p440, equals(440.0));
          expect(p880, equals(880.0));
        },
      );

      test(
        'Mixdown del media_vault renderiza clips MIDI SMF con instrumentos reales y no con clic de marcador 440 Hz',
        () async {
          final midiBytes = _buildMultiInstrumentMidiBytes(gmProgram: 73);
          const io = UniversalMediaIoService();
          final imported = await io.importBytes(
            fileName: 'flute_perc_pattern.mid',
            bytes: midiBytes,
          );
          expect(imported.success, isTrue);
          final midiAsset = imported.importedAssets.single;
          expect(midiAsset.kind, equals(MediaAssetKind.midiSequence));
          expect(midiAsset.pcmSamples, isNull);
          expect(midiAsset.rawBytes, isNotNull);

          final project = TimelineProjectEntity.defaultWorkspace()
              .copyWith(snapToBeatgrid: false)
              .placeAssetOnTrack(
                asset: midiAsset,
                trackId: 'track_score_midi',
                rawStartMs: 0,
                clipId: 'clip_midi_1',
              );

          SoundFontSynthesizerService? sf2;
          final sf2File = File('assets/soundfonts/TimGM6mb.sf2');
          if (sf2File.existsSync()) {
            sf2 = SoundFontSynthesizerService.fromSoundFontFile(sf2File.path);
            addTearDown(sf2.dispose);
          }

          final mixResult =
              await TimelineMixdownIsolateHelper.renderWavMixdownAsync(
                project: project,
                assetsById: {midiAsset.id: midiAsset},
                fileName: 'midi_real_mix.wav',
                sampleRate: 44100,
                soundFontService: sf2,
              );

          expect(mixResult.success, isTrue);
          OfflineWavDecoder.validateStrict(mixResult.bytes);
          final decoded = CanonicalWavCodec.decode(mixResult.bytes);

          // El antiguo placeholder emitia solo un clic de 50 ms (2205 muestras) a 440 Hz y silencio despues.
          // El MIDI real tiene notas C5, E5, G5 a lo largo de 1.5 s (hasta 66150 muestras).
          final afterClickWindow = Float64List.sublistView(
            decoded.samples,
            10000,
            55000,
          );
          expect(_computeRms(afterClickWindow), greaterThan(0.02));

          // Verificar frecuencias de notas reales (E5 ~ 659.25 Hz, G5 ~ 783.99 Hz) en su tramo correspondiente
          final note2Segment = Float64List.sublistView(
            decoded.samples,
            23000,
            42000,
          );
          final dom2 = _estimateDominantFrequencyGoertzel(
            note2Segment,
            44100,
            const [440.0, 523.25, 659.25, 783.99],
          );
          expect(dom2, isNot(equals(440.0)));
        },
      );
    },
  );

  group('A2-US-4.9 Reactivacion de REC MASTER ocultado en A2-US-2.4', () {
    testWidgets(
      'MasterStripPanel reactiva REC MASTER conectado a startMasterRecording/stopMasterRecording mientras mantiene placeholders de EQ y Comp',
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

        final recBtn = tester.widget<ElevatedButton>(
          find.byKey(const Key('master_rec_btn')),
        );
        expect(recBtn.onPressed, isNotNull);

        matrixService.dispose();
        inputEngine.dispose();
        await outputEngine.dispose();
      },
    );
  });
}
