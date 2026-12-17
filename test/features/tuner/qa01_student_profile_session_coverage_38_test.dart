import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/practice_motivation.dart';
import 'package:tunner/features/pedagogy_profiles/domain/i_student_profile_store.dart';
import 'package:tunner/features/pedagogy_profiles/domain/learner_profile_entity.dart';
import 'package:tunner/features/pedagogy_profiles/domain/student_profile.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_report_entity.dart';
import 'package:tunner/features/tuner/presentation/controllers/student_profile_session.dart';
import 'package:tunner/features/tuner/presentation/controllers/tuner_vm_context.dart';

class _MemoryStudentProfileStore implements IStudentProfileStore {
  StudentLibrary? library;
  Object? loadError;
  Object? saveError;
  final Set<int> failOnSaveCalls = {};
  Future<void>? saveGate;
  final List<StudentLibrary> writes = [];

  @override
  Future<StudentLibrary?> load() async {
    if (loadError case final error?) throw error;
    return library;
  }

  @override
  Future<void> save(StudentLibrary value) async {
    writes.add(value);
    await saveGate;
    if (saveError case final error?) throw error;
    if (failOnSaveCalls.contains(writes.length)) {
      throw StateError('intermittent write failure');
    }
    library = value;
  }
}

PracticeReportEntity _report(String title, DateTime timestamp, int notes) =>
    PracticeReportEntity(
      songTitle: title,
      timestamp: timestamp,
      totalNotes: notes,
      hitNotes: notes,
      pitchAccuracyPercentage: 100,
      averageCentsDeviation: 0,
      rhythmAccuracyPercentage: 100,
      overallScore: 100,
      grade: PerformanceGrade.s,
      evaluations: const [],
      noteAccuracyMap: const {},
      criticalNotes: const [],
      masteredNotes: const [],
    );

StudentProgress _progress({
  LearnerProfileEntity? style,
  List<PracticeReportEntity> reports = const [],
  Map<String, String> tasks = const {},
  List<String> lessons = const [],
  PracticeMotivationLedger? motivation,
}) => StudentProgress(
  learningStyle: style ?? LearnerProfileEntity.child(),
  reports: reports,
  taskStatuses: tasks,
  completedLessons: lessons,
  motivation: motivation,
);

void main() {
  group('QA-01 StudentProfileSession', () {
    late TunerVmContext context;
    late _MemoryStudentProfileStore store;
    late StudentProfileSession session;
    var notifications = 0;
    var autoSaves = 0;

    setUp(() {
      store = _MemoryStudentProfileStore();
      notifications = 0;
      autoSaves = 0;
      context = TunerVmContext();
      context.onNotifyListeners = () => notifications++;
      context.onAutoSave = () async {
        autoSaves++;
      };
      session = StudentProfileSession(context, store);
    });

    tearDown(() => context.dispose());

    test(
      'load without saved data creates the writable default profile',
      () async {
        await session.load();

        expect(session.library?.activeId, 'default');
        expect(session.library?.students.single.name, 'Estudiante principal');
        expect(session.error, isNull);
        expect(notifications, 1);

        await session.persist();
        expect(store.writes.single.activeId, 'default');
      },
    );

    test(
      'load restores the active profile and its complete learning state',
      () async {
        final report = _report('Estudio', DateTime.utc(2026, 12, 1), 4);
        final ledger = PracticeMotivationLedger().withSession(
          DateTime.utc(2026, 12, 2),
        );
        final style = LearnerProfileEntity.conservatory();
        store.library = StudentLibrary('b', [
          StudentProfile('a', 'Ana', _progress()),
          StudentProfile(
            'b',
            'Bruno',
            _progress(
              style: style,
              reports: [report],
              tasks: {'task-1': 'done'},
              lessons: ['lesson-1'],
              motivation: ledger,
            ),
          ),
        ]);

        await session.load();

        expect(
          context.learnerProfile.type,
          LearnerProfileType.conservatoryMastery,
        );
        expect(context.isSmartWaitEnabled, style.enableSmartWait);
        expect(context.sessionHistory, [report]);
        expect(context.lastReport, same(report));
        expect(context.taskStatuses, {'task-1': 'done'});
        expect(context.completedLessonIds, ['lesson-1']);
        expect(context.motivationStore.ledger.totalSessions, 1);
      },
    );

    test(
      'legacy progress reconstructs motivation from non-empty reports only',
      () async {
        final success = _report('Song', DateTime.utc(2026, 12, 3), 3);
        final empty = _report('Silence', DateTime.utc(2026, 12, 4), 0);
        store.library = StudentLibrary('a', [
          StudentProfile('a', 'Ana', _progress(reports: [success, empty])),
        ]);

        await session.load();

        expect(context.motivationStore.ledger.totalSessions, 1);
        expect(context.lastReport, same(empty));
      },
    );

    test(
      'load failure exposes a readable error and leaves writes disabled',
      () async {
        store.loadError = StateError('disk offline');

        await session.load();

        expect(session.library, isNull);
        expect(session.error, contains('No se pudo leer la biblioteca'));
        expect(notifications, 1);
        await expectLater(session.create('Nuevo'), throwsStateError);
        await session.persist();
        expect(store.writes, isEmpty);
      },
    );

    test(
      'persist captures current progress and clears an earlier error',
      () async {
        await session.load();
        context.learnerProfile = LearnerProfileEntity.conservatory();
        context.taskStatuses['warmup'] = 'completed';
        context.completedLessonIds.add('lesson-9');
        session.error = 'previous failure';

        await session.persist();

        expect(session.error, isNull);
        expect(
          store.writes.single.students.single.progress.learningStyle.type,
          LearnerProfileType.conservatoryMastery,
        );
        expect(store.writes.single.students.single.progress.taskStatuses, {
          'warmup': 'completed',
        });
        expect(store.writes.single.students.single.progress.completedLessons, [
          'lesson-9',
        ]);
      },
    );

    test('persist records store failures without throwing', () async {
      await session.load();
      store.saveError = StateError('write denied');

      await expectLater(session.persist(), completes);

      expect(session.error, contains('No se pudo guardar el progreso'));
      expect(notifications, 2);
      expect(store.writes, hasLength(1));
    });

    test(
      'select persists the outgoing profile before applying the destination',
      () async {
        final outgoing = _progress(style: LearnerProfileEntity.adult());
        final destination = _progress(
          style: LearnerProfileEntity.child(),
          tasks: {'target': 'ready'},
          lessons: ['lesson-target'],
        );
        store.library = StudentLibrary('a', [
          StudentProfile('a', 'Ana', outgoing),
          StudentProfile('b', 'Beto', destination),
        ]);
        await session.load();
        context.taskStatuses['outgoing'] = 'saved';

        await session.select('b');

        expect(store.writes, hasLength(2));
        expect(store.writes.first.activeId, 'a');
        expect(store.writes.first.students.first.progress.taskStatuses, {
          'outgoing': 'saved',
        });
        expect(store.writes.last.activeId, 'b');
        expect(session.library?.activeId, 'b');
        expect(context.taskStatuses, {'target': 'ready'});
        expect(context.completedLessonIds, ['lesson-target']);
        expect(autoSaves, 1);
      },
    );

    test('selecting the active profile is a no-op', () async {
      await session.load();

      await session.select('default');

      expect(store.writes, isEmpty);
      expect(autoSaves, 0);
    });

    test(
      'select aborts and throws when outgoing progress cannot be saved',
      () async {
        store.library = StudentLibrary('a', [
          StudentProfile('a', 'Ana', _progress()),
          StudentProfile(
            'b',
            'Beto',
            _progress(style: LearnerProfileEntity.child()),
          ),
        ]);
        await session.load();
        store.saveError = StateError('read only');

        await expectLater(session.select('b'), throwsStateError);

        expect(session.library?.activeId, 'a');
        expect(autoSaves, 0);
        expect(session.error, contains('No se pudo guardar el progreso'));
      },
    );

    test('create rejects empty and overlong names', () async {
      await session.load();

      await expectLater(session.create('  '), throwsFormatException);
      await expectLater(session.create('x' * 81), throwsFormatException);

      expect(session.library?.students, hasLength(1));
      expect(store.writes, isEmpty);
    });

    test(
      'create adds a trimmed profile, applies it and requests auto-save',
      () async {
        await session.load();

        await session.create('  Camila  ');

        expect(session.library?.students, hasLength(2));
        expect(session.library?.students.last.name, 'Camila');
        expect(session.library?.activeId, session.library?.students.last.id);
        expect(context.learnerProfile.type, LearnerProfileType.adultDeliberate);
        expect(autoSaves, 1);
        expect(store.writes, hasLength(2));
      },
    );

    test(
      'create rejects a full library after the profile limit is reached',
      () async {
        store.library = StudentLibrary('0', [
          for (var i = 0; i < 32; i++)
            StudentProfile('$i', 'Student $i', _progress()),
        ]);
        await session.load();

        await expectLater(session.create('Overflow'), throwsStateError);

        expect(session.library?.students, hasLength(32));
        expect(store.writes, isEmpty);
      },
    );

    test(
      'persist calls are serialized and continue after an earlier failure',
      () async {
        await session.load();
        final gate = Completer<void>();
        store.saveGate = gate.future;
        store.failOnSaveCalls.add(1);

        final first = session.persist();
        final second = session.persist();
        await Future<void>.delayed(Duration.zero);

        expect(store.writes, hasLength(1));
        gate.complete();
        await Future.wait([first, second]);

        expect(store.writes, hasLength(2));
        expect(session.error, isNull);
      },
    );
  });
}
