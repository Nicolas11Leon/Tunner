import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/data/studio_theme_catalog_service.dart';
import 'package:tunner/core/design_system/domain/studio_theme_skin_entity.dart';
import 'package:tunner/core/design_system/molecules/studio_theme_manager_modal.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StudioThemeController controller;
  late StudioThemeCatalogService catalog;
  String? clipboardText;

  setUp(() {
    controller = StudioThemeController();
    catalog = StudioThemeCatalogService.isolated(controller: controller);
    clipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    catalog.dispose();
    controller.dispose();
  });

  Widget app(Widget child) => StudioThemeScope(
    controller: controller,
    child: MaterialApp(home: Scaffold(body: child)),
  );

  Future<void> openModal(WidgetTester tester) async {
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () =>
                StudioThemeManagerModal.show(context, catalogService: catalog),
            child: const Text('Abrir temas'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir temas'));
    await tester.pumpAndSettle();
  }

  testWidgets('renders catalog and applies a different skin', (tester) async {
    await openModal(tester);
    expect(find.text('CATÁLOGO DE ESTÉTICAS (.TNTHEME)'), findsOneWidget);
    expect(find.text('Obsidian Pro DAW'), findsOneWidget);
    expect(find.text('Neve 88RS Vintage Console'), findsOneWidget);
    expect(
      catalog.activeSkin.id,
      StudioThemeSkinEntity.studioOledMonochrome.id,
    );

    await tester.tap(find.text('Neve 88RS Vintage Console'));
    await tester.pumpAndSettle();
    expect(catalog.activeSkin.id, StudioThemeSkinEntity.neve88rs.id);
    expect(controller.tokens.accentPrimary, const Color(0xFFFFAB00));
    expect(find.text('ACTIVA'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('CATÁLOGO DE ESTÉTICAS (.TNTHEME)'), findsNothing);
  });

  testWidgets('exports the active theme to clipboard and reports success', (
    tester,
  ) async {
    await openModal(tester);
    await tester.tap(find.byKey(const Key('btn_export_theme')));
    await tester.pumpAndSettle();

    expect(clipboardText, isNotNull);
    final exported = jsonDecode(clipboardText!) as Map<String, dynamic>;
    expect(exported['format'], 'tunner_theme_package');
    expect(exported['id'], StudioThemeSkinEntity.studioOledMonochrome.id);
    expect(find.textContaining('copiada al portapapeles'), findsOneWidget);
  });

  testWidgets('imports a valid custom skin and applies it', (tester) async {
    await openModal(tester);
    await tester.tap(find.byKey(const Key('btn_import_theme')));
    await tester.pumpAndSettle();
    expect(find.text('IMPORTAR ESTÉTICA (.TNTHEME)'), findsOneWidget);

    final json = StudioThemeSkinEntity.neve88rs.toJson()
      ..['id'] = 'skin_importada_qa01'
      ..['name'] = 'Skin Importada QA-01';
    await tester.enterText(find.byType(TextField), jsonEncode(json));
    await tester.tap(find.text('Importar'));
    await tester.pumpAndSettle();

    expect(catalog.activeSkin.id, 'skin_importada_qa01');
    expect(catalog.activeSkin.name, 'Skin Importada QA-01');
    expect(catalog.availableSkins, hasLength(7));
    await tester.scrollUntilVisible(
      find.text('Skin Importada QA-01'),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Skin Importada QA-01'), findsOneWidget);
    expect(find.textContaining('importada y aplicada'), findsOneWidget);
  });

  testWidgets('invalid import reports the error and leaves dialog open', (
    tester,
  ) async {
    await openModal(tester);
    await tester.tap(find.byKey(const Key('btn_import_theme')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '{mal json');
    await tester.tap(find.text('Importar'));
    await tester.pumpAndSettle();

    expect(find.text('IMPORTAR ESTÉTICA (.TNTHEME)'), findsOneWidget);
    expect(find.textContaining('Error al importar tema:'), findsOneWidget);
    expect(catalog.availableSkins, hasLength(6));
  });

  testWidgets('empty import input keeps dialog open without mutation', (
    tester,
  ) async {
    await openModal(tester);
    await tester.tap(find.byKey(const Key('btn_import_theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importar'));
    await tester.pumpAndSettle();

    expect(find.text('IMPORTAR ESTÉTICA (.TNTHEME)'), findsOneWidget);
    expect(catalog.availableSkins, hasLength(6));
  });
}
