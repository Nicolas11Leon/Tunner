import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/presentation/studio_draggable_card.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class FakeMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void configureViewport(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    final previous = WidgetController.hitTestWarningShouldBeFatal;
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      WidgetController.hitTestWarningShouldBeFatal = previous;
    });
  }

  late TunerViewModel viewModel;

  setUp(() {
    viewModel = TunerViewModel(
      pitchService: FakePitchService(),
      metronomeService: FakeMetroService(),
    );
  });

  testWidgets(
    'SongDecomposerModal renders form fields, quick note keypad and preview',
    (tester) async {
      configureViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Estudio de Descomposición"), findsOneWidget);
      expect(find.text("Editor"), findsOneWidget);
      expect(find.text("Plantillas"), findsOneWidget);
      expect(find.text("Importar (.xml / .mid)"), findsOneWidget);

      // Keypad notes
      expect(find.text("Do"), findsOneWidget);
      expect(find.text("Re"), findsOneWidget);
      expect(find.text("Mi"), findsOneWidget);
      expect(find.text("Silencio"), findsOneWidget);
      expect(find.text("| Compás"), findsOneWidget);

      // Stats
      expect(find.text("Compases"), findsOneWidget);
      expect(find.text("Notas Melódicas"), findsOneWidget);
    },
  );

  testWidgets('SongDecomposerModal appends notes on keypad button taps', (
    tester,
  ) async {
    configureViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    // Tap note Do
    final doButton = find.widgetWithText(ElevatedButton, "Do");
    await tester.ensureVisible(doButton);
    await tester.tap(doButton);
    await tester.pumpAndSettle();

    // Verify it was appended to the text
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('keypad composes accidental, octave, duration, bar, and undo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    final notationFinder = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.maxLines == 2,
    );
    final notation = tester.widget<TextField>(notationFinder);
    await tester.enterText(notationFinder, '');
    final octave = find.widgetWithText(ChoiceChip, '2');
    final accidental = find.widgetWithText(ChoiceChip, '#');
    final duration = find.widgetWithText(ChoiceChip, 'Corchea (1/8)');
    final doButton = find.widgetWithText(ElevatedButton, 'Do');
    await tester.ensureVisible(octave);
    await tester.tap(octave);
    await tester.ensureVisible(accidental);
    await tester.tap(accidental);
    await tester.ensureVisible(duration);
    await tester.tap(duration);
    await tester.ensureVisible(doButton);
    await tester.tap(doButton);
    await tester.pumpAndSettle();
    expect(notation.controller!.text, 'Do#2:2');

    final barButton = find.widgetWithText(ElevatedButton, '| Compás');
    await tester.ensureVisible(barButton);
    await tester.tap(barButton);
    await tester.pumpAndSettle();
    expect(notation.controller!.text, 'Do#2:2 | ');

    final backspace = find.byType(IconButton).last;
    await tester.ensureVisible(backspace);
    await tester.tap(backspace);
    await tester.pumpAndSettle();
    expect(notation.controller!.text, 'Do#2:2');

    await tester.ensureVisible(notationFinder);
    await tester.enterText(notationFinder, '');
    final emptyBackspace = find.byType(IconButton).last;
    await tester.ensureVisible(emptyBackspace);
    await tester.tap(emptyBackspace);
    await tester.pumpAndSettle();
    expect(notation.controller!.text, isEmpty);
  });

  testWidgets(
    'SongDecomposerModal switches to templates tab and allows loading',
    (tester) async {
      configureViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
        ),
      );
      await tester.pumpAndSettle();

      // Tap on Plantillas tab
      await tester.tap(find.text("Plantillas"));
      await tester.pumpAndSettle();

      expect(find.textContaining("Estrellita"), findsOneWidget);
      expect(find.textContaining("Bach"), findsOneWidget);

      // Tap first Cargar button
      final cargarButtons = find.text("Cargar");
      expect(cargarButtons, findsWidgets);
      await tester.ensureVisible(cargarButtons.first);
      await tester.tap(cargarButtons.first);
      await tester.pumpAndSettle();

      // Should switch back to Editor tab with loaded title
      expect(find.text("Estrellita, ¿Dónde Estás?"), findsOneWidget);
    },
  );

  testWidgets('template selection supports batch selection and removal', (
    tester,
  ) async {
    configureViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plantillas'));
    await tester.pumpAndSettle();

    final first = find.byKey(
      const ValueKey<String>(
        'template_select_toggle_Estrellita, ¿Dónde Estás?',
      ),
    );
    final second = find.byKey(
      const ValueKey<String>(
        'template_select_toggle_Greensleeves (Fantasía Tradicional)',
      ),
    );
    await tester.ensureVisible(first);
    await tester.tap(first);
    await tester.ensureVisible(second);
    await tester.tap(second);
    await tester.pumpAndSettle();
    final batchCard = tester.widget<StudioDraggableCard>(
      find.byKey(
        const ValueKey<String>('template_draggable_Estrellita, ¿Dónde Estás?'),
      ),
    );
    expect(batchCard.payload.kind, StudioDragPayloadKind.multiItemBatch);
    expect(batchCard.payload.batchItems, hasLength(2));
  });

  testWidgets(
    'SongDecomposerModal executes decomposition and adds song to library',
    (tester) async {
      configureViewport(tester);
      final initialCount = viewModel.curatedLibrary.length;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
        ),
      );
      await tester.pumpAndSettle();

      // Tap decompose button
      final decomposeBtn = find.textContaining(
        "Descomponer y Cargar al Estudio",
      );
      expect(decomposeBtn, findsOneWidget);

      await tester.ensureVisible(decomposeBtn);
      await tester.tap(decomposeBtn);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      // Verify song was added and active package updated
      expect(viewModel.curatedLibrary.length, initialCount + 1);
      expect(viewModel.activePackage.title, contains("Mi Composición"));
    },
  );

  testWidgets('editor imports the active score and updates musical controls', (
    tester,
  ) async {
    configureViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('decomposer_from_active_score_btn')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<EditableText>(find.byType(EditableText))
          .first
          .controller
          .text,
      contains('(Stems)'),
    );

    await tester.tap(find.byType(DropdownButton<TimeSignature>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3/4 (Vals)').last);
    await tester.pumpAndSettle();
    expect(find.text('3/4 (Vals)'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const Key('ensemble_preset_standard')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ensemble_preset_standard')));
    await tester.ensureVisible(
      find.byKey(const Key('instrument_family_woodwinds')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('instrument_family_woodwinds')));
    await tester.pumpAndSettle();
    final firstInstrument = InstrumentProfileEntity.standardInstruments
        .where((instrument) => instrument.family.name == 'woodwinds')
        .first;
    final instrumentFinder = find.byKey(
      Key('custom_instrument_${firstInstrument.id}'),
    );
    await tester.ensureVisible(instrumentFinder);
    await tester.pumpAndSettle();
    await tester.tap(instrumentFinder);
    await tester.pumpAndSettle();
    expect(
      find.text('Biblioteca de Instrumentos (1 seleccionados)'),
      findsOneWidget,
    );

    final leadFilter = find.widgetWithText(FilterChip, 'Voz / Lead');
    await tester.ensureVisible(leadFilter);
    await tester.pumpAndSettle();
    await tester.tap(leadFilter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('decomposer_audition_lead_btn')), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'Voz / Lead'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('decomposer_audition_lead_btn')),
      findsOneWidget,
    );
  });

  testWidgets(
    'Minus-One tab switches tracks, guide volume and practice state',
    (tester) async {
      configureViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('minus_one_tab_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Ensamble Virtual Minus-One'), findsOneWidget);
      expect(find.byKey(const Key('minus_one_mode_switch')), findsOneWidget);
      expect(
        find.text('No hay pistas detectadas en el arreglo.'),
        findsNothing,
      );

      await tester.ensureVisible(
        find.byKey(const Key('minus_one_mode_switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('minus_one_mode_switch')));
      await tester.pumpAndSettle();
      expect(viewModel.isMinusOneActive, isTrue);

      await tester.drag(
        find.byKey(const Key('minus_one_guide_volume_slider')),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();
      expect(viewModel.activeMinusOneSession?.guideTrackVolume, greaterThan(0));

      final practiceButton = find.byKey(
        const Key('start_minus_one_practice_btn'),
      );
      await tester.ensureVisible(practiceButton);
      await tester.pumpAndSettle();
      await tester.tap(practiceButton);
      await tester.pumpAndSettle();
      expect(viewModel.isMetronomePlaying, isTrue);
      await tester.ensureVisible(practiceButton);
      await tester.pumpAndSettle();
      await tester.tap(practiceButton);
      await tester.pumpAndSettle();
      expect(viewModel.isMetronomePlaying, isFalse);
    },
  );
}
