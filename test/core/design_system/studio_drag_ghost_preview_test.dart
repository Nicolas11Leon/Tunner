import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/studio_drag_ghost_preview.dart';

void main() {
  testWidgets('StudioDragGhostPreview renders title, BPM, and mini waveform', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StudioDragGhostPreview(
            info: DragGhostPayloadInfo(
              title: 'Midnight Groove',
              bpm: 124.0,
              waveformPeaks: [0.2, 0.8, 0.5, 0.9, 0.3],
              isCompatibleTarget: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Midnight Groove'), findsOneWidget);
    expect(find.text('124 BPM'), findsOneWidget);
  });
}
