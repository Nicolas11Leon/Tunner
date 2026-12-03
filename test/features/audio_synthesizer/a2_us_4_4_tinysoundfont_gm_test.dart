import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/audio_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/data/tiny_soundfont_ffi.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_audio_synthesizer_service.dart';

double _rms(Float32List buffer) {
  if (buffer.isEmpty) return 0.0;
  double sumSq = 0.0;
  for (int i = 0; i < buffer.length; i++) {
    final s = buffer[i];
    expect(s.isFinite, isTrue);
    sumSq += s * s;
  }
  return math.sqrt(sumSq / buffer.length);
}

void main() {
  const sf2AssetPath = 'assets/soundfonts/TimGM6mb.sf2';

  group('A2-US-4.4 TinySoundFont & GM Bank Assets and Build Configuration', () {
    test(
      'tsf.h, TimGM6mb.sf2, license notice, pubspec and build files exist',
      () {
        expect(File('native/engine/third_party/tsf.h').existsSync(), isTrue);
        expect(File('native/engine/tunner_sf2_synth.h').existsSync(), isTrue);
        expect(File('native/engine/tunner_sf2_synth.c').existsSync(), isTrue);
        expect(File(sf2AssetPath).existsSync(), isTrue);
        expect(
          File('assets/soundfonts/LICENSE_TimGM6mb.txt').existsSync(),
          isTrue,
        );

        final licenseText = File(
          'assets/soundfonts/LICENSE_TimGM6mb.txt',
        ).readAsStringSync();
        expect(licenseText, contains('GPL-2.0'));
        expect(licenseText, contains('MIT'));

        final pubspec = File('pubspec.yaml').readAsStringSync();
        expect(pubspec, contains('assets/soundfonts/'));

        final hookBuild = File('hook/build.dart').readAsStringSync();
        expect(hookBuild, contains('native/engine/tunner_sf2_synth.c'));

        final cmake = File('native/engine/CMakeLists.txt').readAsStringSync();
        expect(cmake, contains('tunner_sf2_synth.c'));
      },
    );
  });

  group('A2-US-4.4 Native TinySoundFont FFI & TimGM6mb.sf2 Verification', () {
    test(
      'loads TimGM6mb.sf2 natively and verifies all 128 GM programs plus bank 128 percussion',
      () {
        final synth = TinySoundFontFfi.fromFile(
          sf2AssetPath,
          sampleRate: 44100,
          maxVoices: 64,
        );
        addTearDown(synth.dispose);

        expect(synth.isLoaded, isTrue);
        expect(synth.sampleRate, equals(44100));
        expect(synth.presetCount, greaterThanOrEqualTo(129));

        // Verificar todos los 128 programas General MIDI en banco 0 (0..127)
        for (int program = 0; program < 128; program++) {
          expect(
            synth.hasPreset(bank: 0, preset: program),
            isTrue,
            reason: 'Falta programa GM $program en banco 0 de TimGM6mb.sf2',
          );
          final name = synth.getPresetName(bank: 0, preset: program);
          expect(
            name.trim().isNotEmpty,
            isTrue,
            reason: 'Nombre vacio para programa GM $program',
          );
        }

        // Verificar banco 128 de percusion (Standard Kit en preset 0)
        expect(synth.hasPreset(bank: 128, preset: 0), isTrue);
        final presets = synth.listPresets();
        final percussionPresets = presets
            .where((p) => p.bank == 128)
            .toList(growable: false);
        expect(percussionPresets, isNotEmpty);
      },
    );

    test(
      'loads TimGM6mb.sf2 from memory bytes with identical GM preset catalog',
      () {
        final bytes = File(sf2AssetPath).readAsBytesSync();
        final synth = TinySoundFontFfi.fromBytes(bytes, sampleRate: 44100);
        addTearDown(synth.dispose);

        expect(synth.isLoaded, isTrue);
        expect(synth.hasPreset(bank: 0, preset: 0), isTrue);
        expect(synth.hasPreset(bank: 128, preset: 0), isTrue);
      },
    );

    test(
      'renders non-null stereo audio for piano, strings, winds and percussion',
      () {
        final synth = TinySoundFontFfi.fromFile(
          sf2AssetPath,
          sampleRate: 44100,
          maxVoices: 64,
        );
        addTearDown(synth.dispose);

        final families = <String, ({int bank, int preset, int midiKey})>{
          'piano': (bank: 0, preset: 0, midiKey: 60),
          'strings': (bank: 0, preset: 48, midiKey: 64),
          'winds_flute': (bank: 0, preset: 73, midiKey: 72),
          'winds_trumpet': (bank: 0, preset: 56, midiKey: 67),
          'percussion_snare': (bank: 128, preset: 0, midiKey: 38),
          'percussion_kick': (bank: 128, preset: 0, midiKey: 36),
        };

        for (final entry in families.entries) {
          synth.noteOffAll();
          synth.reset();

          final spec = entry.value;
          final stereo = synth.renderNoteStereo(
            bank: spec.bank,
            preset: spec.preset,
            midiKey: spec.midiKey,
            velocity: 0.85,
            durationSeconds: 0.25,
            releaseTailSeconds: 0.15,
          );

          final expectedFrames = ((0.25 + 0.15) * 44100).round();
          expect(stereo.left.length, equals(expectedFrames));
          expect(stereo.right.length, equals(expectedFrames));

          final rmsL = _rms(stereo.left);
          final rmsR = _rms(stereo.right);
          expect(
            rmsL,
            greaterThan(0.001),
            reason: 'Canal izquierdo mudo para ${entry.key}',
          );
          expect(
            rmsR,
            greaterThan(0.001),
            reason: 'Canal derecho mudo para ${entry.key}',
          );
        }
      },
    );

    test(
      'fails explicitly on non-existent preset in both C and Dart without silent fallback',
      () {
        final synth = TinySoundFontFfi.fromFile(
          sf2AssetPath,
          sampleRate: 44100,
        );
        addTearDown(synth.dispose);

        // Verificar contrato Dart: excepcion explicita en todas las operaciones con preset inexistente
        expect(synth.hasPreset(bank: 0, preset: 999), isFalse);
        expect(synth.hasPreset(bank: 77, preset: 0), isFalse);

        expect(
          () => synth.getPresetIndex(bank: 0, preset: 999),
          throwsA(isA<TinySoundFontPresetNotFoundException>()),
        );
        expect(
          () => synth.getPresetName(bank: 0, preset: 999),
          throwsA(isA<TinySoundFontPresetNotFoundException>()),
        );
        expect(
          () => synth.noteOn(bank: 0, preset: 999, midiKey: 60, velocity: 0.8),
          throwsA(isA<TinySoundFontPresetNotFoundException>()),
        );
        expect(
          () => synth.noteOff(bank: 0, preset: 999, midiKey: 60),
          throwsA(isA<TinySoundFontPresetNotFoundException>()),
        );
        expect(synth.activeVoiceCount, equals(0));

        // Verificar contrato C directo: codigo negativo explicito (-2 = TUNNER_SF2_ERR_PRESET_NOT_FOUND)
        final rawCode = synth.rawNoteOnForTesting(
          bank: 77,
          preset: 120,
          midiKey: 60,
          velocity: 0.8,
        );
        expect(rawCode, equals(TinySoundFontErrorCode.presetNotFound));
        expect(rawCode, equals(-2));

        // Verificar que la salida sigue en silencio absoluto (cero fallback)
        final buf = synth.renderPlanar(512);
        expect(_rms(buf.left), equals(0.0));
        expect(_rms(buf.right), equals(0.0));
      },
    );
  });

  group(
    'A2-US-4.4 Integration with SoundFontSynthesizerService, IAudioSynthesizerService & Audio Engine',
    () {
      test(
        'SoundFontSynthesizerService integrates TimGM6mb.sf2 with stereo WAV and strict preset errors',
        () async {
          final service = SoundFontSynthesizerService.fromSoundFontFile(
            sf2AssetPath,
          );
          addTearDown(service.dispose);

          expect(service.isUsingNativeTinySoundFont, isTrue);
          expect(service.availablePresets.length, greaterThanOrEqualTo(129));

          // Seleccionar cuerdas GM #48 y generar WAV estereo real
          service.selectPreset(patch: 48, bank: 0);
          final stringsWav = service.synthesizeNoteWav(
            midiPitch: 60,
            durationSeconds: 0.25,
            velocity: 100,
            sampleRate: 44100,
          );
          expect(stringsWav.length, greaterThan(44));
          // Verificar cabecera RIFF/WAVE estereo (2 canales, 16-bit, 44100 Hz)
          final header = ByteData.sublistView(stringsWav, 0, 44);
          expect(
            String.fromCharCodes(stringsWav.sublist(0, 4)),
            equals('RIFF'),
          );
          expect(
            String.fromCharCodes(stringsWav.sublist(8, 12)),
            equals('WAVE'),
          );
          expect(header.getUint16(22, Endian.little), equals(2));
          expect(header.getUint32(24, Endian.little), equals(44100));
          expect(header.getUint16(34, Endian.little), equals(16));

          // Verificar pico PCM no nulo en ambos canales
          final pcm = Int16List.sublistView(stringsWav, 44);
          int maxLeft = 0;
          int maxRight = 0;
          for (int i = 0; i + 1 < pcm.length; i += 2) {
            maxLeft = math.max(maxLeft, pcm[i].abs());
            maxRight = math.max(maxRight, pcm[i + 1].abs());
          }
          expect(maxLeft, greaterThan(50));
          expect(maxRight, greaterThan(50));

          // Seleccion de preset inexistente debe fallar explicitamente sin fallback
          expect(
            () => service.selectPreset(patch: 999, bank: 0),
            throwsA(isA<TinySoundFontPresetNotFoundException>()),
          );
        },
      );

      test(
        'AudioSynthesizerService (IAudioSynthesizerService) routes SF2 notes through real bank when configured',
        () async {
          final sf2Service = SoundFontSynthesizerService.fromSoundFontFile(
            sf2AssetPath,
          );
          addTearDown(sf2Service.dispose);

          final memoryAudioEngine = MemoryStudioAudioEngine();
          final IAudioSynthesizerService synth = AudioSynthesizerService(
            audioEngine: memoryAudioEngine,
            soundFontSynthesizer: sf2Service,
            disablePlatformPlugin: true,
          );
          addTearDown(synth.dispose);

          await synth.playNoteTone(
            frequency: 440.0,
            duration: const Duration(milliseconds: 200),
            volume: 0.8,
          );

          final noteChannel =
              memoryAudioEngine.getChannel('instrument_note')
                  as MemoryStudioAudioChannel;
          expect(noteChannel.isPlaying, isTrue);
          expect(noteChannel.loadedBytes, isNotNull);
          expect(noteChannel.loadedBytes!.length, greaterThan(44));
          // Debe ser WAV estereo de 2 canales proveniente de TinySoundFont
          final header = ByteData.sublistView(noteChannel.loadedBytes!, 0, 44);
          expect(header.getUint16(22, Endian.little), equals(2));
        },
      );

      test(
        'TinySoundFontFfi attaches as native pull source to TunnerAudioEngine track and renders stereo mix',
        () {
          final engine = NativeAudioEngineFfi(
            sampleRate: 44100,
            blockSize: 256,
          );
          addTearDown(engine.dispose);
          final sf2 = TinySoundFontFfi.fromFile(
            sf2AssetPath,
            sampleRate: 44100,
          );
          addTearDown(sf2.dispose);

          expect(engine.isNativeAvailable, isTrue);
          expect(engine.setTrackRouteBus(0, 0), equals(0));
          expect(engine.setTrackGainDb(0, 0.0, rampMs: 0.0), equals(0));
          expect(sf2.attachToEngineTrack(engine, 0), equals(0));

          expect(
            sf2.enqueueNoteOn(bank: 0, preset: 0, midiKey: 60, velocity: 0.9),
            equals(0),
          );

          final left = Float32List(256);
          final right = Float32List(256);
          double maxAmp = 0.0;
          for (int block = 0; block < 10; block++) {
            expect(
              engine.renderBlock(leftOut: left, rightOut: right),
              equals(0),
            );
            for (int i = 0; i < 256; i++) {
              maxAmp = math.max(maxAmp, left[i].abs());
              maxAmp = math.max(maxAmp, right[i].abs());
            }
          }
          expect(maxAmp, greaterThan(0.01));
          expect(sf2.detachFromEngineTrack(engine, 0), equals(0));
        },
      );
    },
  );
}
