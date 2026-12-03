import 'dart:typed_data';

import '../../../core/audio/domain/audio_device_matrix_entity.dart';
import '../../../core/music_domain/song_package_entity.dart';
import '../../../core/packaging/domain/i_tunner_package_codec.dart';
import '../../../core/packaging/domain/tunner_project_manifest_entity.dart';
import '../../../core/packaging/domain/tunner_project_package_entity.dart';
import '../../audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';

/// Helper puro de dominio para transferir (exportar e importar) proyectos `.tunner`.
///
/// Aísla la construcción del agregado inmutable [TunnerProjectPackageEntity] y la
/// decodificación de flujos binarios del códec canónico, sin acoplar la capa de
/// presentación al empaquetador. No muta estado: solo realiza mapeos y serialización.
class TunnerProjectPackageTransfer {
  const TunnerProjectPackageTransfer();

  /// Construye un [TunnerProjectPackageEntity] a partir de un snapshot del estado
  /// de la sesión activa. Recibe los datos necesarios por parámetro y no depende
  /// del `TunerViewModel`.
  TunnerProjectPackageEntity buildProjectPackage({
    String? projectTitle,
    String? author,
    required SongPackage activePackage,
    required int bpm,
    required PolyphonicVoicePool synthVoicePool,
    AudioDeviceMatrixEntity? routingMatrix,
  }) {
    final now = DateTime.now();
    final manifest = TunnerProjectManifestEntity(
      id: 'tunner_proj_${now.millisecondsSinceEpoch}',
      title: projectTitle ?? activePackage.title,
      author: author ?? activePackage.composer,
      createdAt: now,
      modifiedAt: now,
      bpm: bpm.toDouble(),
      timeSignature: activePackage.initialTimeSignature.toString(),
    );

    final synthPresetJson = <String, dynamic>{
      'waveform': synthVoicePool.waveform.name,
      'attack': synthVoicePool.attackSeconds,
      'decay': synthVoicePool.decaySeconds,
      'sustain': synthVoicePool.sustainLevel,
      'release': synthVoicePool.releaseSeconds,
      'pulseWidth': synthVoicePool.pulseWidth,
      'masterGain': synthVoicePool.masterGain,
    };

    final scoreJson = <String, dynamic>{
      'title': activePackage.title,
      'composer': activePackage.composer,
      'bpm': bpm,
      'songPackage': activePackage.toMap(),
    };

    final routingMatrixJson = routingMatrix?.toJson();

    return TunnerProjectPackageEntity(
      manifest: manifest,
      routingMatrixJson: routingMatrixJson,
      scoreJson: scoreJson,
      synthPresetJson: synthPresetJson,
    );
  }

  /// Decodifica un flujo binario `.tunner` en su agregado de dominio,
  /// delegando la descompresión y validación de integridad al [ITunnerPackageCodec].
  TunnerProjectPackageEntity decodePackage(
    ITunnerPackageCodec codec,
    Uint8List packageBytes, {
    bool verifyHashes = true,
  }) {
    return codec.decodePackage(packageBytes, verifyHashes: verifyHashes);
  }
}
