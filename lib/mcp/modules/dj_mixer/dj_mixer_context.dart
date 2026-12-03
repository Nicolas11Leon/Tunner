import '../../../features/dj_console/domain/dj_channel_fx_entity.dart';
import '../../../features/dj_console/domain/dj_crossfader_entity.dart';
import '../../../features/dj_console/domain/dj_smart_automix_engine.dart';
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class DjMixerMcpContext {
  final TunnerHeadlessFacade facade;
  MixerConsoleEntity mixerConsole;

  DjMixerMcpContext(this.facade, {MixerConsoleEntity? initialMixerConsole})
    : mixerConsole = initialMixerConsole ?? MixerConsoleEntity.defaultSetup();

  static CrossfaderCurve parseCrossfaderCurve(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'linear':
        return CrossfaderCurve.linear;
      case 'equalpower':
      case 'constantpower':
        return CrossfaderCurve.equalPower;
      case 'fastcut':
      case 'sharpcut':
        return CrossfaderCurve.fastCut;
      default:
        throw McpException.invalidParams(
          'Invalid crossfader_curve "$raw". Expected linear, equalPower, constantPower, fastCut, or sharpCut.',
        );
    }
  }

  static AutomixDirection parseAutomixDirection(String raw) {
    switch (raw.trim()) {
      case 'deckAToDeckB':
        return AutomixDirection.deckAToDeckB;
      case 'deckBToDeckA':
        return AutomixDirection.deckBToDeckA;
      default:
        throw McpException.invalidParams(
          'Invalid direction "$raw". Expected deckAToDeckB or deckBToDeckA.',
        );
    }
  }

  static DjDelayDivision parseDelayDivision(String raw) {
    for (final value in DjDelayDivision.values) {
      if (value.name.toLowerCase() == raw.trim().toLowerCase() ||
          value.label == raw.trim()) {
        return value;
      }
    }
    throw McpException.invalidParams(
      'Invalid delay_division "$raw". Expected halfBeat, quarterBeat, eighthBeat, or sixteenthBeat.',
    );
  }

  static String requireDeckId(Map<String, dynamic> args, String key) {
    final deck = optionalDeckId(args, key);
    if (deck == null) {
      throw McpException.invalidParams(
        'Parameter "$key" is required and must be "A" or "B".',
      );
    }
    return deck;
  }

  static String? optionalDeckId(Map<String, dynamic> args, String key) {
    final raw = optionalString(args, key);
    if (raw == null) return null;
    final upper = raw.toUpperCase();
    if (upper != 'A' && upper != 'B') {
      throw McpException.invalidParams(
        'Parameter "$key" must be "A" or "B", got "$raw".',
      );
    }
    return upper;
  }

  static String requireNonEmptyString(Map<String, dynamic> args, String key) {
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

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
    }
    return v.toDouble();
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v.toInt();
  }

  static bool? optionalBool(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return v;
  }

  static String extractBaseName(String filePath) {
    final normalized = filePath.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    final fileName = slash >= 0 ? normalized.substring(slash + 1) : normalized;
    final dot = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(0, dot) : fileName;
  }
}
