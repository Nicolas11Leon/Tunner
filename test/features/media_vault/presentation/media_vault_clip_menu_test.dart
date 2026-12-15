import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_clip_menu.dart';

void main() {
  const clip = TimelineClipEntity(
    clipId: 'clip',
    assetId: 'asset',
    label: 'Audio',
    assetKind: MediaAssetKind.audioTrack,
    startMs: 100,
    durationMs: 1000,
    fades: ClipFadeEnvelope(fadeInMs: 20, fadeOutMs: 30),
  );
  Future<void> showMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Editar clip'));
    await tester.pumpAndSettle();
  }

  testWidgets('split is available only inside the clip and remove dispatches', (
    tester,
  ) async {
    var splits = 0;
    var removes = 0;
    Widget menu(int position) => MaterialApp(
      home: Scaffold(
        body: MediaVaultClipMenu(
          clip: clip,
          playheadMs: position,
          onSplit: () => splits++,
          onRemove: () => removes++,
          onFades: (_) {},
        ),
      ),
    );
    await tester.pumpWidget(menu(100));
    await showMenu(tester);
    await tester.tap(find.text('Cortar en el cabezal'));
    await tester.pumpAndSettle();
    expect(splits, 0);
    await tester.tap(find.text('Eliminar clip'));
    await tester.pumpAndSettle();
    expect(removes, 1);
    await tester.pumpWidget(menu(500));
    await showMenu(tester);
    await tester.tap(find.text('Cortar en el cabezal'));
    await tester.pumpAndSettle();
    expect(splits, 1);
  });
  testWidgets('fade editor clamps durations and preserves chosen curves', (
    tester,
  ) async {
    ClipFadeEnvelope? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaVaultClipMenu(
            clip: clip,
            playheadMs: 500,
            onSplit: () {},
            onRemove: () {},
            onFades: (value) => result = value,
          ),
        ),
      ),
    );
    await showMenu(tester);
    await tester.tap(find.text('Editar fundidos'));
    await tester.pumpAndSettle();
    expect(find.text('20'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.enterText(find.byType(TextField).last, '-5');
    await tester.tap(find.byType(DropdownButton<ClipFadeCurve>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exponencial').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(result!.fadeInMs, 1000);
    expect(result!.fadeOutMs, 0);
    expect(result!.inCurve, ClipFadeCurve.exponential);
  });
  testWidgets('cancel does not publish fades', (tester) async {
    var published = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaVaultClipMenu(
            clip: clip,
            playheadMs: 1100,
            onSplit: () {},
            onRemove: () {},
            onFades: (_) => published = true,
          ),
        ),
      ),
    );
    await showMenu(tester);
    await tester.tap(find.text('Editar fundidos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(published, isFalse);
  });
}
