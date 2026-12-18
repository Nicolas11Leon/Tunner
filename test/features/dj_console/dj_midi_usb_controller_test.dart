import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/dj_console/data/headless_dj_midi_profile_persistence_service.dart';
import 'package:tunner/features/dj_console/data/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_midi_input_service.dart';
import 'package:tunner/features/dj_console/domain/dj_midi_mapping_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_midi_message.dart';
import 'package:tunner/features/dj_console/domain/i_dj_midi_device_port.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DJ-11 External USB MIDI Controller & MIDI Learn', () {
    test('DjMidiMessage parses NoteOn, NoteOff, CC, and 14-bit PitchBend', () {
      final noteOn = DjMidiMessage.fromBytes([0x90, 36, 127]);
      expect(noteOn, isNotNull);
      expect(noteOn!.type, DjMidiMessageType.noteOn);
      expect(noteOn.channel, 0);
      expect(noteOn.data1, 36);
      expect(noteOn.data2, 127);
      expect(noteOn.controlKey, 'midi:ch1:note:36');
      expect(noteOn.normalizedValue, closeTo(1.0, 1e-6));

      final noteOnZeroVel = DjMidiMessage.fromBytes([0x90, 36, 0]);
      expect(noteOnZeroVel!.type, DjMidiMessageType.noteOff);
      expect(noteOnZeroVel.controlKey, 'midi:ch1:note:36');
      expect(noteOnZeroVel.normalizedValue, 0.0);

      final cc = DjMidiMessage.fromBytes([0xB1, 7, 64]);
      expect(cc!.type, DjMidiMessageType.controlChange);
      expect(cc.channel, 1);
      expect(cc.controlKey, 'midi:ch2:cc:7');
      expect(cc.normalizedValue, closeTo(64 / 127.0, 1e-4));

      // 14-bit PitchBend center = 8192 (LSB=0x00, MSB=0x40)
      final pbCenter = DjMidiMessage.fromBytes([0xE0, 0x00, 0x40]);
      expect(pbCenter!.type, DjMidiMessageType.pitchBend);
      expect(pbCenter.value14Bit, 8192);
      expect(pbCenter.bipolarValue, closeTo(0.0, 1e-3));
      expect(pbCenter.controlKey, 'midi:ch1:pb');

      // Roundtrip toBytes -> fromBytes
      final roundtrip = DjMidiMessage.fromBytes(pbCenter.toBytes());
      expect(roundtrip!.value14Bit, 8192);
    });

    test('DjMidiMessage decodes relative jog wheel encodings', () {
      const fwdTwos = DjMidiMessage(
        type: DjMidiMessageType.controlChange,
        channel: 0,
        data1: 34,
        data2: 3,
      );
      const revTwos = DjMidiMessage(
        type: DjMidiMessageType.controlChange,
        channel: 0,
        data1: 34,
        data2: 125,
      );
      expect(
        fwdTwos.relativeEncoderDelta(
          encoding: DjMidiRelativeEncoding.twosComplement,
        ),
        3,
      );
      expect(
        revTwos.relativeEncoderDelta(
          encoding: DjMidiRelativeEncoding.twosComplement,
        ),
        -3,
      );

      const fwdBin = DjMidiMessage(
        type: DjMidiMessageType.controlChange,
        channel: 0,
        data1: 34,
        data2: 67,
      );
      const revBin = DjMidiMessage(
        type: DjMidiMessageType.controlChange,
        channel: 0,
        data1: 34,
        data2: 61,
      );
      expect(
        fwdBin.relativeEncoderDelta(
          encoding: DjMidiRelativeEncoding.binaryOffset,
        ),
        3,
      );
      expect(
        revBin.relativeEncoderDelta(
          encoding: DjMidiRelativeEncoding.binaryOffset,
        ),
        -3,
      );

      const revSignMag = DjMidiMessage(
        type: DjMidiMessageType.controlChange,
        channel: 0,
        data1: 34,
        data2: 0x40 | 4,
      );
      expect(
        revSignMag.relativeEncoderDelta(
          encoding: DjMidiRelativeEncoding.signMagnitude,
        ),
        -4,
      );
    });

    test('DjMidiInputService supports MIDI Learn and conflict resolution', () {
      final triggered = <DjAction>[];
      final service = DjMidiInputService(
        profile: DjMidiProfileEntity.genericDjController(),
        onActionTriggered: triggered.add,
      );

      // Learn an unbound CC/Note to deckBHotCue5
      service.startLearnForAction(DjAction.deckBHotCue5);
      expect(service.isLearnModeActive, isTrue);

      service.handleRawMidiBytes([0x92, 50, 127]); // Ch3 Note 50
      expect(service.isLearnModeActive, isFalse);
      expect(service.pendingConflict, isNull);

      service.handleRawMidiBytes([0x92, 50, 127]);
      expect(triggered, contains(DjAction.deckBHotCue5));

      // Trigger conflict: Ch1 Note 11 is already bound to deckAPlayPause
      service.startLearnForAction(DjAction.deckASync);
      service.handleRawMidiBytes([0x90, 11, 127]);
      expect(service.pendingConflict, isNotNull);
      expect(
        service.pendingConflict!.existingBinding.discreteAction,
        DjAction.deckAPlayPause,
      );

      // Keep existing -> Ch1 Note 11 remains deckAPlayPause
      service.resolveConflict(DjMidiConflictResolution.keepExisting);
      expect(service.pendingConflict, isNull);
      triggered.clear();
      service.handleRawMidiBytes([0x90, 11, 127]);
      expect(triggered, equals([DjAction.deckAPlayPause]));

      // Now learn again and replace existing
      service.startLearnForAction(DjAction.deckASync);
      service.handleRawMidiBytes([0x90, 11, 127]);
      expect(service.pendingConflict, isNotNull);
      service.resolveConflict(DjMidiConflictResolution.replaceExisting);
      triggered.clear();
      service.handleRawMidiBytes([0x90, 11, 127]);
      expect(triggered, equals([DjAction.deckASync]));

      service.dispose();
    });

    test('DjMidiInputService supports 14-bit CC MSB+LSB pairing', () {
      var lastValue = -1.0;
      final service = DjMidiInputService(
        profile: const DjMidiProfileEntity(
          id: '14bit_test',
          name: '14-bit Test',
          deviceName: 'Test',
          bindings: [
            DjMidiBinding(
              controlKey: 'midi:ch1:cc:0',
              mode: DjMidiControlMode.absoluteFader,
              continuousParam: DjMidiContinuousParam.deckAPitch,
              msbCc: 0,
              lsbCc: 32,
            ),
          ],
        ),
        onContinuousChanged: (param, value, {required isRelative}) {
          if (param == DjMidiContinuousParam.deckAPitch) {
            lastValue = value;
          }
        },
      );

      // Send MSB CC 0 = 64, then LSB CC 32 = 0 -> (64 << 7) | 0 = 8192
      service.handleRawMidiBytes([0xB0, 0, 64]);
      service.handleRawMidiBytes([0xB0, 32, 0]);
      expect(lastValue, closeTo(8192 / 16383.0, 1e-4));

      service.dispose();
    });

    test(
      'HeadlessDjMidiProfilePersistenceService persists profiles as JSON',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('dj_midi_test_');
        try {
          final persistence = HeadlessDjMidiProfilePersistenceService(
            rootDirectory: tempDir,
          );
          final initial = await persistence.loadActiveProfile();
          expect(initial.id, 'generic_usb_midi_dj');

          final custom = initial
              .copyWith(id: 'club_xone_custom', name: 'Club Xone Custom')
              .applyBinding(
                const DjMidiBinding(
                  controlKey: 'midi:ch4:note:70',
                  mode: DjMidiControlMode.momentary,
                  discreteAction: DjAction.toggleSplitCue,
                ),
              );
          await persistence.saveActiveProfile(custom);

          // Reload from a fresh instance pointing to the same directory
          final reloadedService = HeadlessDjMidiProfilePersistenceService(
            rootDirectory: tempDir,
          );
          final loaded = await reloadedService.loadActiveProfile();
          expect(loaded.id, 'club_xone_custom');
          expect(loaded.name, 'Club Xone Custom');
          expect(
            loaded.findBinding('midi:ch4:note:70')?.discreteAction,
            DjAction.toggleSplitCue,
          );
          final all = await reloadedService.loadAllProfiles();
          expect(all.any((p) => p.id == 'club_xone_custom'), isTrue);
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    test(
      'DjConsoleViewModel integrates USB MIDI faders, jogs, pads & LED feedback',
      () async {
        final port = InMemoryDjMidiDevicePort(
          initialDevices: const [
            DjMidiDeviceInfo(
              id: 'usb_ddj_1',
              name: 'Pioneer DDJ-FLX4',
              manufacturer: 'AlphaTheta',
            ),
          ],
        );
        final vm = DjConsoleViewModel(
          deckAudioPlayer: MemoryDjDeckAudioPlayer(),
          audioSynthesizer: MemoryAudioSynthesizerService(),
          midiDevicePort: port,
        );
        await Future<void>.delayed(Duration.zero);

        expect(vm.midiDevices.length, 1);
        final connected = await vm.connectMidiDevice('usb_ddj_1');
        expect(connected, isTrue);
        expect(vm.connectedMidiDevices.length, 1);

        // Play Deck A via Ch1 Note 11
        port.emitRawBytes([0x90, 11, 127], deviceId: 'usb_ddj_1');
        await Future<void>.delayed(Duration.zero);
        expect(vm.deckA.isPlaying, isTrue);
        expect(port.sentFeedback, isNotEmpty);

        // Crossfader via Ch1 CC 8 = 127 -> +1.0
        port.emitRawBytes([0xB0, 8, 127], deviceId: 'usb_ddj_1');
        await Future<void>.delayed(Duration.zero);
        expect(vm.crossfader.position, closeTo(1.0, 0.02));

        // Deck A Volume via Ch1 CC 7 = 0 -> 0.0
        port.emitRawBytes([0xB0, 7, 0], deviceId: 'usb_ddj_1');
        await Future<void>.delayed(Duration.zero);
        expect(vm.deckA.volume, closeTo(0.0, 0.02));

        // Jog wheel relative forward via Ch1 CC 34 = 5
        final angleBefore = vm.rotationAngleA;
        port.emitRawBytes([0xB0, 34, 5], deviceId: 'usb_ddj_1');
        await Future<void>.delayed(Duration.zero);
        expect(vm.rotationAngleA, greaterThan(angleBefore));

        vm.dispose();
      },
    );
  });
}
