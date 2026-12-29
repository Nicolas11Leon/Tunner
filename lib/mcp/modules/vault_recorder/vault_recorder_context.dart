import '../../../features/media_vault/data/universal_media_io_service.dart';
import '../../../features/media_vault/domain/i_media_io_port.dart';
import '../../../features/media_vault/domain/media_asset_entity.dart';
import '../../../features/media_vault/domain/media_synergy_target.dart';
import '../../../features/universal_importer/data/universal_score_importer_service.dart';
import '../../../features/practice_recorder/domain/multitrack_session_entity.dart';
import '../../../features/practice_recorder/domain/practice_recording_entity.dart';
import '../../../features/practice_recorder/domain/spectral_comparator_service.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class VaultRecorderMcpContext {
  final TunnerHeadlessFacade facade;
  final IMediaIoService mediaIoService;
  final SpectralComparatorService spectralComparator;
  final List<PracticeRecordingEntity> recordingsHistory = [];
  MultiTrackSessionEntity session;
  int takeSequenceCounter = 0;

  VaultRecorderMcpContext(
    this.facade, {
    IMediaIoService? mediaIoService,
    this.spectralComparator = const SpectralComparatorService(),
    MultiTrackSessionEntity? initialSession,
  }) : mediaIoService =
           mediaIoService ??
           UniversalMediaIoService(
             scoreImporter: UniversalScoreImporterService(
               logger: facade.logger,
             ),
             logger: facade.logger,
           ),
       session =
           initialSession ??
           MultiTrackSessionEntity(
             id: 'headless_session_1',
             title: 'Headless Practice Session',
             createdAt: DateTime.now().toUtc(),
             bpm: 100,
           );

  static MediaAssetKind parseAssetKind(String raw) {
    for (final k in MediaAssetKind.values) {
      if (k.name.toLowerCase() == raw.trim().toLowerCase()) {
        return k;
      }
    }
    throw McpException.invalidParams(
      'Invalid MediaAssetKind "$raw". Valid values: ${MediaAssetKind.values.map((e) => e.name).join(', ')}.',
    );
  }

  static MediaExportFormat parseExportFormat(String raw) {
    for (final f in MediaExportFormat.values) {
      if (f.name.toLowerCase() == raw.trim().toLowerCase()) {
        return f;
      }
    }
    throw McpException.invalidParams(
      'Invalid MediaExportFormat "$raw". Valid values: ${MediaExportFormat.values.map((e) => e.name).join(', ')}.',
    );
  }

  static String extractFileName(String filePath) {
    final normalized = filePath.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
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

  static bool? optionalBool(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return v;
  }
}
