import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/presentation/vault_ab_mix_comparator.dart';

void main() {
  test('AbMixLoudnessMatcher equalizes Mix B loudness to Mix A', () {
    final db = AbMixLoudnessMatcher.compensationDb(
      mixALufs: -14.0,
      mixBLufs: -11.0,
      activeSlot: AbMixSlot.mixB,
    );
    expect(db, closeTo(-3.0, 1e-6));
  });

  testWidgets('VaultAbMixComparator toggles between A and B', (tester) async {
    AbMixSlot? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VaultAbMixComparator(
            activeSlot: AbMixSlot.mixA,
            mixALabel: 'Master 1',
            mixBLabel: 'Master 2',
            mixALufs: -14.0,
            mixBLufs: -12.0,
            onSelectSlot: (s) => selected = s,
          ),
        ),
      ),
    );

    await tester.tap(find.text('B: Master 2'));
    expect(selected, AbMixSlot.mixB);
  });
}
