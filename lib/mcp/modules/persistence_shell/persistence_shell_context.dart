import '../../../app/studio_workspace_seed_provider.dart';
import '../../../core/file_system/domain/i_workspace_seed_provider.dart';
import '../../../core/theme/domain/theme_palette_data.dart';
import '../../../features/navigation/domain/app_tool_item.dart';
import '../../../features/persistence/domain/i_local_persistence_service.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class PersistenceShellMcpContext {
  static const List<Map<String, dynamic>> canonicalHelpItems = [
    {
      'id': 'concert_pitch_calibration',
      'title': 'Concert Pitch Calibration (A4)',
      'category': 'tuner',
      'description':
          'Scales all 12-EDO and temperament target frequencies relative to concert pitch A4 (415 Hz Baroque to 466 Hz).',
      'pedagogicalTip':
          'Use 440 Hz for standard ensembles, 442 Hz for European symphonic orchestras, and 415 Hz for Baroque repertoire.',
      'acousticFormula': 'f(midi) = A4 * 2^((midi - 69) / 12)',
      'shortcutKeys': ['Alt+A'],
    },
    {
      'id': 'cents_deviation_metric',
      'title': 'Cents Deviation Measurement',
      'category': 'tuner',
      'description':
          'Logarithmic pitch error relative to the nearest target frequency, where 100 cents equals one equal-tempered semitone.',
      'pedagogicalTip':
          'Professional intonation tolerance is typically within +/- 5 cents; beginner scaffolding starts around +/- 15 cents.',
      'acousticFormula': 'cents = 1200 * log2(f_detected / f_target)',
      'shortcutKeys': ['T'],
    },
    {
      'id': 'mcleod_pitch_method',
      'title': 'McLeod Pitch Method (MPM / NSDF)',
      'category': 'acousticLab',
      'description':
          'Time-domain Normalized Square Difference Function pitch estimator achieving sub-cent accuracy with low latency.',
      'pedagogicalTip':
          'Keep clarity threshold above 0.80 in reverberant rooms to reject breath and transient noise.',
      'acousticFormula': 'NSDF(tau) = 2 * r(tau) / m(tau)',
      'shortcutKeys': ['Ctrl+Shift+A'],
    },
    {
      'id': 'workspace_modes',
      'title': 'Studio Workspaces (Learning, Composition, Production)',
      'category': 'settings',
      'description':
          'Reconfigures panel visibility for practice pedagogy, SMuFL sheet notation, or FFT acoustic laboratory diagnostics.',
      'pedagogicalTip':
          'Switch to Composition when editing scores and Production when inspecting harmonic spectra or historical temperaments.',
      'acousticFormula': null,
      'shortcutKeys': ['Ctrl+1', 'Ctrl+2', 'Ctrl+3'],
    },
  ];

  final TunnerHeadlessFacade facade;
  final IWorkspaceSeedProvider seedProvider;

  PersistenceShellMcpContext(
    this.facade, {
    this.seedProvider = const StudioWorkspaceSeedProvider(),
  });

  ILocalPersistenceService get persistence => facade.root.persistenceService;

  static Map<String, dynamic> toolItemToJson(AppToolItem item) {
    return {
      'id': item.id,
      'title': item.title,
      'subtitle': item.subtitle,
      'category': item.category.name,
      'categoryDisplayName': item.category.displayName,
      'iconKey': item.iconKey,
      'keywords': List<String>.from(item.keywords),
      'targetTabIndex': item.targetTabIndex,
      'actionId': item.actionId,
    };
  }

  static Map<String, dynamic> paletteSummaryJson(ThemePaletteData p) {
    return {
      ...p.toJson(),
      'isDark': p.isDark,
      'primaryAccentHex': toHexArgb(p.primaryAccentArgb),
      'secondaryAccentHex': toHexArgb(p.secondaryAccentArgb),
      'scaffoldBackgroundHex': toHexArgb(p.scaffoldBackgroundArgb),
    };
  }

  static String toHexArgb(int argb) =>
      '0x${argb.toUnsigned(32).toRadixString(16).padLeft(8, '0').toUpperCase()}';

  static String requireString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is! String || value.trim().isEmpty) {
      throw McpException.invalidParams(
        'Missing or invalid required string parameter "$key".',
      );
    }
    return value.trim();
  }

  static String? optionalString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    return value.trim();
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! num || value % 1 != 0) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return value.toInt();
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! num || !value.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return value.toDouble();
  }

  static bool? optionalBool(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return value;
  }
}
