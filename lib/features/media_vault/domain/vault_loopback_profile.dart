import 'dart:convert';

/// Identifica la ruta y configuración para la que se midió el retorno.
class VaultAudioRoute {
  final String inputId;
  final String outputId;
  final int sampleRate;
  final int bufferSize;

  const VaultAudioRoute(
    this.inputId,
    this.outputId,
    this.sampleRate,
    this.bufferSize,
  );

  String get key => jsonEncode([inputId, outputId, sampleRate, bufferSize]);

  bool get identifiable =>
      inputId.isNotEmpty &&
      outputId.isNotEmpty &&
      inputId != 'default' &&
      outputId != 'default_output' &&
      outputId != 'default' &&
      sampleRate >= 32000 &&
      bufferSize > 0;
}

/// El retardo se conserva en muestras para evitar redondeos al recortar.
class VaultLoopbackProfile {
  final int delayFrames;
  final double correlation;
  const VaultLoopbackProfile(this.delayFrames, this.correlation);

  Map<String, Object> toJson() => {
    'delayFrames': delayFrames,
    'correlation': correlation,
  };

  static VaultLoopbackProfile? fromJson(Object? json, int sampleRate) {
    if (json is! Map) return null;
    final delay = json['delayFrames'];
    final score = json['correlation'];
    if (delay is! int ||
        delay < 0 ||
        delay > sampleRate * 0.75 ||
        score is! num ||
        !score.isFinite ||
        score < 0.65 ||
        score > 1.000001) {
      return null;
    }
    return VaultLoopbackProfile(delay, score.toDouble());
  }
}
