// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/main.dart';

void main() {
  testWidgets('App smoke test initializes FluteTunerApp', (WidgetTester tester) async {
    // Replica el mismo árbol de providers que `lib/main.dart` en `runApp`,
    // de forma determinista: Composition Root + TunerViewModel + StudioThemeController.
    final compositionRoot = StudioCompositionRoot.create();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<StudioCompositionRoot>.value(value: compositionRoot),
          ChangeNotifierProvider(
            create: (_) => compositionRoot.createTunerViewModel(seedDefaults: true),
          ),
          ChangeNotifierProvider.value(value: compositionRoot.themeController),
        ],
        child: FluteTunerApp(compositionRoot: compositionRoot),
      ),
    );

    expect(find.byType(FluteTunerApp), findsOneWidget);
  });
}
