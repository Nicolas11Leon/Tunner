import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../features/chord_analyzer/domain/polyphonic_chord_recognizer.dart';
import '../../../features/harmonic_tutor/domain/harmonic_role_entity.dart';
import '../../../features/harmonic_tutor/domain/harmonic_tutor_session_entity.dart';
import '../../../features/harmonic_tutor/domain/just_intonation_calculator.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class HarmonyChordsMcpContext {
  final TunnerHeadlessFacade facade;
  final CanonicalWavCodec wavCodec;
  final PolyphonicChordRecognizer statefulRecognizer;
  HarmonicTutorSessionEntity session = const HarmonicTutorSessionEntity();
  HarmonicRole? forcedRole;

  HarmonyChordsMcpContext(
    this.facade, {
    CanonicalWavCodec? wavCodec,
    PolyphonicChordRecognizer? statefulRecognizer,
  }) : wavCodec = wavCodec ?? const CanonicalWavCodec(),
       statefulRecognizer =
           statefulRecognizer ?? PolyphonicChordRecognizer(stateless: false);

  static Map<String, dynamic> serializeAnalysis(HarmonicAnalysisResult a) {
    return {
      'userFrequencyHz': a.userFrequency,
      'rootFrequencyHz': a.rootFrequency,
      'role': a.role.name,
      'ratio': '${a.role.numerator}/${a.role.denominator}',
      'ratioDecimal': a.role.ratio,
      'targetFrequencyJi': a.targetFrequencyJi,
      'centsOffsetFromJi': a.centsOffsetFromJi,
      'centsOffsetFrom12Tet': a.centsOffsetFrom12Tet,
      'beatFrequencyHz': a.beatFrequencyHz,
      'status': a.status.name,
      'statusCode': a.status.code,
      'statusLabel': a.status.label,
      'isLocked': a.isLocked,
      'tuningAdvice': a.tuningAdvice,
    };
  }

  static HarmonicRole parseHarmonicRole(String raw) {
    final clean = raw.trim();
    for (final role in HarmonicRole.values) {
      if (role.name == clean || role.symbol == clean) return role;
    }
    throw McpException.invalidMusicTheory('Unknown HarmonicRole: "$raw".');
  }

  static HarmonicChordType parseHarmonicChordType(String raw) {
    final clean = raw.trim();
    for (final ct in HarmonicChordType.values) {
      if (ct.name == clean) return ct;
    }
    throw McpException.invalidMusicTheory('Unknown HarmonicChordType: "$raw".');
  }

  static String requireString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! String || v.trim().isEmpty) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a non-empty string.',
      );
    }
    return v.trim();
  }

  static String? optionalString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    final trimmed = v.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v.toInt();
  }

  static double requireDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! num || !v.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return v.toDouble();
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num || !v.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return v.toDouble();
  }

  static bool? optionalBool(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return v;
  }
}
