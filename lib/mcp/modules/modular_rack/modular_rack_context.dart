import '../../../features/modular_rack/domain/rack_module_entity.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class ModularRackMcpContext {
  final TunnerHeadlessFacade facade;

  const ModularRackMcpContext(this.facade);

  static RackModuleType parseRackModuleType(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in RackModuleType.values) {
      if (value.code == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    throw McpException.invalidParams(
      'Unknown module_type "$raw". Valid codes: ${RackModuleType.values.map((e) => e.code).join(', ')}.',
    );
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

  static bool requireBool(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return v;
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
