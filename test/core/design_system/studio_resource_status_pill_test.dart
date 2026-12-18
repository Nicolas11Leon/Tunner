import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/studio_resource_status_pill.dart';

void main() {
  testWidgets('StudioResourceStatusPill displays CPU, RAM, and Latency', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StudioResourceStatusPill(
            snapshot: StudioResourceSnapshot(
              audioCpuPercent: 14.0,
              ramMegabytes: 248,
              latencyMs: 5.3,
            ),
          ),
        ),
      ),
    );
    expect(find.text('CPU 14%'), findsOneWidget);
    expect(find.text('RAM 248MB'), findsOneWidget);
    expect(find.text('5.3 ms'), findsOneWidget);
  });
}
