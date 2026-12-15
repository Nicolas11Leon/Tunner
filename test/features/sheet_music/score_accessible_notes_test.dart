import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/sheet_music/presentation/score_accessible_notes.dart';

void main() {
  testWidgets('score announces notes and navigates within the measure', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ScoreAccessibleNotes(
              notes: const [
                HierarchicalNote(
                  startTick: 0,
                  durationTicks: 480,
                  noteName: 'Do4',
                ),
                HierarchicalNote(
                  startTick: 480,
                  durationTicks: 240,
                  noteName: '',
                  isRest: true,
                ),
              ],
              measureIndex: 2,
              ticksPerQuarter: 480,
              selectedIndex: selected,
              onSelect: (index) => setState(() => selected = index),
              child: const SizedBox(width: 200, height: 100),
            ),
          ),
        ),
      ),
    );
    final finder = find.bySemanticsLabel('Partitura, compás 3');
    expect(finder, findsOneWidget);
    var node = tester.getSemantics(finder);
    expect(node.value, contains('Do4'));
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        viewId: tester.view.viewId,
        nodeId: node.id,
        type: SemanticsAction.increase,
      ),
    );
    await tester.pump();
    expect(selected, 1);
    node = tester.getSemantics(finder);
    expect(node.value, contains('Silencio'));
    expect(
      node.getSemanticsData().hasAction(SemanticsAction.increase),
      isFalse,
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        viewId: tester.view.viewId,
        nodeId: node.id,
        type: SemanticsAction.decrease,
      ),
    );
    await tester.pump();
    expect(selected, 0);
    semantics.dispose();
  });

  testWidgets('empty score announces absence of notes', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScoreAccessibleNotes(
            notes: const [],
            measureIndex: 0,
            ticksPerQuarter: 480,
            selectedIndex: null,
            onSelect: (_) {},
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Partitura, compás 1')).value,
      'Sin notas',
    );
    semantics.dispose();
  });
}
