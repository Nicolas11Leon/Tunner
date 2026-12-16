import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';

void main() {
  group('AppUserSettingsEntity defensive restoration', () {
    test(
      'uses defaults for invalid values and accepts the legacy pitch key',
      () {
        final diagnostics = <String>[];
        final restored = AppUserSettingsEntity.fromMap({
          'schemaVersion': 0,
          'referencePitchHz': 432,
          'bpm': 301,
          'isSmartWaitEnabled': 'yes',
          'selectedThemeId': '   ',
          'activeScoreId': 42,
          'displayMode': 'unknown',
          'crossfaderCurve': 2,
          'targetRenderFps': 14,
          'centsPrecision': double.nan,
          'pitchRangePercent': 0,
          'defaultKeyLock': 'false',
          'jogSensitivity': 11,
          'metronomeVolume': -1,
        }, onCorruptEntry: diagnostics.add);

        expect(
          restored.schemaVersion,
          AppUserSettingsEntity.currentSchemaVersion,
        );
        expect(restored.referencePitch, 432);
        expect(restored.bpm, 68);
        expect(restored.isSmartWaitEnabled, isFalse);
        expect(restored.selectedThemeId, 'obsidian_studio');
        expect(restored.activeScoreId, isNull);
        expect(restored.displayMode, AppDisplayMode.conservatoryPro);
        expect(restored.targetRenderFps, 60);
        expect(restored.centsPrecision, 0.1);
        expect(restored.pitchRangePercent, 8.0);
        expect(restored.defaultKeyLock, isTrue);
        expect(restored.jogSensitivity, 1.0);
        expect(restored.metronomeVolume, 1.0);
        expect(diagnostics, hasLength(13));
        expect(
          diagnostics.any((message) => message.contains('schemaVersion')),
          isTrue,
        );
        expect(
          diagnostics.any((message) => message.contains('referencePitch')),
          isFalse,
        );
      },
    );

    test('discards malformed collections and preserves valid map entries', () {
      final diagnostics = <String>[];
      final restored = AppUserSettingsEntity.fromMap({
        'customPalettes': 'not-a-list',
        'sessionHistory': [
          <Object, Object>{1: 'non-string key'},
        ],
        'recordingHistory': false,
        'multiTrackSession': 'not-a-map',
        'tuningPresets': <Object>[
          <Object, Object>{1: 'non-string key'},
        ],
        'workspaceScores': 7,
        'learnerProfile': <Object, Object>{1: 'non-string key'},
        'micCalibrationProfile': 9,
        'acousticRigorProfile': <Object, Object>{1: false},
        'workspaceConfiguration': 'invalid',
        'mixerConsole': 5,
        'earTrainingItemsJson': <Object, Object>{
          'valid': {'interval': 'P5'},
          2: {'interval': 'm3'},
          'invalid-value': <Object, Object>{3: 'bad'},
        },
        'taskStatuses': <Object, Object>{
          'lesson-a': 'complete',
          'lesson-b': 3,
          4: 'invalid-key',
        },
        'completedLessonIds': ['lesson-a', 3, null],
        'displayMode': 'invalid-mode',
        'crossfaderCurve': <int>[1],
      }, onCorruptEntry: diagnostics.add);

      expect(restored.customPalettes, isEmpty);
      expect(restored.sessionHistory, isEmpty);
      expect(restored.recordingHistory, isEmpty);
      expect(restored.multiTrackSession, isNull);
      expect(restored.tuningPresets, isEmpty);
      expect(restored.workspaceScores, isEmpty);
      expect(restored.earTrainingItemsJson, {
        'valid': {'interval': 'P5'},
      });
      expect(restored.taskStatuses, {'lesson-a': 'complete'});
      expect(restored.completedLessonIds, ['lesson-a']);
      expect(restored.displayMode, AppDisplayMode.conservatoryPro);
      expect(diagnostics, isNotEmpty);
      expect(
        diagnostics.any((message) => message.contains('earTrainingItemsJson')),
        isTrue,
      );
      expect(
        diagnostics.any((message) => message.contains('taskStatuses')),
        isTrue,
      );
    });

    test('requires a JSON object at the root and propagates syntax errors', () {
      expect(
        () => AppUserSettingsEntity.fromJson('[]'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AppUserSettingsEntity.fromJson('{'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
