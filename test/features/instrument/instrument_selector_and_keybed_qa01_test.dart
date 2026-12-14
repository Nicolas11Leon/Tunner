import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/instrument/domain/universal_instrument_definition.dart';
import 'package:tunner/features/instrument/presentation/instrument_selector_modal.dart';
import 'package:tunner/features/instrument/presentation/keybed_tactile_widget.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('instrument selector marks and applies a selected instrument', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final viewModel = TunerViewModel();
    addTearDown(viewModel.dispose);
    final selected = InstrumentProfileEntity.piccolo;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => InstrumentSelectorModal.show(context, viewModel),
              child: const Text('Abrir instrumentos'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir instrumentos'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('instrument_selector_modal')), findsOneWidget);
    expect(
      find.byKey(Key('instrument_option_${viewModel.activeInstrument.id}')),
      findsOneWidget,
    );

    final option = find.byKey(Key('instrument_option_${selected.id}'));
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(viewModel.activeInstrument.id, selected.id);
    expect(find.byKey(const Key('instrument_selector_modal')), findsNothing);
  });

  testWidgets('keybed reports white and black key frequencies', (tester) async {
    final frequencies = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 700,
            height: 220,
            child: KeybedTactileWidget(
              instrument: UniversalInstrumentDefinition.classicalGuitar,
              onNoteTriggered: frequencies.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('TECLADO DE CONCIERTO (C4 - B5)'), findsOneWidget);
    final keys = find.byType(InkWell);
    expect(keys, findsWidgets);

    await tester.tap(keys.at(0));
    await tester.pump();
    expect(frequencies.single, closeTo(261.6256, 0.01));

    await tester.tap(keys.at(14));
    await tester.pump();
    expect(frequencies.last, closeTo(277.1826, 0.01));
  });
}
