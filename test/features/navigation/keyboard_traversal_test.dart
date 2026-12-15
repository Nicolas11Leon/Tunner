import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/atoms/studio_adjustable_focus.dart';
import 'package:tunner/features/navigation/presentation/widgets/lazy_indexed_stack.dart';

void main() {
  testWidgets('Tab, arrows, Home, End and Shift Tab adjust a control', (
    tester,
  ) async {
    final first = FocusNode();
    addTearDown(first.dispose);
    var value = 0.5;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                TextButton(
                  focusNode: first,
                  onPressed: () {},
                  child: const Text('First'),
                ),
                StudioAdjustableFocus(
                  label: 'Gain',
                  value: value,
                  onChanged: (v) => setState(() => value = v),
                  child: const Text('Gain control'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    first.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(value, closeTo(0.51, 0.0001));
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(value, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(value, 0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(first.hasFocus, isTrue);
  });

  testWidgets('visited hidden workspaces cannot receive focus', (tester) async {
    final hidden = FocusNode();
    final visible = FocusNode();
    addTearDown(hidden.dispose);
    addTearDown(visible.dispose);
    Widget app(int index) => MaterialApp(
      home: Scaffold(
        body: LazyIndexedStack(
          index: index,
          children: [
            TextButton(
              focusNode: hidden,
              onPressed: () {},
              child: const Text('A'),
            ),
            TextButton(
              focusNode: visible,
              onPressed: () {},
              child: const Text('B'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(app(0));
    hidden.requestFocus();
    await tester.pump();
    await tester.pumpWidget(app(1));
    visible.requestFocus();
    await tester.pump();
    hidden.requestFocus();
    await tester.pump();
    expect(visible.hasFocus, isTrue);
    expect(hidden.hasFocus, isFalse);
  });

  testWidgets('directional traversal follows visible controls', (tester) async {
    final left = FocusNode();
    final right = FocusNode();
    addTearDown(left.dispose);
    addTearDown(right.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LazyIndexedStack(
            index: 0,
            children: [
              Row(
                children: [
                  TextButton(
                    focusNode: left,
                    onPressed: () {},
                    child: const Text('Left'),
                  ),
                  TextButton(
                    focusNode: right,
                    onPressed: () {},
                    child: const Text('Right'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    left.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(right.hasFocus, isTrue);
  });
}
