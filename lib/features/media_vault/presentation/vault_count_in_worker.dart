import 'dart:isolate';
import 'dart:typed_data';

import '../domain/vault_count_in.dart';

/// Prepara el conteo fuera del hilo de interfaz.
Future<({Uint8List wav, Duration duration})> prepareVaultCountIn({
  required Uint8List backing,
  required double bpm,
  required int numerator,
  required int denominator,
  required int bars,
}) => Isolate.run(
  () => VaultCountIn.prepare(
    backing: backing,
    bpm: bpm,
    numerator: numerator,
    denominator: denominator,
    bars: bars,
  ),
);
