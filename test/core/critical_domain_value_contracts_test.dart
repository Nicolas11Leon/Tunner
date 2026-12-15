import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/design_system/domain/studio_theme_skin_entity.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';

void main() {
  test('theme persistence preserves value identity and detects changes', () {
    for (final skin in [
      StudioThemeSkinEntity.obsidianPro,
      StudioThemeSkinEntity.neve88rs,
      StudioThemeSkinEntity.cyberpunkSynth,
      StudioThemeSkinEntity.nordCrimson,
      StudioThemeSkinEntity.conservatoryIvory,
    ]) {
      final restored = StudioThemeSkinEntity.fromJson(skin.toJson());
      expect(restored, skin);
      expect(restored.hashCode, skin.hashCode);
      expect(
        StudioThemeSkinEntity.fromJson({...skin.toJson(), 'name': 'Custom'}),
        isNot(skin),
      );
    }
  });

  test('audio profiles preserve channel calibration and validate azimuth', () {
    const calibration = ChannelCalibrationEntity(
      trimDb: -3,
      pan: 0.4,
      stereoWidth: 1.2,
      latencyOffsetMs: 7,
    );
    final profile = AudioProfilePresetEntity.headphoneBinauralPractice.copyWith(
      name: 'Practice',
      channelCalibrations: {'voice': calibration},
      binauralPannerAzimuthDegrees: -90,
    );
    final restored = AudioProfilePresetEntity.fromJson(profile.toJson());
    expect(restored.name, 'Practice');
    expect(restored.binauralPannerAzimuthDegrees, -90);
    expect(restored.channelCalibrations['voice'], calibration);
    expect(
      restored.channelCalibrations['voice']!.hashCode,
      calibration.hashCode,
    );
    expect(calibration.copyWith(pan: 0).pan, 0);
    expect(
      () => profile.copyWith(binauralPannerAzimuthDegrees: double.nan),
      throwsArgumentError,
    );
    expect(
      () => profile.copyWith(binauralPannerAzimuthDegrees: 181),
      throwsArgumentError,
    );
    expect(
      AudioProfilePresetEntity.fromJson({
        ...profile.toJson(),
        'binauralPannerAzimuthDegrees': 900,
      }).binauralPannerAzimuthDegrees,
      180,
    );
  });

  test(
    'drop resolutions preserve value semantics and reject incomplete actions',
    () {
      final payload = StudioDragPayload(
        id: 'a',
        kind: StudioDragPayloadKind.audioFile,
        title: 'Take',
      );
      final target = StudioDropTargetDescriptor(
        targetId: 'deck',
        label: 'Deck',
        zone: StudioDropTargetZone.djDeckA,
      );
      final action = StudioDropAction(
        actionId: 'load',
        label: 'Load',
        description: 'Load audio',
      );
      final alternate = action.copyWith(
        actionId: 'convert',
        requiresTranscode: true,
      );
      final first = StudioDropResolution(
        compatibility: StudioDropCompatibility.compatibleWithTranscode,
        target: target,
        payload: payload,
        primaryAction: action,
        secondaryActions: [alternate],
      );
      final second = StudioDropResolution(
        compatibility: StudioDropCompatibility.compatibleWithTranscode,
        target: target,
        payload: payload,
        primaryAction: action.copyWith(),
        secondaryActions: [alternate.copyWith()],
      );
      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first.requiresTranscode, isTrue);
      expect(first.allActions, hasLength(2));
      expect(() => action.copyWith(label: ' '), throwsArgumentError);
      final failed = StudioDropResolution(
        compatibility: StudioDropCompatibility.incompatible,
        target: target,
        payload: payload,
        incompatibilityReason: 'Unsupported',
      );
      expect(failed.isAccepted, isFalse);
      expect(failed.allActions, isEmpty);
      const ok = StudioDropExecutionResult.ok('Loaded', undoLabel: 'Undo');
      const same = StudioDropExecutionResult(
        success: true,
        message: 'Loaded',
        undoLabel: 'Undo',
        canUndo: true,
      );
      expect(ok, same);
      expect(ok.hashCode, same.hashCode);
      expect(ok.toString(), contains('Loaded'));
    },
  );
}
