import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Servicio de infraestructura para cálculo criptográfico SHA-256 de evaluaciones vocales.
class VocalEvaluationCryptoService {
  const VocalEvaluationCryptoService._();

  static String computeSha256Payload({
    required String id,
    required DateTime time,
    required double targetF,
    required double meanF,
    required double cents,
    required double jitter,
    required double shimmer,
    required double vibRate,
    required double vibDepth,
    required double score,
  }) {
    final raw =
        '$id|${time.toIso8601String()}|${targetF.toStringAsFixed(2)}|'
        '${meanF.toStringAsFixed(2)}|${cents.toStringAsFixed(2)}|'
        '${jitter.toStringAsFixed(4)}|${shimmer.toStringAsFixed(4)}|'
        '${vibRate.toStringAsFixed(2)}|${vibDepth.toStringAsFixed(2)}|'
        '${score.toStringAsFixed(1)}';
    return sha256.convert(utf8.encode(raw)).toString();
  }
}
