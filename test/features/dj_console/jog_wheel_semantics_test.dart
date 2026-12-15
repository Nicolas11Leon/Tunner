import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/presentation/vector_jog_wheel.dart';

void main() {
  testWidgets('jog wheel exposes playback and scratch actions', (tester) async {
    final semantics = tester.ensureSemantics();
    double delta = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: VectorJogWheel(
              deckLabel: 'A',
              accentColor: Colors.blue,
              isPlaying: true,
              rotationAngle: 0,
              onScratch: (value) => delta = value,
            ),
          ),
        ),
      ),
    );
    final node = tester.getSemantics(
      find.bySemanticsLabel('Rueda del deck A, reproduciendo'),
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        viewId: tester.view.viewId,
        nodeId: node.id,
        type: SemanticsAction.increase,
      ),
    );
    expect(delta, greaterThan(0));
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        viewId: tester.view.viewId,
        nodeId: node.id,
        type: SemanticsAction.decrease,
      ),
    );
    expect(delta, lessThan(0));
    semantics.dispose();
  });
}
