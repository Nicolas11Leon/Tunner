import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/audio_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/native_sequencer_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/native_studio_audio_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/pcm_wav_synthesizer.dart';
import 'package:tunner/features/dj_console/domain/dj_sampler_bank_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_transition_sfx_synthesizer.dart';
import 'package:tunner/features/drone/domain/harmonic_drone_config.dart';
import 'package:tunner/features/drone/domain/harmonic_drone_synthesizer.dart';
import 'package:tunner/features/media_vault/domain/in_memory_media_vault_repository.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';
import 'package:tunner/features/tuner/domain/temperament_engine.dart';

class _SpyLegacyAudioPlayer extends Fake implements AudioPlayer {
  int playCalls = 0;
  int setSourceCalls = 0;
  final List<Source> sources = <Source>[];

  @override
  Stream<Duration> get onPositionChanged => const Stream<Duration>.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream<Duration>.empty();

  @override
  Stream<void> get onPlayerComplete => const Stream<void>.empty();

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setReleaseMode(ReleaseMode releaseMode) async {}

  @override
  Future<void> setSource(Source source) async {
    setSourceCalls++;
    sources.add(source);
  }

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    playCalls++;
    sources.add(source);
  }

  @override
  Future<void> setPlaybackRate(double playbackRate) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

double _rms(Float32List samples) {
  if (samples.isEmpty) return 0.0;
  double sumSq = 0.0;
  for (final s in samples) {
    sumSq += s * s;
  }
  return math.sqrt(sumSq / samples.length);
}

double _goertzelMagnitude(
  Float32List samples,
  double targetHz,
  int sampleRate,
) {
  if (samples.isEmpty) return 0.0;
  final omega = (2.0 * math.pi * targetHz) / sampleRate;
  final coeff = 2.0 * math.cos(omega);
  double q0 = 0.0;
  double q1 = 0.0;
  double q2 = 0.0;
  for (final x in samples) {
    q0 = coeff * q1 - q2 + x;
    q2 = q1;
    q1 = q0;
  }
  final magSq = q1 * q1 + q2 * q2 - q1 * q2 * coeff;
  return math.sqrt(math.max(0.0, magSq)) / samples.length;
}

Set<String> _snapshotTempEntries() {
  final dir = Directory.systemTemp;
  if (!dir.existsSync()) return const <String>{};
  try {
    return dir.listSync(followLinks: false).map((e) => e.path).toSet();
  } catch (_) {
    return const <String>{};
  }
}

void main() {
  group('A2-US-4.7: Native Realtime Routing Without audioplayers or Temp Files', () {
    test(
      'useNativeAudioEngine defaults to true when native binary is available and avoids legacy AudioPlayer',
      () {
        final nativeEngine = NativeAudioEngineFfi(
          sampleRate: 48000,
          blockSize: 128,
        );
        addTearDown(nativeEngine.dispose);
        expect(nativeEngine.isNativeAvailable, isTrue);

        int legacyFactoryCalls = 0;
        final synth = AudioSynthesizerService(
          nativeAudioEngine: nativeEngine,
          playerFactory: () {
            legacyFactoryCalls++;
            return _SpyLegacyAudioPlayer();
          },
        );
        addTearDown(synth.dispose);

        expect(synth.useNativeAudioEngine, isTrue);
        expect(synth.isUsingNativeEngine, isTrue);
        expect(synth.nativeAudioEngine, same(nativeEngine));
        expect(synth.nativeSequencer, isNotNull);
        expect(synth.nativeSequencer!.isAvailable, isTrue);
        expect(legacyFactoryCalls, equals(0));
      },
    );

    test(
      'notes, metronome, diapason, drone, SFX and timeline render through NativeAudioEngineFfi / NativeSequencerFfi with zero temp files',
      () async {
        const sampleRate = 48000;
        const blockSize = 512;
        final nativeEngine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockSize,
        );
        addTearDown(nativeEngine.dispose);
        expect(nativeEngine.setMasterLimiter(enabled: false), equals(0));

        final nativeSequencer = NativeSequencerFfi.attach(nativeEngine);
        addTearDown(nativeSequencer.dispose);

        final studioAudioEngine = NativeStudioAudioEngine(
          nativeEngine: nativeEngine,
          sequencer: nativeSequencer,
          autoStartDuplex: false,
        );
        addTearDown(() async {
          await studioAudioEngine.dispose();
        });

        final synth = AudioSynthesizerService(
          audioEngine: studioAudioEngine,
          nativeAudioEngine: nativeEngine,
          nativeSequencer: nativeSequencer,
          useNativeAudioEngine: true,
        );
        addTearDown(synth.dispose);

        final tempBefore = _snapshotTempEntries();
        final outL = Float32List(blockSize);
        final outR = Float32List(blockSize);

        // 1. Metronomo por motor nativo
        await synth.playMetronomeClick(isDownbeat: true, volume: 0.9);
        expect(nativeEngine.renderBlock(leftOut: outL, rightOut: outR), 0);
        expect(_rms(outL), greaterThan(0.01));

        // Drenar cola de click para aislar la siguiente ruta
        for (int i = 0; i < 6; i++) {
          nativeEngine.renderBlock(leftOut: outL, rightOut: outR);
        }

        // 2. Notas melodicas por motor nativo (440 Hz)
        await synth.playNoteTone(
          frequency: 440.0,
          duration: const Duration(milliseconds: 250),
          volume: 0.85,
        );
        final noteBuf = Float32List(2048);
        final noteR = Float32List(2048);
        expect(nativeEngine.renderBlock(leftOut: noteBuf, rightOut: noteR), 0);
        expect(_rms(noteBuf), greaterThan(0.01));
        expect(
          _goertzelMagnitude(noteBuf, 440.0, sampleRate),
          greaterThan(0.01),
        );

        for (int i = 0; i < 20; i++) {
          nativeEngine.renderBlock(leftOut: noteBuf, rightOut: noteR);
        }

        // 3. Diapason y Dron por motor nativo (cero BytesSource / temp files)
        await synth.startDiapasonTone(440.0, volume: 0.75);
        expect(synth.isDiapasonPlaying, isTrue);
        expect(nativeEngine.renderBlock(leftOut: noteBuf, rightOut: noteR), 0);
        expect(
          _goertzelMagnitude(noteBuf, 440.0, sampleRate),
          greaterThan(0.05),
        );
        await synth.stopDiapasonTone();
        expect(synth.isDiapasonPlaying, isFalse);

        final droneWav = const HarmonicDroneSynthesizer()
            .generateDroneWavBuffer(
              config: const HarmonicDroneConfig(
                rootNoteIndex: 9,
                octave: 3,
                volume: 0.8,
              ),
              a4Ref: 440.0,
              temperament: TemperamentEngine.equalTemperament,
              temperamentRootKey: 0,
            );
        await synth.startDroneLoop(droneWav, volume: 0.8);
        expect(synth.isDroneLoopPlaying, isTrue);
        expect(
          studioAudioEngine.getChannel('harmonic_drone').isPlaying,
          isTrue,
        );
        expect(nativeEngine.renderBlock(leftOut: noteBuf, rightOut: noteR), 0);
        expect(_rms(noteBuf), greaterThan(0.005));
        await synth.stopDroneLoop();
        expect(synth.isDroneLoopPlaying, isFalse);

        // 4. SFX y notas SoundFont por playPcmWav nativo
        final sf2Wav = SoundFontSynthesizerService().synthesizeNoteWav(
          midiPitch: 60,
          durationSeconds: 0.2,
        );
        await synth.playPcmWav(sf2Wav, volume: 0.85);
        expect(nativeEngine.renderBlock(leftOut: noteBuf, rightOut: noteR), 0);
        expect(_rms(noteBuf), greaterThan(0.005));

        final sfxPcm = DjTransitionSfxSynthesizer.generatePadBuffer(
          DjSamplerPadType.clubAirhorn,
        );
        final sfxWav = const CanonicalWavCodec().encodeMono16Bit(
          Float64List.fromList(sfxPcm),
          sampleRate: 44100,
        );
        await synth.playPcmWav(sfxWav, volume: 0.85);
        expect(nativeEngine.renderBlock(leftOut: noteBuf, rightOut: noteR), 0);
        expect(_rms(noteBuf), greaterThan(0.005));

        // 5. Timeline en MediaVaultViewModel por motor nativo
        final vaultVm = MediaVaultViewModel(
          repository: InMemoryMediaVaultRepository(),
          audioEngine: studioAudioEngine,
          audioSynthesizer: synth,
        );
        addTearDown(vaultVm.dispose);
        final timelineChannel = studioAudioEngine.getChannel('timeline');
        final timelineWav = PcmWavSynthesizer.generateSineToneWav(
          frequency: 330.0,
          durationSeconds: 0.5,
        );
        await timelineChannel.loadSource(
          bytes: timelineWav,
          loop: false,
          title: 'Timeline Mixdown',
        );
        await timelineChannel.play();
        expect(timelineChannel.isPlaying, isTrue);
        expect(nativeEngine.renderBlock(leftOut: noteBuf, rightOut: noteR), 0);
        expect(
          _goertzelMagnitude(noteBuf, 330.0, sampleRate),
          greaterThan(0.02),
        );
        await studioAudioEngine.stopAll();
        expect(timelineChannel.isPlaying, isFalse);

        final tempAfter = _snapshotTempEntries();
        final newTempFiles = tempAfter.difference(tempBefore);
        expect(
          newTempFiles,
          isEmpty,
          reason:
              'Real-time native playback must never write temporary files: $newTempFiles',
        );
      },
    );

    test(
      'supports simultaneous polyphonic notes without monophonic collapse or spurious completion',
      () async {
        const sampleRate = 48000;
        final nativeEngine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: 512,
        );
        addTearDown(nativeEngine.dispose);
        expect(nativeEngine.setMasterLimiter(enabled: false), equals(0));

        final synth = AudioSynthesizerService(
          nativeAudioEngine: nativeEngine,
          useNativeAudioEngine: true,
        );
        addTearDown(synth.dispose);

        // Acorde simultaneo Do4 (261.63 Hz), Mi4 (329.63 Hz), Sol4 (392.00 Hz), Si4 (493.88 Hz)
        const chordFreqs = <double>[261.63, 329.63, 392.00, 493.88];
        for (final freq in chordFreqs) {
          await synth.playNoteTone(
            frequency: freq,
            duration: const Duration(milliseconds: 400),
            volume: 0.7,
          );
        }

        final bufL = Float32List(4096);
        final bufR = Float32List(4096);
        expect(nativeEngine.renderBlock(leftOut: bufL, rightOut: bufR), 0);

        expect(nativeEngine.getActiveSynthVoiceCount(), equals(4));
        for (final freq in chordFreqs) {
          expect(
            _goertzelMagnitude(bufL, freq, sampleRate),
            greaterThan(0.015),
            reason: 'Expected simultaneous polyphonic energy at $freq Hz',
          );
        }

        // Polifonia simultanea por playPcmWav (sin colapso monofonico en canal unico)
        final wavA = PcmWavSynthesizer.generateSineToneWav(
          frequency: 220.0,
          durationSeconds: 0.4,
        );
        final wavB = PcmWavSynthesizer.generateSineToneWav(
          frequency: 554.37,
          durationSeconds: 0.4,
        );
        await synth.playPcmWav(wavA, volume: 0.6);
        await synth.playPcmWav(wavB, volume: 0.6);

        final pcmL = Float32List(4096);
        final pcmR = Float32List(4096);
        expect(nativeEngine.renderBlock(leftOut: pcmL, rightOut: pcmR), 0);
        expect(nativeEngine.getActiveClipCount(), greaterThanOrEqualTo(2));
        expect(_goertzelMagnitude(pcmL, 220.0, sampleRate), greaterThan(0.02));
        expect(_goertzelMagnitude(pcmL, 554.37, sampleRate), greaterThan(0.02));
      },
    );

    test(
      'feature flag useNativeAudioEngine=false falls back safely to legacy or MemoryAudioSynthesizerService',
      () async {
        final legacyPlayers = <_SpyLegacyAudioPlayer>[];
        final legacySynth = AudioSynthesizerService(
          useNativeAudioEngine: false,
          playerFactory: () {
            final p = _SpyLegacyAudioPlayer();
            legacyPlayers.add(p);
            return p;
          },
        );
        addTearDown(legacySynth.dispose);

        expect(legacySynth.useNativeAudioEngine, isFalse);
        expect(legacySynth.isUsingNativeEngine, isFalse);
        await legacySynth.playMetronomeClick(isDownbeat: true);
        expect(legacyPlayers, isNotEmpty);
        expect(legacyPlayers.first.playCalls, equals(1));

        // Headless safe fallback via MemoryAudioSynthesizerService & disablePlatformPlugins
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_a2_us47_fallback_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final headlessRoot = StudioCompositionRoot.create(
          rootDirectoryProvider: () async => tempDir,
          disablePlatformPlugins: true,
          useNativeAudioEngine: false,
        );
        addTearDown(headlessRoot.dispose);
        expect(headlessRoot.audioEngine, isA<MemoryStudioAudioEngine>());
        expect(
          headlessRoot.audioSynthesizerService.isUsingNativeEngine,
          isFalse,
        );

        final memoryFallback = MemoryAudioSynthesizerService();
        await memoryFallback.playNoteTone(
          frequency: 440.0,
          duration: const Duration(milliseconds: 100),
        );
        expect(memoryFallback.playedNotes, hasLength(1));
      },
    );

    test(
      'StudioCompositionRoot uses NativeAudioEngineFfi and NativeStudioAudioEngine by default when useNativeAudioEngine=true',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_a2_us47_root_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final root = StudioCompositionRoot.create(
          rootDirectoryProvider: () async => tempDir,
          disablePlatformPlugins: false,
          useNativeAudioEngine: true,
          autoStartNativeDuplex: false,
        );
        addTearDown(root.dispose);

        expect(root.useNativeAudioEngine, isTrue);
        expect(root.audioEngine, isA<NativeStudioAudioEngine>());
        expect(root.audioSynthesizerService.isUsingNativeEngine, isTrue);
        expect(root.nativeAudioEngine, isNotNull);
        expect(root.nativeAudioEngine!.isNativeAvailable, isTrue);

        // Verificar enrutamiento completo desde TunerViewModel y MediaVaultViewModel sin archivos temporales
        final tvm = root.createTunerViewModel(seedDefaults: false);
        addTearDown(tvm.dispose);
        await tvm.isInitialized;

        final tempBefore = _snapshotTempEntries();

        await tvm.playSyntheticTone(
          440.0,
          duration: const Duration(milliseconds: 200),
        );
        await tvm.toggleDiapasonTone();
        expect(tvm.isDiapasonPlaying, isTrue);
        await tvm.toggleDiapasonTone();
        expect(tvm.isDiapasonPlaying, isFalse);

        await tvm.toggleDrone();
        expect(tvm.isDronePlaying, isTrue);
        await tvm.stopDrone();
        expect(tvm.isDronePlaying, isFalse);

        tvm.synthesizeSoundFontNote(midiPitch: 64, durationSeconds: 0.2);

        final mv = root.createMediaVaultViewModel();
        addTearDown(mv.dispose);
        mv.togglePlayback();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        mv.stopPlayback();

        final outL = Float32List(1024);
        final outR = Float32List(1024);
        expect(
          root.nativeAudioEngine!.renderBlock(leftOut: outL, rightOut: outR),
          0,
        );

        final tempAfter = _snapshotTempEntries();
        expect(tempAfter.difference(tempBefore), isEmpty);
      },
    );

    test(
      'NativeStudioAudioChannel preserves pause/setVolume/resume/seek invariants without audioplayers',
      () async {
        final nativeEngine = NativeAudioEngineFfi(
          sampleRate: 48000,
          blockSize: 512,
        );
        addTearDown(nativeEngine.dispose);
        expect(nativeEngine.setMasterLimiter(enabled: false), equals(0));

        final studioEngine = NativeStudioAudioEngine(
          nativeEngine: nativeEngine,
          autoStartDuplex: false,
        );
        addTearDown(() async {
          await studioEngine.dispose();
        });

        final ch = studioEngine.getChannel('timeline');
        final wav = PcmWavSynthesizer.generateSineToneWav(
          frequency: 440.0,
          durationSeconds: 0.5,
        );

        await ch.loadSource(bytes: wav, loop: false, title: 'Timeline Track');
        await ch.play();
        expect(ch.isPlaying, isTrue);

        await ch.pause();
        expect(ch.isPaused, isTrue);
        expect(ch.isPlaying, isFalse);

        // Regla cardinal: setVolume durante pausa nunca debe reanudar
        await ch.setVolume(0.25);
        await ch.setVolume(0.9);
        expect(ch.isPaused, isTrue);
        expect(ch.isPlaying, isFalse);

        final pausedL = Float32List(512);
        final pausedR = Float32List(512);
        expect(
          nativeEngine.renderBlock(leftOut: pausedL, rightOut: pausedR),
          0,
        );
        expect(_rms(pausedL), lessThan(1e-6));

        await ch.seek(const Duration(milliseconds: 50));
        await ch.setPlaybackRate(1.25);
        await ch.play();
        expect(ch.isPlaying, isTrue);

        final resumedL = Float32List(1024);
        final resumedR = Float32List(1024);
        expect(
          nativeEngine.renderBlock(leftOut: resumedL, rightOut: resumedR),
          0,
        );
        expect(_rms(resumedL), greaterThan(0.01));

        await studioEngine.stopAll();
        expect(ch.isPlaying, isFalse);
      },
    );
  });
}
