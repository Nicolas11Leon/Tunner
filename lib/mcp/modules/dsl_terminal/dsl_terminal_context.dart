import '../../../core/dsl/domain/studio_os_audio_kernel.dart';
import '../../../core/terminal/application/tunner_os_kernel.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class DslTerminalMcpContext {
  final TunnerHeadlessFacade facade;

  const DslTerminalMcpContext(this.facade);

  StudioOsAudioKernel get audioKernel => facade.root.audioKernel;

  TunnerOsKernel get terminalKernel => facade.root.terminalKernel;

  static String requireString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    return v;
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
    final d = v.toDouble();
    if (!d.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return d;
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! int) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v;
  }
}
