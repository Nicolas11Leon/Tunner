import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/pedagogy/data/practice_motivation_store.dart';
import 'package:tunner/features/pedagogy/domain/practice_motivation.dart';

class _Files implements IPlatformFileGateway, IStudioFileBytesReader {
  final saved = <String, Uint8List>{};
  @override
  Future<String> getDocumentsDirectoryPath() async => '/docs';
  @override
  Future<String> getTemporaryDirectoryPath() async => '/tmp';
  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async => null;
  @override
  Future<String> saveExportedBytes(String name, Uint8List bytes) async {
    saved['/docs/$name'] = bytes;
    return '/docs/$name';
  }

  @override
  Future<Uint8List?> readFileBytes(String path) async => saved[path];
}

void main() {
  test('calcula rachas y semanas civiles y deduplica sesiones', () {
    final monday = DateTime(2026, 12, 14, 10);
    var ledger = PracticeMotivationLedger()
        .withSession(monday)
        .withSession(monday)
        .withSession(DateTime(2026, 12, 15, 10))
        .withSession(DateTime(2026, 12, 16, 10));
    expect(ledger.totalSessions, 3);
    expect(ledger.currentStreak(DateTime(2026, 12, 17)), 3);
    expect(ledger.currentStreak(DateTime(2026, 12, 18)), 0);
    expect(ledger.weeklySessions(DateTime(2026, 12, 20)), 3);
    expect(ledger.weeklySessions(DateTime(2026, 12, 21)), 0);
    expect(ledger.unlockedAchievements, contains('Tres días seguidos'));
    ledger = PracticeMotivationLedger.fromJson(ledger.withGoal(5).toJson());
    expect(ledger.weeklyGoal, 5);
    expect(ledger.longestStreak(), 3);
    expect(() => ledger.withGoal(0), throwsRangeError);
  });

  test('serializa escrituras y recupera sesiones y meta', () async {
    final files = _Files();
    final store = PracticeMotivationStore(files);
    await Future.wait([
      store.record(DateTime(2026, 12, 14, 10), []),
      store.record(DateTime(2026, 12, 15, 10), []),
      store.setGoal(4, []),
    ]);
    final restored = PracticeMotivationStore(files);
    await restored.load([]);
    expect(restored.ledger.totalSessions, 2);
    expect(restored.ledger.weeklyGoal, 4);
    expect(
      () => PracticeMotivationLedger.fromJson({
        'version': 1,
        'weeklyGoal': 3,
        'days': {
          'invalid': [1],
        },
      }),
      throwsFormatException,
    );
  });
}
