import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/customization/presentation/theme_customization_modal.dart';
import 'package:tunner/features/customization/presentation/theme_editor_dialog.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';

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

  late TunerViewModel viewModel;

  setUp(() {
    viewModel = TunerViewModel(
      pitchService: FakePitchService(),
      metronomeService: FakeMetroService(),
    );
  });

  testWidgets(
    'ThemeCustomizationModal renders presets and allows palette selection',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ThemeCustomizationModal(viewModel: viewModel)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("PERSONALIZACIÓN DE ESTUDIO"), findsOneWidget);
      expect(find.text("Crear Tema"), findsOneWidget);
      expect(find.text("Obsidian Studio"), findsOneWidget);

      // Scroll hasta encontrar Nordic Frost si no está en viewport inmediato
      final targetFinder = find.text("Nordic Frost (Light)");
      await tester.scrollUntilVisible(
        targetFinder,
        120.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(targetFinder, findsOneWidget);

      // Seleccionar Nordic Frost
      await tester.tap(targetFinder);
      await tester.pumpAndSettle();

      expect(viewModel.currentPalette.id, 'nordic_frost');
      expect(viewModel.currentPalette.brightness, Brightness.light);
    },
  );

  testWidgets(
    'ThemeEditorDialog allows customizing name, base, accents and saves custom palette',
    (tester) async {
      TunnerThemePalette? savedPalette;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  unawaited(
                    ThemeEditorDialog.show(
                      context: ctx,
                      onSave: (p) => savedPalette = p,
                    ),
                  );
                },
                child: const Text("Abrir Editor"),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text("Abrir Editor"));
      await tester.pumpAndSettle();

      expect(find.text("CREAR ESTÉTICA"), findsOneWidget);
      expect(find.text("Nombre del Tema"), findsOneWidget);
      expect(find.text("Previsualización en Vivo"), findsOneWidget);

      // Escribir un nuevo nombre
      await tester.enterText(find.byType(TextField), "Mi Conservatorio Mágico");
      await tester.pumpAndSettle();

      // Guardar
      await tester.tap(find.text("Guardar y Aplicar"));
      await tester.pumpAndSettle();

      expect(savedPalette, isNotNull);
      expect(savedPalette!.displayName, "Mi Conservatorio Mágico");
      expect(savedPalette!.isCustom, isTrue);
    },
  );

  testWidgets('theme modal exports the active palette as formatted JSON', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ThemeCustomizationModal(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Exportar Tema Activo (JSON)'));
    await tester.pumpAndSettle();

    final jsonText = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(jsonDecode(jsonText.data!), isA<Map<String, dynamic>>());
    expect(find.text('Exportar Tema (JSON)'), findsOneWidget);
    expect(find.text('Copiar al Portapapeles'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('Exportar Tema (JSON)'), findsNothing);
  });

  testWidgets('theme modal handles invalid and valid JSON imports', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ThemeCustomizationModal(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Importar Tema (JSON)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '{invalid json');
    await tester.tap(find.text('Importar y Aplicar'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('formato JSON proporcionado no es válido'),
      findsOneWidget,
    );

    final importedPalette = TunnerThemePalette.createCustom(
      name: 'Paleta Importada QA',
      baseStyle: 'oled',
      primaryAccent: const Color(0xFF39D9FF),
      customId: 'qa_imported_palette',
    );
    await tester.tap(find.byTooltip('Importar Tema (JSON)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      jsonEncode(importedPalette.toJson()),
    );
    await tester.tap(find.text('Importar y Aplicar'));
    await tester.pump();

    expect(viewModel.currentPalette.id, importedPalette.id);
    expect(
      viewModel.availablePalettes.any(
        (palette) => palette.id == importedPalette.id,
      ),
      isTrue,
    );
  });

  testWidgets('custom palette edit, delete and meter selection are wired', (
    tester,
  ) async {
    final customPalette = TunnerThemePalette.createCustom(
      name: 'Tema Editable QA',
      baseStyle: 'light',
      primaryAccent: const Color(0xFF1565C0),
      customId: 'qa_editable_palette',
    );
    viewModel.addCustomPalette(customPalette);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ThemeCustomizationModal(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Tema Editable QA'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byTooltip('Editar Tema').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Tema Editado QA');
    await tester.tap(find.text('Guardar y Aplicar'));
    await tester.pumpAndSettle();
    expect(viewModel.currentPalette.displayName, 'Tema Editado QA');

    await tester.tap(find.byTooltip('Eliminar Tema').first);
    await tester.pumpAndSettle();
    expect(
      viewModel.availablePalettes.any(
        (palette) => palette.id == customPalette.id,
      ),
      isFalse,
    );

    await tester.ensureVisible(find.widgetWithText(ActionChip, '3/4'));
    await tester.tap(find.widgetWithText(ActionChip, '3/4'));
    await tester.pumpAndSettle();
    expect(viewModel.currentMeasureTimeSignature.toString(), '3/4');
  });

  testWidgets(
    'Export palette keeps dialog open and reports error if clipboard copy fails (TF-CU01)',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              throw PlatformException(code: 'DENIED', message: 'denied');
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final viewModel = TunerViewModel(
        pitchService: FakePitchService(),
        metronomeService: FakeMetroService(),
      );
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ThemeCustomizationModal(viewModel: viewModel)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Exportar Tema Activo (JSON)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Copiar al Portapapeles'));
      await tester.pumpAndSettle();

      expect(find.text('Copiar al Portapapeles'), findsOneWidget);
      expect(
        find.textContaining('No se pudo copiar al portapapeles'),
        findsOneWidget,
      );
    },
  );
}
