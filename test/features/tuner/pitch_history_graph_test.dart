import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/presentation/widgets/pitch_history_graph.dart';

void main() {
  testWidgets('adjusts the time window and clears the graph', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PitchHistoryGraph(
            note: 'La4',
            frequency: 440,
            cents: 0.5,
            isListening: false,
          ),
        ),
      ),
    );
    expect(find.text('Ventana: 5 s'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(find.text('Ventana: 5 s'), findsNothing);
    await tester.tap(find.byTooltip('Limpiar historial'));
    await tester.pump();
    expect(
      find.bySemanticsLabel('Historial de desviación tonal en cents'),
      findsOneWidget,
    );
  });
}
