import 'dart:async';
import 'dart:io';

import '../domain/i_external_os_file_drop_port.dart';

/// Callback that resolves the byte size of a file at [path].
typedef ExternalOsFileSizeResolver = int Function(String path);

/// Desktop adapter implementing [IExternalOsFileDropPort] for Linux, macOS,
/// and Windows.
///
/// Incoming OS file paths are validated via [ExternalOsDropSecurityValidator]
/// and classified via `StudioFileType.fromFileName` before being broadcast on
/// [dropStream].
class DesktopExternalOsFileDropAdapter implements IExternalOsFileDropPort {
  DesktopExternalOsFileDropAdapter({
    ExternalOsDropSecurityValidator validator =
        const ExternalOsDropSecurityValidator(),
    ExternalOsFileSizeResolver? fileSizeResolver,
    DateTime Function()? clock,
    bool? isSupportedOverride,
  }) : _validator = validator,
       _fileSizeResolver = fileSizeResolver ?? _defaultFileSizeResolver,
       _clock = clock ?? DateTime.now,
       _isSupportedOverride = isSupportedOverride;

  final ExternalOsDropSecurityValidator _validator;
  final ExternalOsFileSizeResolver _fileSizeResolver;
  final DateTime Function() _clock;
  final bool? _isSupportedOverride;

  final StreamController<ExternalOsDropEvent> _dropController =
      StreamController<ExternalOsDropEvent>.broadcast();
  final StreamController<bool> _hoverController =
      StreamController<bool>.broadcast();

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isHovering = false;

  /// Whether [initialize] has been called and the adapter has not been disposed.
  bool get isInitialized => _isInitialized && !_isDisposed;

  /// Whether [dispose] has been called.
  bool get isDisposed => _isDisposed;

  /// Current external OS drag hover state.
  bool get isHovering => _isHovering;

  @override
  bool get isSupported =>
      _isSupportedOverride ??
      (Platform.isLinux || Platform.isMacOS || Platform.isWindows);

  @override
  Stream<ExternalOsDropEvent> get dropStream => _dropController.stream;

  @override
  Stream<bool> get hoverStream => _hoverController.stream;

  @override
  Future<void> initialize() async {
    if (_isDisposed || _isInitialized) return;
    _isInitialized = true;
  }

  /// Updates the external OS drag hover state and notifies [hoverStream]
  /// whenever the state changes.
  void setHovering(bool hovering) {
    if (_isDisposed || _isHovering == hovering) return;
    _isHovering = hovering;
    _hoverController.add(hovering);
  }

  /// Validates and classifies incoming OS file [paths], broadcasting a single
  /// [ExternalOsDropEvent] when at least one file passes security checks.
  ///
  /// Unsafe paths (empty, null-byte, path traversal `..`) or files exceeding
  /// [ExternalOsDropSecurityValidator.maxFileSizeBytes] are silently filtered
  /// out. Returns the emitted [ExternalOsDropEvent], or `null` if no files were
  /// accepted or the adapter has been disposed.
  ExternalOsDropEvent? emitIncomingPaths(
    List<String> paths, {
    double x = 0,
    double y = 0,
  }) {
    if (_isDisposed) return null;

    setHovering(false);

    if (paths.isEmpty) return null;

    final acceptedFiles = <ExternalOsDroppedFile>[];
    for (final rawPath in paths) {
      if (!_validator.validatePath(rawPath).isValid) {
        continue;
      }

      final trimmedPath = rawPath.trim();
      final sizeBytes = _safeResolveFileSize(trimmedPath);
      if (!_validator.validateFileSize(sizeBytes).isValid) {
        continue;
      }

      acceptedFiles.add(
        ExternalOsDroppedFile.fromPath(trimmedPath, sizeBytes: sizeBytes),
      );
    }

    if (acceptedFiles.isEmpty) return null;

    final event = ExternalOsDropEvent(
      files: acceptedFiles,
      globalX: x,
      globalY: y,
      timestamp: _clock(),
    );
    _dropController.add(event);
    return event;
  }

  int _safeResolveFileSize(String path) {
    try {
      return _fileSizeResolver(path);
    } catch (_) {
      return 0;
    }
  }

  static int _defaultFileSizeResolver(String path) {
    final file = File(path);
    if (!file.existsSync()) return 0;
    return file.lengthSync();
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _isInitialized = false;
    _isHovering = false;
    await _dropController.close();
    await _hoverController.close();
  }
}
