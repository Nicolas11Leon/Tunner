import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/tiny_soundfont_ffi.dart';

const _sf2Path = 'assets/soundfonts/TimGM6mb.sf2';

TinySoundFontFfi _load({int sampleRate = 44100, int maxVoices = 64}) =>
    TinySoundFontFfi.fromFile(
      _sf2Path,
      sampleRate: sampleRate,
      maxVoices: maxVoices,
    );

double _peak(Float32List samples) =>
    samples.fold<double>(0, (peak, sample) => math.max(peak, sample.abs()));

void main() {
  group('TinySoundFontFfi public contracts', () {
    test('rejects missing, empty and malformed SoundFont inputs', () {
      expect(
        const TinySoundFontException('broken', errorCode: -4).toString(),
        contains('TinySoundFontException(-4): broken'),
      );
      expect(
        () => TinySoundFontFfi.fromFile('  '),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => TinySoundFontFfi.fromFile('/tmp/qa01-missing-soundfont.sf2'),
        throwsA(
          isA<TinySoundFontException>().having(
            (error) => error.errorCode,
            'errorCode',
            TinySoundFontErrorCode.loadFailed,
          ),
        ),
      );
      expect(
        () => TinySoundFontFfi.fromBytes(Uint8List(0)),
        throwsA(isA<TinySoundFontException>()),
      );
      expect(
        () => TinySoundFontFfi.fromBytes(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<TinySoundFontException>()),
      );
      final temporaryDirectory = Directory.systemTemp.createTempSync(
        'tiny-soundfont-invalid-',
      );
      addTearDown(() => temporaryDirectory.deleteSync(recursive: true));
      final invalidFile = File('${temporaryDirectory.path}/invalid.sf2')
        ..writeAsBytesSync([1, 2, 3, 4]);
      expect(
        () => TinySoundFontFfi.fromFile(invalidFile.path),
        throwsA(isA<TinySoundFontException>()),
      );

      final bytes = File(_sf2Path).readAsBytesSync();
      expect(
        () => TinySoundFontFfi.fromFile(_sf2Path, sampleRate: 0),
        throwsA(isA<RangeError>()),
      );
      expect(
        () => TinySoundFontFfi.fromFile(_sf2Path, maxVoices: 0),
        throwsA(isA<RangeError>()),
      );
      expect(
        () => TinySoundFontFfi.fromBytes(bytes, sampleRate: -1),
        throwsA(isA<RangeError>()),
      );
      expect(
        () => TinySoundFontFfi.fromBytes(bytes, maxVoices: 0),
        throwsA(isA<RangeError>()),
      );
      for (final path in ['', 'relative/libtunner.so', '/tmp/missing-lib.so']) {
        expect(
          () => TinySoundFontFfi.fromBytes(bytes, customLibraryPath: path),
          throwsA(isA<ArgumentError>()),
        );
      }
    });

    test(
      'clones memory and file sources into independent offline instances',
      () {
        final bytes = File(_sf2Path).readAsBytesSync();
        final live = TinySoundFontFfi.fromBytes(bytes, sampleRate: 44100);
        addTearDown(live.dispose);
        live.noteOn(bank: 0, preset: 0, midiKey: 60);
        expect(live.activeVoiceCount, greaterThan(0));

        final memoryClone = live.cloneForOfflineRender(
          sampleRate: 22050,
          maxVoices: 16,
        );
        addTearDown(memoryClone.dispose);
        expect(memoryClone.sampleRate, 22050);
        expect(memoryClone.activeVoiceCount, 0);
        expect(memoryClone.hasPreset(bank: 128, preset: 0), isTrue);
        expect(live.sampleRate, 44100);
        expect(live.activeVoiceCount, greaterThan(0));

        final fromFile = _load();
        addTearDown(fromFile.dispose);
        final fileClone = fromFile.cloneForOfflineRender(sampleRate: 48000);
        addTearDown(fileClone.dispose);
        expect(fileClone.sampleRate, 48000);
        expect(fileClone.presetCount, fromFile.presetCount);
        expect(
          TinySoundFontPresetInfo(
            index: 0,
            bank: 128,
            presetNumber: 0,
            name: 'Kit',
          ).isPercussionBank,
          isTrue,
        );
        expect(
          TinySoundFontPresetInfo(
            index: 0,
            bank: 0,
            presetNumber: 0,
            name: 'Piano',
          ).isPercussionBank,
          isFalse,
        );
      },
    );

    test('validates pitch, velocity, gain and sample-rate changes', () {
      final synth = _load();
      addTearDown(synth.dispose);

      expect(() => synth.sampleRate = 0, throwsA(isA<RangeError>()));
      synth.sampleRate = 48000;
      expect(synth.sampleRate, 48000);
      expect(
        () => synth.setGlobalGainDb(double.nan),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => synth.setGlobalGainDb(double.infinity),
        throwsA(isA<ArgumentError>()),
      );
      synth.setGlobalGainDb(-6);

      expect(synth.hasPreset(bank: -1, preset: 0), isFalse);
      expect(synth.hasPreset(bank: 0, preset: -1), isFalse);
      expect(
        () => synth.getPresetIndex(bank: -1, preset: 0),
        throwsA(isA<TinySoundFontPresetNotFoundException>()),
      );
      expect(
        () => synth.getPresetName(bank: 0, preset: -1),
        throwsA(isA<TinySoundFontPresetNotFoundException>()),
      );
      expect(
        () => synth.noteOn(bank: 0, preset: 0, midiKey: 128),
        throwsA(isA<RangeError>()),
      );
      expect(
        () => synth.noteOn(bank: 0, preset: 0, midiKey: 60, velocity: 1.1),
        throwsA(isA<RangeError>()),
      );
      expect(
        () =>
            synth.noteOn(bank: 0, preset: 0, midiKey: 60, velocity: double.nan),
        throwsA(isA<RangeError>()),
      );
      expect(
        () => synth.noteOff(bank: 0, preset: 0, midiKey: -1),
        throwsA(isA<RangeError>()),
      );
      synth.noteOn(bank: 0, preset: 0, midiKey: 60);
      expect(synth.activeVoiceCount, greaterThan(0));
      synth.noteOffAll();
      synth.noteOn(bank: 0, preset: 0, midiKey: 60);
      synth.reset();
    });

    test(
      'renders planar and interleaved buffers with explicit frame bounds',
      () {
        final synth = _load();
        addTearDown(synth.dispose);

        final emptyPlanar = synth.renderPlanar(0);
        expect(emptyPlanar.left, isEmpty);
        expect(emptyPlanar.right, isEmpty);
        expect(emptyPlanar.sampleRate, 44100);
        expect(synth.renderInterleaved(0), isEmpty);
        expect(() => synth.renderPlanar(-1), throwsA(isA<RangeError>()));
        expect(() => synth.renderInterleaved(-1), throwsA(isA<RangeError>()));

        synth.noteOn(bank: 0, preset: 0, midiKey: 60, velocity: 0.9);
        final left = Float32List(256);
        final right = Float32List(192);
        synth.renderPlanarInto(left, right);
        expect(_peak(left.sublist(0, 192)), greaterThan(0));
        expect(_peak(right), greaterThan(0));
        expect(left.skip(192).every((sample) => sample == 0), isTrue);
        expect(
          () => synth.renderPlanarInto(
            Float32List(8),
            Float32List(8),
            frameCount: 9,
          ),
          throwsA(isA<RangeError>()),
        );

        final mixLeft = Float32List(128)..fillRange(0, 128, 0.25);
        final mixRight = Float32List(128)..fillRange(0, 128, -0.25);
        synth.renderPlanarInto(
          mixLeft,
          mixRight,
          frameCount: 64,
          mixIntoExisting: true,
        );
        expect(mixLeft.take(64).any((sample) => sample != 0.25), isTrue);
        expect(mixLeft.skip(64).every((sample) => sample == 0.25), isTrue);
        expect(mixRight.skip(64).every((sample) => sample == -0.25), isTrue);

        final interleaved = synth.renderInterleaved(128);
        expect(interleaved, hasLength(256));
        expect(_peak(interleaved), greaterThan(0));
        expect(synth.renderInterleaved(256), hasLength(512));
        expect(
          () => synth.renderNoteStereo(
            bank: 0,
            preset: 0,
            midiKey: 60,
            durationSeconds: -0.1,
          ),
          throwsA(isA<ArgumentError>()),
        );
        expect(
          () => synth.renderNoteStereo(
            bank: 0,
            preset: 0,
            midiKey: 60,
            releaseTailSeconds: double.infinity,
          ),
          throwsA(isA<ArgumentError>()),
        );
        final zeroSustain = synth.renderNoteStereo(
          bank: 0,
          preset: 0,
          midiKey: 60,
          durationSeconds: 0,
          releaseTailSeconds: 0.01,
        );
        expect(zeroSustain.left, hasLength(441));
        expect(zeroSustain.right, hasLength(441));
      },
    );

    test('enqueues valid notes and translates preset errors', () {
      final synth = _load();
      addTearDown(synth.dispose);

      expect(
        synth.enqueueNoteOn(bank: 0, preset: 0, midiKey: 64, velocity: 0.7),
        TinySoundFontErrorCode.ok,
      );
      expect(
        synth.enqueueNoteOff(bank: 0, preset: 0, midiKey: 64),
        TinySoundFontErrorCode.ok,
      );
      expect(
        () => synth.enqueueNoteOn(bank: 0, preset: 0, midiKey: 128),
        throwsA(isA<RangeError>()),
      );
      expect(
        () => synth.enqueueNoteOff(bank: 0, preset: 0, midiKey: 128),
        throwsA(isA<RangeError>()),
      );
      expect(
        () => synth.enqueueNoteOn(bank: 0, preset: 999, midiKey: 64),
        throwsA(isA<TinySoundFontPresetNotFoundException>()),
      );
      expect(
        () => synth.enqueueNoteOff(bank: 0, preset: 999, midiKey: 64),
        throwsA(isA<TinySoundFontPresetNotFoundException>()),
      );
    });

    test('dispose is idempotent and all later reads fail explicitly', () {
      final synth = _load();
      expect(synth.isLoaded, isTrue);
      synth.dispose();
      synth.dispose();

      expect(synth.isDisposed, isTrue);
      expect(synth.isLoaded, isFalse);
      expect(() => synth.sampleRate, throwsA(isA<StateError>()));
      expect(() => synth.presetCount, throwsA(isA<StateError>()));
      expect(() => synth.activeVoiceCount, throwsA(isA<StateError>()));
      expect(() => synth.cloneForOfflineRender(), throwsA(isA<StateError>()));
    });
  });
}
