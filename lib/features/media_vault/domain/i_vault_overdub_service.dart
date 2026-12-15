import 'dart:typed_data';

import 'vault_loopback_profile.dart';

/// Coordina una ruta de captura y reproducción para tomas de la Bóveda.
abstract interface class IVaultOverdubService {
  Future<VaultLoopbackProfile?> currentProfile();
  Future<VaultLoopbackProfile> calibrate();
  Future<void> startTake(
    Uint8List backingWav, {
    Duration countIn = Duration.zero,
  });
  Future<Uint8List> stopTake({int? maxDurationMs});
  Future<void> cancel();
}
