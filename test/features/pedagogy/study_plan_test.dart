import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/guided_lessons/domain/curated_guided_lessons.dart';
import 'package:tunner/features/guided_lessons/data/study_plan_store.dart';
import 'package:tunner/features/guided_lessons/domain/study_plan.dart';

class _Files implements IPlatformFileGateway, IStudioFileBytesReader {
  final saved = <String, Uint8List>{};
  Uint8List? selected;
  @override
  Future<String> getDocumentsDirectoryPath() async => '/docs';
  @override
  Future<String> getTemporaryDirectoryPath() async => '/tmp';
  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async => selected == null
      ? null
      : PlatformPickedFile(name: 'plan.json', bytes: selected);
  @override
  Future<String> saveExportedBytes(String name, Uint8List bytes) async {
    saved['/docs/$name'] = bytes;
    return '/docs/$name';
  }

  @override
  Future<Uint8List?> readFileBytes(String path) async => saved[path];
}

void main() {
  final plan = StudyPlan(
    id: 'lesson-plan',
    title: 'Rutina',
    lessons: CuratedGuidedLessons.all,
  );
  const codec = StudyPlanCodec();

  test('conserva lecciones y rechaza versiones o pasos inválidos', () {
    final encoded = codec.encode(plan);
    final decoded = codec.decode(encoded);
    expect(decoded.lessons.map((l) => l.id), plan.lessons.map((l) => l.id));
    expect(
      decoded.lessons.first.steps.first.targetFrequencyHz,
      plan.lessons.first.steps.first.targetFrequencyHz,
    );
    final json = jsonDecode(encoded) as Map<String, dynamic>;
    json['version'] = 2;
    expect(() => codec.decode(jsonEncode(json)), throwsFormatException);
    json['version'] = 1;
    final lesson =
        (json['lessons'] as List<dynamic>).first as Map<String, dynamic>;
    final step =
        (lesson['steps'] as List<dynamic>).first as Map<String, dynamic>;
    step['targetFrequencyHz'] = -1;
    expect(() => codec.decode(jsonEncode(json)), throwsFormatException);
  });

  test('importa, persiste y recupera sin modificar ante errores', () async {
    final files = _Files()
      ..selected = Uint8List.fromList(utf8.encode(codec.encode(plan)));
    final store = StudyPlanStore(files);
    expect((await store.importFile())?.id, plan.id);
    expect(store.importedLessons.length, plan.lessons.length);
    final restored = StudyPlanStore(files);
    await restored.load();
    expect(restored.plans.single.id, plan.id);
    files.selected = Uint8List.fromList(utf8.encode('{}'));
    await expectLater(restored.importFile(), throwsFormatException);
    expect(restored.plans.single.id, plan.id);
    final path = await restored.exportPlan(restored.plans.single);
    expect(codec.decode(utf8.decode(files.saved[path]!)).id, plan.id);
  });
}
