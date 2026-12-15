import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/presentation/strobe_tuner_widget.dart';

void main() {
  testWidgets('shows the held note indicator only while confirmed', (
    tester,
  ) async {
    Widget tuner(bool held) => MaterialApp(
      home: Scaffold(
        body: StrobeTunerWidget(
          cents: 0,
          frequency: 440,
          noteName: 'La4',
          isRecording: true,
          isNoteHeld: held,
        ),
      ),
    );
    await tester.pumpWidget(tuner(false));
    expect(find.text('Nota estable'), findsNothing);
    await tester.pumpWidget(tuner(true));
    expect(find.text('Nota estable'), findsOneWidget);
    await tester.pumpWidget(tuner(false));
    expect(find.text('Nota estable'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
