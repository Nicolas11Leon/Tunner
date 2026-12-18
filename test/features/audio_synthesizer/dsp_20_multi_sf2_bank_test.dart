import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/multi_soundfont_bank_service.dart';
import 'package:tunner/features/audio_synthesizer/data/tiny_soundfont_bank_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/tiny_soundfont_ffi.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/i_multi_soundfont_bank_service.dart';

const _sf2Path = 'assets/soundfonts/TimGM6mb.sf2';

double _peak(Float32List samples) =>
    samples.fold<double>(0.0, (peak, sample) => math.max(peak, sample.abs()));

void main() {
  group('DSP-20 Multi-SoundFont Bank FFI & Domain Service', () {
    test(
      'loads multiple SF2 slots simultaneously and routes channels with slot 0 fallback',
      () async {
        final service = MultiSoundFontBankService(
          sampleRate: 44100,
          maxVoicesPerSlot: 32,
        );
        addTearDown(service.dispose);

        expect(service.sampleRate, 44100);
        expect(service.isSlotLoaded(0), isFalse);
        expect(service.isSlotLoaded(1), isFalse);

        // Unassigned channels default to -1 and resolve to slot 0.
        expect(
          service.getChannelSlot(4),
          IMultiSoundFontBankService.unassignedSlot,
        );
        expect(service.getEffectiveChannelSlot(4), 0);

        // Load slot 0 from file and slot 1 from memory bytes simultaneously.
        await service.loadSlotFromFile(0, _sf2Path);
        final bytes = await File(_sf2Path).readAsBytes();
        await service.loadSlotFromBytes(1, bytes);

        expect(service.isSlotLoaded(0), isTrue);
        expect(service.isSlotLoaded(1), isTrue);
        expect(service.hasSlotPreset(slotIndex: 0, bank: 0, preset: 0), isTrue);
        expect(
          service.hasSlotPreset(slotIndex: 1, bank: 0, preset: 40),
          isTrue,
        );

        final slot1Presets = service.listSlotPresets(1);
        expect(slot1Presets, isNotEmpty);
        expect(slot1Presets.first.slotIndex, 1);

        // Route channel 1 to slot 1 while channel 0 stays unassigned (fallback to slot 0).
        service.setChannelSlot(1, 1);
        expect(service.getChannelSlot(1), 1);
        expect(service.getEffectiveChannelSlot(1), 1);
        expect(service.getEffectiveChannelSlot(0), 0);

        service.noteOn(
          channel: 0,
          bank: 0,
          preset: 0,
          midiKey: 60,
          velocity: 0.8,
        );
        service.noteOn(
          channel: 1,
          bank: 0,
          preset: 40,
          midiKey: 64,
          velocity: 0.8,
        );
        expect(service.activeVoiceCount, greaterThanOrEqualTo(2));

        final left = Float32List(512);
        final right = Float32List(512);
        service.renderPlanarInto(left, right, frameCount: 512);
        expect(_peak(left), greaterThan(1e-4));
        expect(_peak(right), greaterThan(1e-4));

        // Reset channel 1 back to unassigned -> falls back to slot 0.
        service.setChannelSlot(1, IMultiSoundFontBankService.unassignedSlot);
        expect(service.getEffectiveChannelSlot(1), 0);

        service.noteOff(channel: 0, bank: 0, preset: 0, midiKey: 60);
        service.noteOffAll();
        service.reset();
        service.renderPlanarInto(left, right, frameCount: 512);
        service.renderPlanarInto(left, right, frameCount: 512);
        expect(service.activeVoiceCount, 0);

        service.unloadSlot(1);
        expect(service.isSlotLoaded(1), isFalse);
        expect(service.isSlotLoaded(0), isTrue);
      },
    );

    test(
      'validates arguments, missing files and non-existent presets explicitly',
      () async {
        final bank = TinySoundFontBankFfi(
          sampleRate: 48000,
          maxVoicesPerSlot: 16,
        );
        addTearDown(bank.dispose);

        expect(() => bank.isSlotLoaded(-1), throwsRangeError);
        expect(
          () => bank.isSlotLoaded(TinySoundFontBankFfi.maxSlots),
          throwsRangeError,
        );
        expect(() => bank.setChannelSlot(16, 0), throwsRangeError);
        expect(
          () => bank.loadSlotFromBytes(0, Uint8List(0)),
          throwsA(isA<TinySoundFontException>()),
        );
        expect(
          () => bank.loadSlotFromFile(0, '/tmp/nonexistent-dsp20.sf2'),
          throwsA(
            isA<TinySoundFontException>().having(
              (e) => e.errorCode,
              'errorCode',
              TinySoundFontErrorCode.loadFailed,
            ),
          ),
        );

        bank.loadSlotFromFile(0, _sf2Path);
        expect(
          () => bank.noteOn(channel: 0, bank: 0, preset: 999, midiKey: 60),
          throwsA(isA<TinySoundFontPresetNotFoundException>()),
        );
      },
    );
  });
}
