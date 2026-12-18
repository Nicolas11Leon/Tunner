import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/domain/studio_layout_proportions.dart';

void main() {
  test('StudioLayoutProportions clamps fractions and serializes cleanly', () {
    const raw = StudioLayoutProportions(
      explorerFraction: 0.9,
      inspectorFraction: 0.01,
      masterConsoleFraction: 0.30,
    );
    final clamped = raw.clamped();
    expect(clamped.explorerFraction, 0.40);
    expect(clamped.inspectorFraction, 0.12);
    expect(clamped.centerCanvasFraction, closeTo(0.48, 1e-6));

    final restored = StudioLayoutProportions.fromJsonString(
      clamped.toJsonString(),
    );
    expect(restored.masterConsoleFraction, closeTo(0.30, 1e-6));
  });
}
