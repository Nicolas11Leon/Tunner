import 'dart:isolate';
import 'dart:typed_data';
import '../../../core/design_system/domain/studio_theme_skin_entity.dart';
import '../../../core/design_system/domain/studio_workspace_tab_spec.dart';
import '../../../core/docking/domain/studio_dock_layout_entity.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../../../core/packaging/domain/tunner_project_package_entity.dart';
import '../../../core/packaging/infrastructure/tunner_package_codec_service.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class WorkspaceFsMcpContext {
  final TunnerHeadlessFacade facade;
  final TunnerPackageCodecService packageCodec;
  final List<StudioThemeSkinEntity> availableSkins;
  String activeSkinId;
  StudioDockLayoutEntity dockLayout;
  StudioWorkspaceTabId activeTabId;

  WorkspaceFsMcpContext(
    this.facade, {
    this.packageCodec = const TunnerPackageCodecService(),
  }) : availableSkins = List<StudioThemeSkinEntity>.from(
         StudioThemeSkinEntity.defaultCatalog,
       ),
       activeSkinId = StudioThemeSkinEntity.studioOledMonochrome.id,
       dockLayout = StudioDockLayoutEntity.presetClubClassic(),
       activeTabId = StudioWorkspaceTabId.home;

  StudioFileSystemRepository get fsRepo => facade.root.fileSystemRepository;

  static Future<TunnerProjectPackageEntity> decodePackageInIsolate(
    TunnerPackageCodecService codec,
    Uint8List packageBytes,
    bool verifyHashes,
  ) {
    return Isolate.run(
      () => codec.decodePackage(packageBytes, verifyHashes: verifyHashes),
    );
  }

  static Future<Uint8List> encodePackageInIsolate(
    TunnerPackageCodecService codec,
    TunnerProjectPackageEntity packageEntity,
  ) {
    return Isolate.run(() => codec.encodePackage(packageEntity));
  }

  static String requireString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    return v;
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

  static Map<String, dynamic>? optionalJsonMap(
    Map<String, dynamic> args,
    String key,
  ) {
    final v = args[key];
    if (v == null) return null;
    if (v is! Map<String, dynamic>) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a JSON object.',
      );
    }
    return v;
  }
}
