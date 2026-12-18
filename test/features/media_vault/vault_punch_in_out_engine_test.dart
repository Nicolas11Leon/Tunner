import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/vault_punch_in_out_engine.dart';

void main() {
  test('VaultPunchInOutEngine splices take between A and B with crossfade', () {
    final original = Float64List.fromList(List<double>.filled(200, 0.0));
    final take = Float64List.fromList(List<double>.filled(100, 1.0));
    const engine = VaultPunchInOutEngine(crossfadeSamples: 10);

    final result = engine.applyPunch(
      original: original,
      punchTake: take,
      markerA: 50,
      markerB: 150,
    );

    expect(result[40], 0.0);
    expect(result[100], closeTo(1.0, 1e-6));
    expect(result[55], greaterThan(0.0));
    expect(result[55], lessThan(1.0));
    expect(result[160], 0.0);
  });
}
