import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/presentation/dj_beatgrid_editor.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

void main() {
  testWidgets(
    'editor applies draft to selected deck and cancellation discards it',
    (tester) async {
      final vm = DjConsoleViewModel();
      addTearDown(vm.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDjBeatGridEditor(context, vm, 'A'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      final initialBpm = vm.deckA.bpm;
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2× BPM'));
      await tester.pump();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(vm.deckA.bpm, initialBpm);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2× BPM'));
      await tester.pump();
      await tester.tap(find.text('+10 ms'));
      await tester.pump();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();
      expect(vm.deckA.bpm, initialBpm * 2);
      expect(vm.deckA.beatGridOffsetMs, 10);
    },
  );
}
