import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/ear_training_item_entity.dart';

void main() {
  final date = DateTime.utc(2026, 12, 1);
  final item = EarTrainingItemEntity(
    id: 'a',
    name: 'Quinta',
    category: EarTrainingCategory.interval,
    semitones: 7,
    centsDeviation: 0,
    nextReviewDate: date,
  );

  test('retención y vencimiento consideran revisiones y tiempo', () {
    expect(item.retentionAt(date), 0.1);
    expect(item.isDue(date), isTrue);
    final reviewed = item.copyWith(
      lastReviewDate: date,
      stabilityDays: 2,
      nextReviewDate: date.add(const Duration(days: 1)),
      repetitions: 1,
    );
    expect(reviewed.retentionAt(date.subtract(const Duration(days: 1))), 1);
    expect(
      reviewed.retentionAt(date.add(const Duration(days: 2))),
      closeTo(0.367879, 0.00001),
    );
    expect(reviewed.isDue(date), isFalse);
    expect(reviewed.isDue(date.add(const Duration(days: 2))), isTrue);
    expect(EarTrainingItemEntity.fromJson(reviewed.toJson()), reviewed);
    expect(reviewed.toString(), contains('Quinta'));
  });

  test('recupera valores ausentes y categorías desconocidas', () {
    final restored = EarTrainingItemEntity.fromJson({
      'category': 'unknown',
      'nextReviewDate': 'invalid',
    });
    expect(restored.category, EarTrainingCategory.interval);
    expect(restored.lastReviewDate, isNull);
    expect(restored.easeFactor, 2.5);
    expect(restored, isNot(item));
  });
}
