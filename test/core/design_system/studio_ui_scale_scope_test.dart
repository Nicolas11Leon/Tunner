import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/studio_ui_scale_scope.dart';

void main() {
  test('StudioUiScaleConfig clamps to 80%-150%', () {
    expect(StudioUiScaleConfig.clampScale(0.4), 0.80);
    expect(StudioUiScaleConfig.clampScale(2.5), 1.50);
    expect(StudioUiScaleConfig.clampScale(1.25), 1.25);
  });

  testWidgets('StudioUiScaleScope propagates textScaler', (tester) async {
    double? captured;
    await tester.pumpWidget(
      MaterialApp(
        home: StudioUiScaleScope(
          scale: 1.25,
          child: Builder(
            builder: (ctx) {
              captured = MediaQuery.textScalerOf(ctx).scale(10.0);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(captured, closeTo(12.5, 1e-4));
  });
}
