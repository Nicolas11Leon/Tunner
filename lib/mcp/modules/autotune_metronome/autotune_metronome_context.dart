import 'dart:io';
import 'dart:typed_data';
import '../../../features/metronome/domain/offline_metronome_track_generator.dart';
import '../../../features/vocal_autotune/domain/autotune_config_entity.dart';
import '../../../features/vocal_autotune/domain/vocal_score_converter.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class AutotuneMetronomeMcpContext {
  final TunnerHeadlessFacade facade;
  final VocalScoreConverter vocalScoreConverter;

  AutotuneMetronomeMcpContext(
    this.facade, {
    VocalScoreConverter? vocalScoreConverter,
  }) : vocalScoreConverter = vocalScoreConverter ?? const VocalScoreConverter();

  OfflineMetronomeTrackGenerator get metronomeGenerator =>
      facade.offlineMetronomeTrackGenerator;

  static String deriveAutotunedOutputPath(String inputPath) {
    final lower = inputPath.toLowerCase();
    if (lower.endsWith('.wav')) {
      return '${inputPath.substring(0, inputPath.length - 4)}_autotuned.wav';
    }
    return '${inputPath}_autotuned.wav';
  }

  static VocalScaleType parseScaleType(String raw) {
    for (final s in VocalScaleType.values) {
      if (s.name == raw) return s;
    }
    throw McpException.invalidParams(
      'Invalid scaleType "$raw". Expected chromatic, major, naturalMinor, harmonicMinor, majorPentatonic, minorPentatonic, or blues.',
    );
  }

  static Future<void> writeBytesEnsuringParent(
    File file,
    Uint8List bytes,
  ) async {
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    await file.writeAsBytes(bytes, flush: true);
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

  static int requireInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v.toInt();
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
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
    }
    return v.toDouble();
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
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
