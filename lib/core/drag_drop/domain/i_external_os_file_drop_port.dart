import 'package:meta/meta.dart';

import '../../file_system/domain/studio_file_type.dart';

/// Represents a single file dropped from the host operating system onto Tunner.
@immutable
class ExternalOsDroppedFile {
  const ExternalOsDroppedFile({
    required this.path,
    required this.fileName,
    required this.extension,
    required this.fileType,
    this.sizeBytes = 0,
  });

  /// Builds an [ExternalOsDroppedFile] from a raw OS file [rawPath], extracting
  /// the base file name, normalized extension, and [StudioFileType].
  factory ExternalOsDroppedFile.fromPath(String rawPath, {int sizeBytes = 0}) {
    final trimmedPath = rawPath.trim();
    final fileName = _extractFileName(trimmedPath);
    final fileType = StudioFileType.fromFileName(fileName);
    final extension = StudioFileType.extractExtension(fileName, fileType);
    return ExternalOsDroppedFile(
      path: trimmedPath,
      fileName: fileName,
      extension: extension,
      fileType: fileType,
      sizeBytes: sizeBytes,
    );
  }

  /// Absolute or OS-provided file path.
  final String path;

  /// Base file name including extension (e.g. `stem_01.wav`).
  final String fileName;

  /// Normalized lowercase extension with leading dot (e.g. `.wav`).
  final String extension;

  /// Semantic Tunner file category inferred via [StudioFileType.fromFileName].
  final StudioFileType fileType;

  /// File size in bytes when known (defaults to `0`).
  final int sizeBytes;

  static String _extractFileName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final lastSlash = normalized.lastIndexOf('/');
    if (lastSlash < 0 || lastSlash >= normalized.length - 1) {
      return normalized;
    }
    return normalized.substring(lastSlash + 1);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExternalOsDroppedFile &&
        other.path == path &&
        other.fileName == fileName &&
        other.extension == extension &&
        other.fileType == fileType &&
        other.sizeBytes == sizeBytes;
  }

  @override
  int get hashCode =>
      Object.hash(path, fileName, extension, fileType, sizeBytes);

  @override
  String toString() =>
      'ExternalOsDroppedFile(fileName: $fileName, extension: $extension, '
      'fileType: ${fileType.name}, sizeBytes: $sizeBytes, path: $path)';
}

/// Immutable payload emitted when one or more validated OS files are dropped
/// onto the application window.
@immutable
class ExternalOsDropEvent {
  ExternalOsDropEvent({
    required List<ExternalOsDroppedFile> files,
    required this.globalX,
    required this.globalY,
    DateTime? timestamp,
  }) : files = List<ExternalOsDroppedFile>.unmodifiable(files),
       timestamp = timestamp ?? DateTime.now();

  /// Validated files included in this OS drop operation.
  final List<ExternalOsDroppedFile> files;

  /// Horizontal pointer coordinate in logical window space.
  final double globalX;

  /// Vertical pointer coordinate in logical window space.
  final double globalY;

  /// Timestamp when the drop event was captured.
  final DateTime timestamp;

  bool get isEmpty => files.isEmpty;

  bool get isNotEmpty => files.isNotEmpty;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ExternalOsDropEvent) return false;
    if (other.globalX != globalX ||
        other.globalY != globalY ||
        other.timestamp != timestamp ||
        other.files.length != files.length) {
      return false;
    }
    for (var i = 0; i < files.length; i++) {
      if (other.files[i] != files[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(files), globalX, globalY, timestamp);

  @override
  String toString() =>
      'ExternalOsDropEvent(files: ${files.length}, globalX: $globalX, '
      'globalY: $globalY, timestamp: ${timestamp.toIso8601String()})';
}

/// Reason why an incoming OS file drop candidate was rejected by
/// [ExternalOsDropSecurityValidator].
enum ExternalOsDropRejectionReason {
  emptyPath,
  nullByte,
  pathTraversal,
  invalidSize,
  exceedsMaxSize,
}

/// Result of validating an external OS drop path and/or file size.
@immutable
class ExternalOsDropValidationResult {
  const ExternalOsDropValidationResult._({
    required this.isValid,
    this.reason,
    this.message,
  });

  const ExternalOsDropValidationResult.valid() : this._(isValid: true);

  const ExternalOsDropValidationResult.rejected(
    ExternalOsDropRejectionReason reason,
    String message,
  ) : this._(isValid: false, reason: reason, message: message);

  final bool isValid;
  final ExternalOsDropRejectionReason? reason;
  final String? message;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExternalOsDropValidationResult &&
        other.isValid == isValid &&
        other.reason == reason &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(isValid, reason, message);

  @override
  String toString() => isValid
      ? 'ExternalOsDropValidationResult.valid()'
      : 'ExternalOsDropValidationResult.rejected(${reason?.name}: $message)';
}

/// Pure-Dart security validator for external OS file drops.
///
/// Rejects empty paths, embedded null bytes (`\u0000`), path traversal segments
/// (`..`), negative sizes, and files exceeding [maxFileSizeBytes].
class ExternalOsDropSecurityValidator {
  /// Default maximum allowed dropped file size: 512 MiB (`512 * 1024 * 1024`
  /// bytes = 536,870,912 bytes), sufficient for uncompressed multi-minute
  /// studio WAV stems while guarding against runaway memory ingestion.
  static const int defaultMaxFileSizeBytes = 512 * 1024 * 1024;

  const ExternalOsDropSecurityValidator({
    this.maxFileSizeBytes = defaultMaxFileSizeBytes,
  }) : assert(maxFileSizeBytes > 0, 'maxFileSizeBytes must be positive');

  /// Maximum permitted file size in bytes.
  final int maxFileSizeBytes;

  /// Validates that [path] is non-empty, free of null bytes, and free of path
  /// traversal (`..`) segments.
  ExternalOsDropValidationResult validatePath(String path) {
    if (path.contains('\u0000')) {
      return const ExternalOsDropValidationResult.rejected(
        ExternalOsDropRejectionReason.nullByte,
        'File path contains an illegal null byte.',
      );
    }

    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      return const ExternalOsDropValidationResult.rejected(
        ExternalOsDropRejectionReason.emptyPath,
        'File path must not be empty.',
      );
    }

    final normalized = trimmed.replaceAll('\\', '/');
    final segments = normalized.split('/');
    for (final segment in segments) {
      if (segment == '..') {
        return const ExternalOsDropValidationResult.rejected(
          ExternalOsDropRejectionReason.pathTraversal,
          'File path contains a prohibited path traversal segment ("..").',
        );
      }
    }

    return const ExternalOsDropValidationResult.valid();
  }

  /// Validates that [sizeBytes] is non-negative and within [maxFileSizeBytes].
  ExternalOsDropValidationResult validateFileSize(int sizeBytes) {
    if (sizeBytes < 0) {
      return const ExternalOsDropValidationResult.rejected(
        ExternalOsDropRejectionReason.invalidSize,
        'File size cannot be negative.',
      );
    }
    if (sizeBytes > maxFileSizeBytes) {
      return ExternalOsDropValidationResult.rejected(
        ExternalOsDropRejectionReason.exceedsMaxSize,
        'File size ($sizeBytes bytes) exceeds limit ($maxFileSizeBytes bytes).',
      );
    }
    return const ExternalOsDropValidationResult.valid();
  }

  /// Validates both [path] and [sizeBytes].
  ExternalOsDropValidationResult validate({
    required String path,
    int sizeBytes = 0,
  }) {
    final pathResult = validatePath(path);
    if (!pathResult.isValid) return pathResult;
    return validateFileSize(sizeBytes);
  }

  bool isPathSafe(String path) => validatePath(path).isValid;

  bool isSizeAllowed(int sizeBytes) => validateFileSize(sizeBytes).isValid;
}

/// Domain port abstracting external operating-system file drag-and-drop
/// ingestion (Linux/macOS/Windows file managers -> Tunner).
abstract interface class IExternalOsFileDropPort {
  /// Whether the current host environment supports external OS file drops.
  bool get isSupported;

  /// Broadcast stream of validated external OS file drop events.
  Stream<ExternalOsDropEvent> get dropStream;

  /// Broadcast stream indicating whether an external OS drag is currently
  /// hovering over the application window (`true` = show overlay, `false` = hide).
  Stream<bool> get hoverStream;

  /// Initializes platform listeners/hooks. Must be idempotent.
  Future<void> initialize();

  /// Releases resources and closes streams. Must be idempotent.
  Future<void> dispose();
}
