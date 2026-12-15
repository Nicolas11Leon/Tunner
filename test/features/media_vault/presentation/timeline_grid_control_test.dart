import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/timeline_grid_control.dart';

void main() {
  testWidgets('selects grid mode and meter', (tester) async {
    TimelineGridMode? mode;
    (int, int)? meter;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimelineGridControl(
            timeline: TimelineProjectEntity.defaultWorkspace(),
            onModeChanged: (value) => mode = value,
            onMeterChanged: (n, d) => meter = (n, d),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Rejilla: Negra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compás'));
    await tester.pumpAndSettle();
    expect(mode, TimelineGridMode.bar);
    await tester.tap(find.text('4/4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6/8'));
    await tester.pumpAndSettle();
    expect(meter, (6, 8));
  });
}
