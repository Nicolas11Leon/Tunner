import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/i_vault_overdub_service.dart';
import 'package:tunner/features/media_vault/domain/vault_loopback_profile.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_overdub_controls.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

class _Overdub implements IVaultOverdubService {
  int calibrations = 0;
  int starts = 0;
  int cancels = 0;

  @override
  Future<VaultLoopbackProfile?> currentProfile() async =>
      const VaultLoopbackProfile(0, 1);

  @override
  Future<VaultLoopbackProfile> calibrate() async {
    calibrations++;
    return const VaultLoopbackProfile(32, 0.98);
  }

  @override
  Future<void> startTake(
    Uint8List backingWav, {
    Duration countIn = Duration.zero,
  }) async {
    starts++;
  }

  @override
  Future<Uint8List> stopTake({int? maxDurationMs}) async => Uint8List(0);

  @override
  Future<void> cancel() async {
    cancels++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('hides controls without an overdub service', (tester) async {
    final vm = MediaVaultViewModel();
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MediaVaultOverdubControls(viewModel: vm)),
      ),
    );
    expect(find.text('Calibrar retorno'), findsNothing);
    expect(find.text('Grabar toma'), findsNothing);
  });

  testWidgets('supports count-in choice and confirmed loopback calibration', (
    tester,
  ) async {
    final service = _Overdub();
    final vm = MediaVaultViewModel(overdubService: service);
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MediaVaultOverdubControls(viewModel: vm)),
      ),
    );

    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sin conteo').last);
    await tester.pumpAndSettle();
    expect(vm.overdubCountInBars, 0);

    await tester.tap(find.text('Calibrar retorno'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(service.calibrations, 0);

    await tester.tap(find.text('Calibrar retorno'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medir retorno'));
    await tester.pumpAndSettle();
    expect(service.calibrations, 1);
    expect(vm.statusMessage, contains('32 muestras'));

    await tester.tap(find.text('Grabar toma'));
    await tester.pumpAndSettle();
    expect(service.starts, 0);
    expect(vm.statusMessage, contains('acompañamiento audible'));
  });

}
