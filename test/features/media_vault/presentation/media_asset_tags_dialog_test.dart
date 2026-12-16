import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/presentation/media_asset_tags_dialog.dart';

void main() {
  testWidgets('validates tags and returns only confirmed changes', (
    tester,
  ) async {
    List<String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<List<String>>(
                  context: context,
                  builder: (_) =>
                      const MediaAssetTagsDialog(initialTags: ['Jazz']),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'x' * 33);
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.textContaining('Máximo 16'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Jazz, jazz, Piano');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(result, ['Jazz', 'Piano']);
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}
