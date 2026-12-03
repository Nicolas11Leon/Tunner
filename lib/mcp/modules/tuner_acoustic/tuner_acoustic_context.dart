import '../../../features/tuner/domain/acoustic_rigor_profile.dart';
import '../../../features/tuner/domain/temperament_engine.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class TunerAcousticMcpContext {
  /// Canonical lower pitch bound across orchestral & piano range: A0 = 27.5 Hz.
  static const double minValidFrequencyHz = 27.5;

  /// Canonical upper pitch bound across orchestral & piano range: C8 ~ 4186.01 Hz.
  static const double maxValidFrequencyHz = 4186.01;

  /// Minimum supported concert A4 calibration reference in Hz.
  static const double minValidA4RefHz = 220.0;

  /// Maximum supported concert A4 calibration reference in Hz.
  static const double maxValidA4RefHz = 880.0;

  final TunnerHeadlessFacade facade;
  final TemperamentEngine temperamentEngine;

  TunerAcousticMcpContext(this.facade, {TemperamentEngine? temperamentEngine})
    : temperamentEngine = temperamentEngine ?? const TemperamentEngine();

  static MusicalTemperament requireTemperament(String id) {
    final normalized = id.trim();
    final found = TemperamentEngine.tryGetById(normalized);
    if (found != null) return found;
    final supported = TemperamentEngine.allTemperaments
        .map((t) => t.id)
        .join(', ');
    throw McpException.invalidParams(
      'Unknown temperamentId "$id". Supported temperaments: $supported.',
    );
  }

  static double requireValidFrequencyHz(double value, String key) {
    return requireDoubleInRange(
      value,
      minValidFrequencyHz,
      maxValidFrequencyHz,
      key,
    );
  }

  static double requireValidA4Ref(double value) {
    return requireDoubleInRange(
      value,
      minValidA4RefHz,
      maxValidA4RefHz,
      'a4Ref',
    );
  }

  static double requireDoubleInRange(
    double value,
    double min,
    double max,
    String key,
  ) {
    if (!value.isFinite || value < min || value > max) {
      throw McpException.invalidParams(
        'Parameter "$key" ($value) must be a finite number within [$min, $max].',
      );
    }
    return value;
  }

  static int requireIntInRange(int value, int min, int max, String key) {
    if (value < min || value > max) {
      throw McpException.invalidParams(
        'Parameter "$key" ($value) must be within [$min, $max].',
      );
    }
    return value;
  }

  static AcousticRigorPreset parseRigorPreset(String raw) {
    for (final p in AcousticRigorPreset.values) {
      if (p.name == raw) return p;
    }
    throw McpException.invalidParams('Invalid rigorPreset "$raw".');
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
    final d = v.toDouble();
    if (!d.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return d;
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
    }
    final d = v.toDouble();
    if (!d.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return d;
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

class EchoSimEvent {
  final int timeMs;
  final bool isClick;
  final double pitchHz;

  const EchoSimEvent({
    required this.timeMs,
    required this.isClick,
    required this.pitchHz,
  });
}
