// Arranque completo de la aplicación Tunner.
//
// Reproduce el mismo árbol de providers que `lib/main.dart`:
//   StudioCompositionRoot + TunnerViewModel + StudioThemeController.
//
// Ejecución (requiere un device/desktop con gráficos; no corre sin device):
//   flutter test integration_test -d linux
// Para este archivo en concreto:
//   flutter test integration_test/app_boot_integration_test.dart -d linux
//
// En CI de escritorio también puede usarse:
//   flutter test integration_test -d linux --no-version-check

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'arranque completo de TunnerApp con CompositionRoot, ViewModel y ThemeController',
    (WidgetTester tester) async {
      final tempWorkspace = Directory.systemTemp.createTempSync(
        'tunner_app_boot_it_',
      );
      addTearDown(() {
        if (tempWorkspace.existsSync()) {
          tempWorkspace.deleteSync(recursive: true);
        }
      });

      final compositionRoot = StudioCompositionRoot.create(
        workspaceRootOverride: tempWorkspace,
        disablePlatformPlugins: true,
      );
      addTearDown(compositionRoot.dispose);

      final viewModel = compositionRoot.createTunerViewModel(
        seedDefaults: true,
      );
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<StudioCompositionRoot>.value(value: compositionRoot),
            ChangeNotifierProvider<TunerViewModel>.value(value: viewModel),
            ChangeNotifierProvider<StudioThemeController>.value(
              value: compositionRoot.themeController,
            ),
          ],
          child: TunnerApp(compositionRoot: compositionRoot),
        ),
      );

      // Primer frame: debe resolver el árbol sin excepciones y montar el shell.
      await tester.pump();

      expect(find.byType(TunnerApp), findsOneWidget);
      expect(find.byType(MaterialApp), findsOneWidget);
    },
  );
}
