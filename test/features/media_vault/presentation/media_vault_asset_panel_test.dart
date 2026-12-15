import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_asset_panel.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_workspace_modal.dart';

void main() {
  testWidgets('el listado responde a filtros y evita cambios de zoom', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final vm = MediaVaultViewModel();
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      MaterialApp(home: MediaVaultWorkspaceModal(viewModel: vm)),
    );
    await tester.pumpAndSettle();
    final panel = find.byType(MediaVaultAssetPanel);
    final original = tester.widget(panel);
    vm.setZoom(100);
    await tester.pump();
    expect(tester.widget(panel), same(original));
    vm.setKindFilter(MediaAssetKind.sheetMusic);
    await tester.pump();
    expect(tester.widget(panel), isNot(same(original)));
  });
}
