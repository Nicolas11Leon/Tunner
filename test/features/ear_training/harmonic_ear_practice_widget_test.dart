import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/ear_training/presentation/harmonic_ear_practice.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _AudioSpy implements TunerViewModel {
  final frequencies = <double>[];
  int stops = 0;

  @override
  Future<void> startReferencePitchTone(double frequencyHz) async {
    frequencies.add(frequencyHz);
  }

  @override
  Future<void> stopReferenceTone() async {
    stops++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('plays the arpeggio to completion and cancels on disposal', (
    tester,
  ) async {
    final audio = _AudioSpy();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HarmonicEarPractice(viewModel: audio)),
      ),
    );
    expect(find.text('Entrenamiento armónico'), findsOneWidget);
    await tester.tap(find.text('Escuchar arpegio'));
    await tester.pump();
    expect(find.text('Repetir estímulo'), findsOneWidget);
    expect(audio.frequencies, hasLength(1));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 360));
    }
    expect(audio.frequencies, hasLength(3));
    expect(find.text('Escuchar arpegio'), findsOneWidget);
    await tester.tap(find.text('Escuchar arpegio'));
    await tester.pump();
    final count = audio.frequencies.length;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(audio.frequencies, hasLength(count));
    expect(audio.stops, greaterThanOrEqualTo(4));
  });

  testWidgets('changes exercise, answers and advances', (tester) async {
    final audio = _AudioSpy();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HarmonicEarPractice(viewModel: audio)),
      ),
    );
    await tester.tap(find.text('Tríadas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Séptimas').last);
    await tester.pumpAndSettle();
    expect(find.text('Séptimas'), findsOneWidget);
    final answers = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextButton),
    );
    await tester.tap(answers.at(1));
    await tester.pump();
    expect(find.text('Correcto'), findsOneWidget);
    await tester.tap(find.text('Siguiente'));
    await tester.pump();
    expect(find.text('Correcto'), findsNothing);
    await tester.tap(find.text('Séptimas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progresiones').last);
    await tester.pumpAndSettle();
    await tester.tap(answers.at(2));
    await tester.pump();
    expect(find.textContaining('Respuesta:'), findsOneWidget);
  });
}
