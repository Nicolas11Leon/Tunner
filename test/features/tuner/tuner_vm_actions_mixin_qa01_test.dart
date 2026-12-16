import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/sf2_models.dart';
import 'package:tunner/features/tuner/domain/hardware_audio_endpoint.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/microphone_calibration_models.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _PitchService extends IPitchDetectorService {
  List<String> inputDevices = const ['Built-in microphone', 'USB interface'];
  String? selectedInput;
  MicrophoneCalibrationProfile? calibrationProfile;

  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}

  @override
  void updateCalibrationProfile(MicrophoneCalibrationProfile profile) {
    calibrationProfile = profile;
  }

  @override
  Future<List<String>> listInputDevices() async => inputDevices;

  @override
  Future<void> setInputDevice(String deviceId) async {
    selectedInput = deviceId;
  }
}

class _SoundFontService implements ISoundFontSynthesizerService {
  final ISoundFontSynthesizerService _fallback =
      const NoOpSoundFontSynthesizerService();
  int selectedPatch = 0;

  @override
  int get activePatch => selectedPatch;

  @override
  Sf2SoundFont get activeSoundFont => _fallback.activeSoundFont;

  @override
  List<Sf2Preset> get availablePresets => _fallback.availablePresets;

  @override
  void loadSoundFontFromBytes(Uint8List sf2Bytes) =>
      _fallback.loadSoundFontFromBytes(sf2Bytes);

  @override
  Future<void> loadSoundFontFromBytesAsync(Uint8List sf2Bytes) =>
      _fallback.loadSoundFontFromBytesAsync(sf2Bytes);

  @override
  void resetToEssentialsBank() => selectedPatch = 0;

  @override
  void selectPatch(int patch) => selectedPatch = patch;

  @override
  Uint8List synthesizeNoteWav({
    required int midiPitch,
    double durationSeconds = 1,
    int velocity = 100,
    int sampleRate = 44100,
  }) => Uint8List(44);
}

void main() {
  group('TunerVmActionsMixin QA-01 delegation', () {
    test(
      'microphone actions clamp profile values and select an input',
      () async {
        final pitch = _PitchService();
        final vm = TunerViewModel(pitchService: pitch);
        addTearDown(vm.dispose);

        vm.setAnchorA4(true);
        vm.setMicrophoneGain(8.0);
        vm.setNoiseGateThreshold(0.0);
        vm.toggleDcBlocker(false);

        expect(vm.anchorA4, isTrue);
        expect(vm.micProfile.digitalGain, 5.0);
        expect(vm.micProfile.noiseGateThreshold, 0.001);
        expect(vm.micProfile.enableDcBlocker, isFalse);
        expect(pitch.calibrationProfile, same(vm.micProfile));

        await vm.refreshAudioDevices();
        expect(vm.availableAudioDevices, pitch.inputDevices);
        await vm.selectAudioDevice('USB interface');
        expect(pitch.selectedInput, 'USB interface');
        expect(vm.micProfile.deviceId, 'USB interface');
      },
    );

    test(
      'chord, timbre, and soundfont actions preserve public state',
      () async {
        final soundFont = _SoundFontService();
        final vm = TunerViewModel(soundFontSynthesizer: soundFont);
        addTearDown(vm.dispose);

        vm.selectSoundFontPatch(4);
        expect(vm.activeSoundFontPatch, 4);
        expect(soundFont.selectedPatch, 4);
        await vm.ensureTimbreAnalysisAsync(fundamentalHz: 440);
        expect(vm.activeTimbreAnalysis.harmonics, isEmpty);

        vm.clearChordHistory();
        expect(vm.chordHistory, isEmpty);
      },
    );

    test('practice motivation updates its weekly goal', () async {
      final vm = TunerViewModel();
      addTearDown(vm.dispose);

      await vm.loadPracticeMotivation();
      await vm.setWeeklyPracticeGoal(5);

      expect(vm.practiceMotivation.weeklyGoal, 5);
    });

    test('monitoring safety follows connected headphone endpoints', () {
      final vm = TunerViewModel();
      addTearDown(vm.dispose);

      vm.setHeadphonesConnected(false);
      final unsafeWarning = vm.getLiveMonitoringSafetyWarning();
      expect(unsafeWarning, isNotEmpty);

      vm.updateHardwareEndpoints(const [
        HardwareAudioEndpoint(
          id: 'wired-headphones',
          name: 'Headphones',
          type: AudioEndpointType.wiredHeadphones,
        ),
      ]);

      expect(vm.getLiveMonitoringSafetyWarning(), isEmpty);
    });

    test('instrument isolation action updates its active state', () {
      final vm = TunerViewModel();
      addTearDown(vm.dispose);

      vm.setInstrumentIsolation(false);
      expect(vm.isInstrumentIsolationActive, isFalse);
      vm.toggleInstrumentIsolation();
      expect(vm.isInstrumentIsolationActive, isTrue);
    });
  });
}
