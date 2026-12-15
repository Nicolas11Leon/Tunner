import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/instrument_tuning_catalog.dart';
import 'package:tunner/features/tuner/presentation/modals/instrument_tuning_dialog.dart';

void main() {
  test('guitar alternatives contain the expected concert pitches', () {
    final tunings = InstrumentTuningCatalog.forProfile('guitar');
    expect(
      tunings.map((t) => t.name),
      containsAll(['Drop D', 'DADGAD', 'Open G']),
    );
    expect(tunings[1].midiNotes, [38, 45, 50, 55, 59, 64]);
    expect(tunings[2].midiNotes, [38, 45, 50, 55, 57, 62]);
    expect(tunings[3].midiNotes, [38, 43, 50, 55, 59, 62]);
    expect(tunings[4].midiNotes.length, 7);
    expect(tunings[5].midiNotes.length, 8);
    expect(InstrumentTuning.frequency(69, 442), 442);
    expect(InstrumentTuning.noteName(30), 'F#1');
  });

  test('orchestral and reentrant strings retain physical order', () {
    expect(InstrumentTuningCatalog.forProfile('violin').single.midiNotes, [
      55,
      62,
      69,
      76,
    ]);
    expect(InstrumentTuningCatalog.forProfile('viola').single.midiNotes, [
      48,
      55,
      62,
      69,
    ]);
    expect(InstrumentTuningCatalog.forProfile('cello').single.midiNotes, [
      36,
      43,
      50,
      57,
    ]);
    expect(InstrumentTuningCatalog.forProfile('ukulele').first.midiNotes, [
      67,
      60,
      64,
      69,
    ]);
    expect(InstrumentTuningCatalog.forProfile('electric_bass').length, 4);
    expect(InstrumentTuningCatalog.forProfile('flute'), isEmpty);
  });

  testWidgets('selecting a tuning plays its string and closes cleanly', (
    tester,
  ) async {
    int? played;
    var stopped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => InstrumentTuningDialog.show(
              context,
              profileId: 'guitar',
              instrumentName: 'Guitarra',
              referencePitch: 442,
              onPlay: (note) async {
                played = note;
              },
              onStop: () async {
                stopped = true;
              },
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DADGAD').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('D2'));
    expect(played, 38);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(stopped, isTrue);
  });
}
