import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/features/ear_training/domain/ear_training_exercise.dart';
import 'package:tunner/features/ear_training/domain/musical_interval.dart';
import 'package:tunner/features/guided_lessons/domain/pedagogical_task_contract.dart';
import 'package:tunner/features/guided_lessons/domain/task_taxonomy_code.dart';
import 'package:tunner/features/pedagogy_profiles/domain/learner_profile_entity.dart';
import 'package:tunner/features/tuner/presentation/controllers/tuner_pedagogy_session_controller.dart';
import 'package:tunner/features/tuner/presentation/controllers/tuner_vm_context.dart';

void main() {
  group('QA-01 TunerPedagogySessionController', () {
    late TunerVmContext context;
    late TunerPedagogySessionController controller;
    var notifications = 0;
    var autoSaves = 0;

    setUp(() {
      notifications = 0;
      autoSaves = 0;
      context = TunerVmContext();
      context.onNotifyListeners = () => notifications++;
      context.onAutoSave = () async => autoSaves++;
      controller = TunerPedagogySessionController(context);
    });

    tearDown(() => context.dispose());

    test(
      'profile presets synchronize smart wait and reset streak counters',
      () async {
        context.consecutiveSuccesses = 4;
        context.consecutiveErrors = 2;

        controller.setLearnerProfileType(
          LearnerProfileType.conservatoryMastery,
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          context.learnerProfile.type,
          LearnerProfileType.conservatoryMastery,
        );
        expect(context.isSmartWaitEnabled, isFalse);
        expect(context.consecutiveSuccesses, 0);
        expect(context.consecutiveErrors, 0);
        expect(notifications, 1);
        expect(autoSaves, 1);

        controller.setLearnerProfileType(LearnerProfileType.custom);
        expect(context.learnerProfile.type, LearnerProfileType.custom);
      },
    );

    test('updating a profile applies its smart-wait preference', () async {
      final profile = LearnerProfileEntity.child().copyWith(
        enableSmartWait: false,
      );
      context.consecutiveSuccesses = 3;
      context.consecutiveErrors = 1;

      controller.updateLearnerProfile(profile);
      await Future<void>.delayed(Duration.zero);

      expect(context.learnerProfile, same(profile));
      expect(context.isSmartWaitEnabled, isFalse);
      expect(context.consecutiveSuccesses, 0);
      expect(context.consecutiveErrors, 0);
      expect(autoSaves, 1);
      expect(notifications, 1);
    });

    test(
      'rhythm task enters practice mode and completion is idempotent',
      () async {
        final task = StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.rhythm,
            level: TaskLevel.level1,
            subtype: TaskSubtype.polyrhythm,
            sequence: 1,
          ),
          title: 'Polirritmia inicial',
          description: 'Practicar dos pulsos.',
        );

        controller.startPedagogicalTask(task);
        controller.markLessonCompleted('lesson-1');
        controller.markLessonCompleted('lesson-1');
        await Future<void>.delayed(Duration.zero);

        expect(context.activePedagogicalTask, same(task));
        expect(context.taskStatuses[task.code.formatted], 'completed');
        expect(context.isPracticeMode, isTrue);
        expect(context.completedLessonIds, ['lesson-1']);
        expect(notifications, 3);
        expect(autoSaves, 3);
      },
    );

    test('ear-training answers only persist registered intervals', () async {
      final result = EarTrainingAnswerResult.evaluate(
        selected: MusicalInterval.minorSecond,
        target: MusicalInterval.minorSecond,
        centsDeviation: 2,
        responseTimeMs: 50000,
        currentStreak: 1,
      );

      controller.recordEarTrainingAnswer(MusicalInterval.minorSecond, result);
      controller.recordEarTrainingAnswer(MusicalInterval.tritone, result);
      await Future<void>.delayed(Duration.zero);

      expect(autoSaves, 2);
      expect(notifications, 2);
    });

    test('tuning preset clamps reference and enables Auto-Tune once', () async {
      final result = await controller.handleVocalAutotuneDrop(
        StudioDragPayload(
          id: 'preset',
          kind: StudioDragPayloadKind.tuningPreset,
          title: 'Preset 500',
          referenceHz: 500,
        ),
        StudioDropAction(actionId: 'apply', label: 'Aplicar', description: ''),
        StudioDropModifier.none,
      );

      expect(result.success, isTrue);
      expect(context.referencePitch, 466);
      expect(context.vocalPedagogyController.isAutoTuneActive, isTrue);
      expect(notifications, 2);
    });

    test(
      'evaluator adds deterministic fallback take and publishes report',
      () async {
        final drop = await controller.handlePracticeEvaluatorDrop(
          StudioDragPayload(
            id: 'empty-audio',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Silencio',
            metadata: {'durationMs': 900},
          ),
          StudioDropAction(
            actionId: 'evaluate',
            label: 'Evaluar',
            description: '',
          ),
          StudioDropModifier.none,
        );

        expect(drop.result.success, isTrue);
        expect(drop.report, isNotNull);
        expect(context.lastReport, same(drop.report));
        expect(
          context.recorderController.multiTrackSession.takes,
          hasLength(1),
        );
        expect(
          context.recorderController.multiTrackSession.takes.single.duration,
          const Duration(milliseconds: 900),
        );
        expect(notifications, 2);
        await Future<void>.delayed(Duration.zero);
        expect(autoSaves, 2);
      },
    );

    test('missing recording take returns null without notifying', () async {
      expect(await controller.applyAutoTuneToRecordingTake('missing'), isNull);
      expect(notifications, 0);
      expect(autoSaves, 0);
    });

    test('Minus-One delegates mode, user-track and guide-volume changes', () {
      controller.setMinusOneGuideVolume(0.4);
      expect(notifications, 0);

      controller.toggleMinusOneMode(targetTrackId: 'voice');
      controller.setMinusOneUserTrack('voice');
      controller.setMinusOneGuideVolume(0.4);
      controller.toggleMinusOneMode(targetTrackId: 'voice');

      expect(notifications, 4);
    });

    test(
      'score conversion reports missing take and scale snapping saves',
      () async {
        expect(controller.convertActiveRecordingToScorePackage(), isNull);

        controller.snapActiveScoreToScale();
        await Future<void>.delayed(Duration.zero);

        expect(notifications, 1);
        expect(autoSaves, 1);
      },
    );
  });
}
