import 'package:tunner/features/pedagogy/domain/practice_motivation.dart';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import 'package:tunner/features/pedagogy_profiles/data/student_profile_store.dart';
import 'package:tunner/features/pedagogy_profiles/domain/learner_profile_entity.dart';
import 'package:tunner/features/pedagogy_profiles/domain/student_profile.dart';

class MemoryStudentFiles extends NoOpPlatformFileGateway
    implements IStudioFileBytesReader {
  Uint8List? bytes;
  MemoryStudentFiles();
  @override
  Future<String> getDocumentsDirectoryPath() async => '/memory';
  @override
  Future<Uint8List?> readFileBytes(String path) async => bytes;
  @override
  Future<String> saveExportedBytes(String fileName, Uint8List data) async {
    bytes = data;
    return '/memory/$fileName';
  }
}

void main() {
  test(
    'student library persists distinct progress and active identity',
    () async {
      final files = MemoryStudentFiles();
      final store = StudentProfileStore(files);
      expect(await store.load(), isNull);
      final engine = EbbinghausSpacedRepetitionEngine();
      final library = StudentLibrary('b', [
        StudentProfile(
          'a',
          'Ana',
          StudentProgress(
            learningStyle: LearnerProfileEntity.child(),
            earItems: engine.exportItemsJson(),
            completedLessons: const ['lesson-a'],
            motivation: PracticeMotivationLedger()
                .withGoal(5)
                .withSession(DateTime(2026, 12, 1)),
          ),
        ),
        StudentProfile(
          'b',
          'Beto',
          StudentProgress(
            learningStyle: LearnerProfileEntity.adult(),
            taskStatuses: const {'task-b': 'completed'},
          ),
        ),
      ]);
      await store.save(library);
      final restored = (await store.load())!;
      expect(restored.activeId, 'b');
      expect(restored.students.first.progress.completedLessons, ['lesson-a']);
      expect(restored.students.last.progress.completedLessons, isEmpty);
      expect(
        restored.students.last.progress.taskStatuses['task-b'],
        'completed',
      );
      expect(restored.students.first.progress.earItems, isNotEmpty);
      expect(restored.students.first.progress.motivation!.weeklyGoal, 5);
      expect(restored.students.last.progress.motivation, isNull);
    },
  );

  test('rejects invalid library without silently replacing it', () async {
    final files = MemoryStudentFiles()..bytes = Uint8List.fromList([123]);
    final store = StudentProfileStore(files);
    await expectLater(store.load(), throwsFormatException);
    expect(files.bytes, [123]);
    expect(
      () => StudentLibrary.fromJson({
        'version': 1,
        'activeId': 'x',
        'students': <Object?>[],
      }),
      throwsFormatException,
    );
  });
}
