import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Entidad inmutable que encapsula las métricas biomecánicas y de afinación
/// obtenidas tras una evaluación de estabilidad vocal de conservatorio.
class VocalEvaluationResult {
  final String evaluationId;
  final DateTime timestamp;
  final double targetFrequencyHz;
  final double measuredMeanFrequencyHz;
  final double centsDeviation;
  final double jitterPercent;
  final double shimmerPercent;
  final double vibratoRateHz;
  final double vibratoDepthCents;
  final double overallScore;
  final String classificationLabel;
  final String _payloadHashSha256Override;

  String get payloadHashSha256 => _payloadHashSha256Override.isNotEmpty
      ? _payloadHashSha256Override
      : computePayloadHashSha256(
          id: evaluationId,
          time: timestamp,
          targetF: targetFrequencyHz,
          meanF: measuredMeanFrequencyHz,
          cents: centsDeviation,
          jitter: jitterPercent,
          shimmer: shimmerPercent,
          vibRate: vibratoRateHz,
          vibDepth: vibratoDepthCents,
          score: overallScore,
        );

  const VocalEvaluationResult({
    required this.evaluationId,
    required this.timestamp,
    required this.targetFrequencyHz,
    required this.measuredMeanFrequencyHz,
    required this.centsDeviation,
    required this.jitterPercent,
    required this.shimmerPercent,
    required this.vibratoRateHz,
    required this.vibratoDepthCents,
    required this.overallScore,
    required this.classificationLabel,
    String? payloadHashSha256,
  }) : _payloadHashSha256Override = payloadHashSha256 ?? '';

  static String computePayloadHashSha256({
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
    return _pureSha256Hex(utf8.encode(raw));
  }

  static String _pureSha256Hex(List<int> data) {
    const k = <int>[
      0x428a2f98,
      0x71374491,
      0xb5c0fbcf,
      0xe9b5dba5,
      0x3956c25b,
      0x59f111f1,
      0x923f82a4,
      0xab1c5ed5,
      0xd807aa98,
      0x12835b01,
      0x243185be,
      0x550c7dc3,
      0x72be5d74,
      0x80deb1fe,
      0x9bdc06a7,
      0xc19bf174,
      0xe49b69c1,
      0xefbe4786,
      0x0fc19dc6,
      0x240ca1cc,
      0x2de92c6f,
      0x4a7484aa,
      0x5cb0a9dc,
      0x76f988da,
      0x983e5152,
      0xa831c66d,
      0xb00327c8,
      0xbf597fc7,
      0xc6e00bf3,
      0xd5a79147,
      0x06ca6351,
      0x14292967,
      0x27b70a85,
      0x2e1b2138,
      0x4d2c6dfc,
      0x53380d13,
      0x650a7354,
      0x766a0abb,
      0x81c2c92e,
      0x92722c85,
      0xa2bfe8a1,
      0xa81a664b,
      0xc24b8b70,
      0xc76c51a3,
      0xd192e819,
      0xd6990624,
      0xf40e3585,
      0x106aa070,
      0x19a4c116,
      0x1e376c08,
      0x2748774c,
      0x34b0bcb5,
      0x391c0cb3,
      0x4ed8aa4a,
      0x5b9cca4f,
      0x682e6ff3,
      0x748f82ee,
      0x78a5636f,
      0x84c87814,
      0x8cc70208,
      0x90befffa,
      0xa4506ceb,
      0xbef9a3f7,
      0xc67178f2,
    ];
    int h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
    int h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;
    final bitLen = data.length * 8;
    final paddedLen = ((data.length + 9 + 63) ~/ 64) * 64;
    final padded = Uint8List(paddedLen)..setAll(0, data);
    padded[data.length] = 0x80;
    final bd = ByteData.sublistView(padded);
    bd.setUint64(paddedLen - 8, bitLen, Endian.big);

    int rotr(int x, int n) =>
        ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);
    final w = Uint32List(64);
    for (int i = 0; i < paddedLen; i += 64) {
      for (int t = 0; t < 16; t++) {
        w[t] = bd.getUint32(i + t * 4, Endian.big);
      }
      for (int t = 16; t < 64; t++) {
        final s0 = rotr(w[t - 15], 7) ^ rotr(w[t - 15], 18) ^ (w[t - 15] >>> 3);
        final s1 = rotr(w[t - 2], 17) ^ rotr(w[t - 2], 19) ^ (w[t - 2] >>> 10);
        w[t] = (w[t - 16] + s0 + w[t - 7] + s1) & 0xffffffff;
      }
      int a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (int t = 0; t < 64; t++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + k[t] + w[t]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;
        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }
      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }
    return [
      h0,
      h1,
      h2,
      h3,
      h4,
      h5,
      h6,
      h7,
    ].map((v) => v.toRadixString(16).padLeft(8, '0')).join();
  }

  Map<String, dynamic> toJson() {
    return {
      'evaluationId': evaluationId,
      'timestamp': timestamp.toIso8601String(),
      'targetFrequencyHz': targetFrequencyHz,
      'measuredMeanFrequencyHz': measuredMeanFrequencyHz,
      'centsDeviation': centsDeviation,
      'jitterPercent': jitterPercent,
      'shimmerPercent': shimmerPercent,
      'vibratoRateHz': vibratoRateHz,
      'vibratoDepthCents': vibratoDepthCents,
      'overallScore': overallScore,
      'classificationLabel': classificationLabel,
      'payloadHashSha256': payloadHashSha256,
    };
  }

  factory VocalEvaluationResult.fromJson(Map<String, dynamic> json) {
    return VocalEvaluationResult(
      evaluationId: json['evaluationId'] as String? ?? 'vocal_eval',
      timestamp:
          DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      targetFrequencyHz:
          (json['targetFrequencyHz'] as num?)?.toDouble() ?? 0.0,
      measuredMeanFrequencyHz:
          (json['measuredMeanFrequencyHz'] as num?)?.toDouble() ?? 0.0,
      centsDeviation: (json['centsDeviation'] as num?)?.toDouble() ?? 0.0,
      jitterPercent: (json['jitterPercent'] as num?)?.toDouble() ?? 0.0,
      shimmerPercent: (json['shimmerPercent'] as num?)?.toDouble() ?? 0.0,
      vibratoRateHz: (json['vibratoRateHz'] as num?)?.toDouble() ?? 0.0,
      vibratoDepthCents: (json['vibratoDepthCents'] as num?)?.toDouble() ?? 0.0,
      overallScore: (json['overallScore'] as num?)?.toDouble() ?? 0.0,
      classificationLabel: json['classificationLabel'] as String? ?? '',
      payloadHashSha256: json['payloadHashSha256'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VocalEvaluationResult &&
          runtimeType == other.runtimeType &&
          evaluationId == other.evaluationId &&
          timestamp == other.timestamp &&
          targetFrequencyHz == other.targetFrequencyHz &&
          measuredMeanFrequencyHz == other.measuredMeanFrequencyHz &&
          centsDeviation == other.centsDeviation &&
          jitterPercent == other.jitterPercent &&
          shimmerPercent == other.shimmerPercent &&
          vibratoRateHz == other.vibratoRateHz &&
          vibratoDepthCents == other.vibratoDepthCents &&
          overallScore == other.overallScore &&
          classificationLabel == other.classificationLabel &&
          payloadHashSha256 == other.payloadHashSha256;

  @override
  int get hashCode => Object.hash(
    evaluationId,
    timestamp,
    targetFrequencyHz,
    measuredMeanFrequencyHz,
    centsDeviation,
    jitterPercent,
    shimmerPercent,
    vibratoRateHz,
    vibratoDepthCents,
    overallScore,
    classificationLabel,
    payloadHashSha256,
  );

  @override
  String toString() =>
      'VocalEvaluationResult(id: $evaluationId, score: ${overallScore.toStringAsFixed(1)}/100, '
      'cents: ${centsDeviation.toStringAsFixed(1)}, jitter: ${jitterPercent.toStringAsFixed(2)}%, '
      'shimmer: ${shimmerPercent.toStringAsFixed(2)}%, hash: ${payloadHashSha256.substring(0, math.min(8, payloadHashSha256.length))}...)';
}
