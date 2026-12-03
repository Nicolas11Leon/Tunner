import 'dart:io';

import '../protocol/mcp_error_codes.dart';

/// Central workspace boundary and symlink-canonicalizing path guard for the
/// Tunner MCP server.
///
/// Enforces two invariants across all MCP modules and CLI entrypoints:
/// 1. `workspaceRoot` must never be empty, filesystem root (`/` or drive root),
///    `$HOME` / `%USERPROFILE%`, or a symbolic link resolving to any of them.
/// 2. Every resolved path inside the workspace is canonicalized via
///    `resolveSymbolicLinksSync()`, rejects traversal (`..`), null bytes,
///    external absolute paths, dangling symlinks, and any symlink at the final
///    target component (whether pointing inside or outside the workspace).
class WorkspacePathGuard {
  final String workspaceRoot;
  final String canonicalRootPath;
  final String _lexicalRootPath;
  final bool _isWindows;

  WorkspacePathGuard._({
    required this.workspaceRoot,
    required this.canonicalRootPath,
    required String lexicalRootPath,
    required bool isWindows,
  }) : _lexicalRootPath = lexicalRootPath,
       _isWindows = isWindows;

  /// Creates and validates a [WorkspacePathGuard] for [workspaceRoot].
  factory WorkspacePathGuard({
    required String workspaceRoot,
    Map<String, String>? environment,
    bool? isWindows,
    bool? isMacOS,
  }) {
    final windows = isWindows ?? Platform.isWindows;
    final env = environment ?? Platform.environment;
    final validated = _validateAndCanonicalizeWorkspaceRoot(
      workspaceRoot,
      environment: env,
      isWindows: windows,
    );
    return WorkspacePathGuard._(
      workspaceRoot: workspaceRoot.trim(),
      canonicalRootPath: validated.canonicalRoot,
      lexicalRootPath: validated.lexicalRoot,
      isWindows: windows,
    );
  }

  /// Creates and validates a [WorkspacePathGuard] from a [Directory].
  factory WorkspacePathGuard.fromDirectory(
    Directory directory, {
    Map<String, String>? environment,
    bool? isWindows,
    bool? isMacOS,
  }) {
    return WorkspacePathGuard(
      workspaceRoot: directory.path,
      environment: environment,
      isWindows: isWindows,
      isMacOS: isMacOS,
    );
  }

  /// Root [Directory] backed by [canonicalRootPath].
  Directory get rootDirectory => Directory(canonicalRootPath);

  /// Resolves the safe platform-specific default MCP workspace path when
  /// `--workspace` is omitted on CLI startup:
  /// - Linux: `$XDG_DATA_HOME/tunner/mcp_workspace` or
  ///   `$HOME/.local/share/tunner/mcp_workspace`
  /// - Windows: `%APPDATA%\Tunner\mcp_workspace`
  /// - macOS: `~/Library/Application Support/Tunner/mcp_workspace`
  static String resolveDefaultWorkspacePath({
    Map<String, String>? environment,
    bool? isWindows,
    bool? isMacOS,
  }) {
    final env = environment ?? Platform.environment;
    final windows = isWindows ?? Platform.isWindows;
    final macOS = isMacOS ?? Platform.isMacOS;
    final sep = windows ? r'\' : '/';

    String candidate;
    if (windows) {
      final appData = env['APPDATA']?.trim() ?? '';
      if (appData.isNotEmpty) {
        final base = _stripTrailingSeparators(appData, isWindows: true);
        candidate = '$base${sep}Tunner${sep}mcp_workspace';
      } else {
        final profile = env['USERPROFILE']?.trim() ?? '';
        if (profile.isEmpty) {
          throw const McpException.securityViolation(
            'Cannot resolve safe default MCP workspace on Windows: APPDATA and USERPROFILE are unset.',
          );
        }
        final base = _stripTrailingSeparators(profile, isWindows: true);
        candidate =
            '$base${sep}AppData${sep}Roaming${sep}Tunner${sep}mcp_workspace';
      }
    } else if (macOS) {
      final home = env['HOME']?.trim() ?? '';
      if (home.isEmpty) {
        throw const McpException.securityViolation(
          'Cannot resolve safe default MCP workspace on macOS: HOME is unset.',
        );
      }
      final base = _stripTrailingSeparators(home, isWindows: false);
      candidate = '$base/Library/Application Support/Tunner/mcp_workspace';
    } else {
      final xdgDataHome = env['XDG_DATA_HOME']?.trim() ?? '';
      if (xdgDataHome.isNotEmpty) {
        final base = _stripTrailingSeparators(xdgDataHome, isWindows: false);
        candidate = '$base/tunner/mcp_workspace';
      } else {
        final home = env['HOME']?.trim() ?? '';
        if (home.isEmpty) {
          throw const McpException.securityViolation(
            'Cannot resolve safe default MCP workspace on Linux: XDG_DATA_HOME and HOME are unset.',
          );
        }
        final base = _stripTrailingSeparators(home, isWindows: false);
        candidate = '$base/.local/share/tunner/mcp_workspace';
      }
    }

    _assertNotForbiddenRootString(
      candidate,
      environment: env,
      isWindows: windows,
    );
    return candidate;
  }

  /// Parses `--workspace` from CLI [args] (supporting `--workspace=<path>` and
  /// `--workspace <path>`), falling back to [resolveDefaultWorkspacePath] when
  /// omitted, and rejecting empty, `/`, `$HOME`, or symlinks to `/` or `$HOME`.
  static String resolveCliWorkspacePath(
    List<String> args, {
    Map<String, String>? environment,
    bool? isWindows,
    bool? isMacOS,
  }) {
    final env = environment ?? Platform.environment;
    final windows = isWindows ?? Platform.isWindows;
    final macOS = isMacOS ?? Platform.isMacOS;

    String? explicitWorkspace;
    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      if (arg.startsWith('--workspace=')) {
        explicitWorkspace = arg.substring('--workspace='.length).trim();
        if (explicitWorkspace.isEmpty) {
          throw const McpException.securityViolation(
            'CLI flag "--workspace=" must specify a non-empty directory path.',
          );
        }
      } else if (arg == '--workspace') {
        if (i + 1 >= args.length) {
          throw const McpException.securityViolation(
            'CLI flag "--workspace" requires a directory path argument.',
          );
        }
        explicitWorkspace = args[++i].trim();
        if (explicitWorkspace.isEmpty) {
          throw const McpException.securityViolation(
            'CLI flag "--workspace" must specify a non-empty directory path.',
          );
        }
      }
    }

    final selected =
        explicitWorkspace ??
        resolveDefaultWorkspacePath(
          environment: env,
          isWindows: windows,
          isMacOS: macOS,
        );

    if (windows == Platform.isWindows) {
      return WorkspacePathGuard(
        workspaceRoot: selected,
        environment: env,
        isWindows: windows,
        isMacOS: macOS,
      ).canonicalRootPath;
    }

    _assertNotForbiddenRootString(
      selected,
      environment: env,
      isWindows: windows,
    );
    return _normalizeLexicalPath(selected, isWindows: windows);
  }

  /// Resolves [rawPath] strictly within [canonicalRootPath], canonicalizing
  /// existing ancestors with `resolveSymbolicLinksSync()` and rejecting any
  /// symlink at the final path component.
  String resolvePath(String rawPath, {bool allowRoot = false}) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      throw const McpException.securityViolation('Path must not be empty.');
    }
    if (trimmed.contains('\x00')) {
      throw McpException.securityViolation(
        'Null byte rejected in path: $rawPath',
      );
    }

    final unified = trimmed.replaceAll('\\', '/');
    if (!_isWindows && RegExp(r'^[A-Za-z]:').hasMatch(unified)) {
      throw McpException.securityViolation(
        'Path violates workspace sandbox: $rawPath',
      );
    }

    final segments = unified.split('/');
    for (final seg in segments) {
      if (seg == '..') {
        throw McpException.securityViolation(
          'Path traversal sequence rejected: $rawPath',
        );
      }
    }

    final isAbs = _isAbsolutePath(trimmed, isWindows: _isWindows);
    final resolved = isAbs
        ? _resolveAbsoluteCandidate(
            trimmed,
            rawPath: rawPath,
            allowRoot: allowRoot,
          )
        : _resolveRelativeCandidate(
            segments,
            rawPath: rawPath,
            allowRoot: allowRoot,
          );

    if (allowRoot &&
        _pathsEqual(resolved, canonicalRootPath, isWindows: _isWindows)) {
      return canonicalRootPath;
    }
    if (!_isStrictlyInsideRoot(resolved)) {
      throw McpException.securityViolation(
        'Resolved path escapes workspace sandbox: $rawPath',
      );
    }
    return resolved;
  }

  /// Resolves [rawPath] to a sandboxed [File] inside the workspace.
  File resolveFile(String rawPath) {
    return File(resolvePath(rawPath, allowRoot: false));
  }

  /// Resolves [rawPath] to a sandboxed [Directory] inside the workspace.
  Directory resolveDirectory(String rawPath, {bool allowRoot = false}) {
    return Directory(resolvePath(rawPath, allowRoot: allowRoot));
  }

  /// Resolves [rawPath] and returns a clean POSIX-normalized workspace-relative
  /// path (e.g. `scripts/demo.tndsl`). Rejects workspace root and any symlink
  /// or escape vector.
  String resolveRelativePath(String rawPath) {
    final canonicalTarget = resolvePath(rawPath, allowRoot: false);
    final sep = Platform.pathSeparator;
    final prefix = canonicalRootPath.endsWith(sep)
        ? canonicalRootPath
        : '$canonicalRootPath$sep';
    final rel = canonicalTarget.substring(prefix.length);
    return rel.replaceAll('\\', '/');
  }

  String _resolveRelativeCandidate(
    List<String> unifiedSegments, {
    required String rawPath,
    required bool allowRoot,
  }) {
    final cleanSegments = <String>[];
    for (final seg in unifiedSegments) {
      if (seg.isEmpty || seg == '.') continue;
      cleanSegments.add(seg);
    }

    if (cleanSegments.isEmpty) {
      if (allowRoot) return canonicalRootPath;
      throw const McpException.securityViolation(
        'Operating directly on workspace root is not allowed.',
      );
    }

    final sep = Platform.pathSeparator;
    var current = canonicalRootPath;
    for (var i = 0; i < cleanSegments.length; i++) {
      final seg = cleanSegments[i];
      final isLast = i == cleanSegments.length - 1;
      final next = '$current$sep$seg';
      final entityType = FileSystemEntity.typeSync(next, followLinks: false);

      if (entityType == FileSystemEntityType.notFound) {
        final remaining = cleanSegments.sublist(i).join(sep);
        return '$current$sep$remaining';
      }

      if (entityType == FileSystemEntityType.link) {
        if (isLast) {
          throw McpException.securityViolation(
            'Symbolic link is not allowed at target path: $rawPath',
          );
        }
        final targetType = FileSystemEntity.typeSync(next, followLinks: true);
        if (targetType == FileSystemEntityType.notFound) {
          throw McpException.securityViolation(
            'Dangling symbolic link rejected in path: $rawPath',
          );
        }
        if (targetType == FileSystemEntityType.file) {
          throw McpException.securityViolation(
            'Intermediate path component is a file, not a directory: $rawPath',
          );
        }
        final String resolvedDir;
        try {
          resolvedDir = Directory(next).resolveSymbolicLinksSync();
        } on FileSystemException catch (e) {
          throw McpException.securityViolation(
            'Failed to resolve symbolic link in path "$rawPath": ${e.message}',
          );
        }
        final normalizedDir = _stripTrailingSeparators(
          resolvedDir,
          isWindows: _isWindows,
        );
        if (!_isStrictlyInsideRoot(normalizedDir) &&
            !_pathsEqual(
              normalizedDir,
              canonicalRootPath,
              isWindows: _isWindows,
            )) {
          throw McpException.securityViolation(
            'Resolved path escapes workspace sandbox: $rawPath',
          );
        }
        current = normalizedDir;
        continue;
      }

      if (entityType == FileSystemEntityType.file && !isLast) {
        throw McpException.securityViolation(
          'Intermediate path component is a file, not a directory: $rawPath',
        );
      }

      current = next;
    }

    return current;
  }

  String _resolveAbsoluteCandidate(
    String trimmedAbs, {
    required String rawPath,
    required bool allowRoot,
  }) {
    final normalizedAbs = _normalizeLexicalPath(
      File(trimmedAbs).absolute.path,
      isWindows: _isWindows,
    );

    if (_pathsEqual(normalizedAbs, canonicalRootPath, isWindows: _isWindows) ||
        _pathsEqual(normalizedAbs, _lexicalRootPath, isWindows: _isWindows)) {
      if (allowRoot) return canonicalRootPath;
      throw const McpException.securityViolation(
        'Operating directly on workspace root is not allowed.',
      );
    }

    final leafType = FileSystemEntity.typeSync(
      normalizedAbs,
      followLinks: false,
    );
    if (leafType == FileSystemEntityType.link) {
      throw McpException.securityViolation(
        'Symbolic link is not allowed at target path: $rawPath',
      );
    }

    final sep = Platform.pathSeparator;
    var probe = normalizedAbs;
    final trailing = <String>[];
    while (FileSystemEntity.typeSync(probe, followLinks: false) ==
        FileSystemEntityType.notFound) {
      final parent = Directory(probe).parent.path;
      if (parent == probe) break;
      final lastSep = probe.lastIndexOf(sep);
      if (lastSep >= 0 && lastSep + 1 < probe.length) {
        trailing.add(probe.substring(lastSep + 1));
      }
      probe = parent;
    }

    final probeLinkType = FileSystemEntity.typeSync(probe, followLinks: false);
    if (probeLinkType == FileSystemEntityType.link &&
        FileSystemEntity.typeSync(probe, followLinks: true) ==
            FileSystemEntityType.notFound) {
      throw McpException.securityViolation(
        'Dangling symbolic link rejected in path: $rawPath',
      );
    }

    String canonicalBase;
    final probeFollowed = FileSystemEntity.typeSync(probe, followLinks: true);
    if (probeFollowed != FileSystemEntityType.notFound) {
      try {
        canonicalBase = probeFollowed == FileSystemEntityType.file
            ? File(probe).resolveSymbolicLinksSync()
            : Directory(probe).resolveSymbolicLinksSync();
      } on FileSystemException catch (e) {
        throw McpException.securityViolation(
          'Failed to resolve symbolic link in path "$rawPath": ${e.message}',
        );
      }
    } else {
      canonicalBase = probe;
    }

    canonicalBase = _stripTrailingSeparators(
      canonicalBase,
      isWindows: _isWindows,
    );
    final canonicalTarget = trailing.isEmpty
        ? canonicalBase
        : '$canonicalBase$sep${trailing.reversed.join(sep)}';

    if (allowRoot &&
        _pathsEqual(
          canonicalTarget,
          canonicalRootPath,
          isWindows: _isWindows,
        )) {
      return canonicalRootPath;
    }
    if (!_isStrictlyInsideRoot(canonicalTarget)) {
      throw McpException.securityViolation(
        'Resolved path escapes workspace sandbox: $rawPath',
      );
    }
    return canonicalTarget;
  }

  bool _isStrictlyInsideRoot(String candidatePath) {
    final sep = Platform.pathSeparator;
    final rootPrefix = canonicalRootPath.endsWith(sep)
        ? canonicalRootPath
        : '$canonicalRootPath$sep';
    if (_isWindows) {
      return candidatePath.toLowerCase().startsWith(rootPrefix.toLowerCase());
    }
    return candidatePath.startsWith(rootPrefix);
  }

  static ({String canonicalRoot, String lexicalRoot})
  _validateAndCanonicalizeWorkspaceRoot(
    String rawRoot, {
    required Map<String, String> environment,
    required bool isWindows,
  }) {
    final trimmed = rawRoot.trim();
    if (trimmed.isEmpty || trimmed.contains('\x00')) {
      throw const McpException.securityViolation(
        'Workspace root must not be empty or contain null bytes.',
      );
    }

    _assertNotForbiddenRootString(
      trimmed,
      environment: environment,
      isWindows: isWindows,
    );

    final lexicalRoot = _normalizeLexicalPath(
      Directory(trimmed).absolute.path,
      isWindows: isWindows,
    );

    _assertNotForbiddenRootString(
      lexicalRoot,
      environment: environment,
      isWindows: isWindows,
    );

    final linkType = FileSystemEntity.typeSync(lexicalRoot, followLinks: false);
    final followedType = FileSystemEntity.typeSync(
      lexicalRoot,
      followLinks: true,
    );
    if (linkType == FileSystemEntityType.link &&
        followedType == FileSystemEntityType.notFound) {
      throw McpException.securityViolation(
        'Workspace root cannot be a dangling symbolic link: $rawRoot',
      );
    }
    if (followedType == FileSystemEntityType.file) {
      throw McpException.securityViolation(
        'Workspace root must be a directory, not a file: $rawRoot',
      );
    }

    final canonicalRoot = _canonicalizePathWithAncestors(
      lexicalRoot,
      isWindows: isWindows,
    );

    _assertNotForbiddenCanonicalRoot(
      canonicalRoot,
      environment: environment,
      isWindows: isWindows,
    );

    return (canonicalRoot: canonicalRoot, lexicalRoot: lexicalRoot);
  }

  static String _canonicalizePathWithAncestors(
    String lexicalPath, {
    required bool isWindows,
  }) {
    final sep = isWindows ? r'\' : '/';
    var probe = lexicalPath;
    final trailing = <String>[];
    while (FileSystemEntity.typeSync(probe, followLinks: false) ==
        FileSystemEntityType.notFound) {
      final parent = Directory(probe).parent.path;
      if (parent == probe) break;
      final lastSep = probe.lastIndexOf(sep);
      if (lastSep >= 0 && lastSep + 1 < probe.length) {
        trailing.add(probe.substring(lastSep + 1));
      }
      probe = parent;
    }

    final probeLinkType = FileSystemEntity.typeSync(probe, followLinks: false);
    if (probeLinkType == FileSystemEntityType.link &&
        FileSystemEntity.typeSync(probe, followLinks: true) ==
            FileSystemEntityType.notFound) {
      throw McpException.securityViolation(
        'Workspace root contains a dangling symbolic link: $lexicalPath',
      );
    }

    var canonicalBase = probe;
    if (FileSystemEntity.typeSync(probe, followLinks: true) !=
        FileSystemEntityType.notFound) {
      try {
        canonicalBase = Directory(probe).resolveSymbolicLinksSync();
      } on FileSystemException catch (e) {
        throw McpException.securityViolation(
          'Failed to canonicalize workspace root "$lexicalPath": ${e.message}',
        );
      }
    }

    canonicalBase = _stripTrailingSeparators(
      canonicalBase,
      isWindows: isWindows,
    );
    if (trailing.isEmpty) {
      return canonicalBase;
    }
    return '$canonicalBase$sep${trailing.reversed.join(sep)}';
  }

  static void _assertNotForbiddenRootString(
    String path, {
    required Map<String, String> environment,
    required bool isWindows,
  }) {
    final normalized = _normalizeLexicalPath(path, isWindows: isWindows);
    if (normalized.isEmpty ||
        _isFilesystemRoot(normalized, isWindows: isWindows)) {
      throw McpException.securityViolation(
        'Refusing to use filesystem root as MCP workspace: "$path".',
      );
    }

    for (final homeVar in const ['HOME', 'USERPROFILE']) {
      final rawHome = environment[homeVar]?.trim() ?? '';
      if (rawHome.isEmpty) continue;
      final normalizedHome = _normalizeLexicalPath(
        rawHome,
        isWindows: isWindows,
      );
      if (_pathsEqual(normalized, normalizedHome, isWindows: isWindows)) {
        throw McpException.securityViolation(
          'Refusing to use user home directory ($homeVar) as MCP workspace: "$path".',
        );
      }
    }
  }

  static void _assertNotForbiddenCanonicalRoot(
    String canonicalPath, {
    required Map<String, String> environment,
    required bool isWindows,
  }) {
    if (canonicalPath.isEmpty ||
        _isFilesystemRoot(canonicalPath, isWindows: isWindows)) {
      throw McpException.securityViolation(
        'Refusing to use filesystem root as MCP workspace: "$canonicalPath".',
      );
    }

    for (final homeVar in const ['HOME', 'USERPROFILE']) {
      final rawHome = environment[homeVar]?.trim() ?? '';
      if (rawHome.isEmpty) continue;
      final normalizedHome = _normalizeLexicalPath(
        rawHome,
        isWindows: isWindows,
      );
      final canonicalHome =
          FileSystemEntity.typeSync(normalizedHome, followLinks: true) !=
              FileSystemEntityType.notFound
          ? _canonicalizePathWithAncestors(normalizedHome, isWindows: isWindows)
          : normalizedHome;
      if (_pathsEqual(canonicalPath, normalizedHome, isWindows: isWindows) ||
          _pathsEqual(canonicalPath, canonicalHome, isWindows: isWindows)) {
        throw McpException.securityViolation(
          'Refusing to use user home directory ($homeVar) as MCP workspace: "$canonicalPath".',
        );
      }
    }
  }

  static bool _isAbsolutePath(String p, {required bool isWindows}) {
    if (p.startsWith('/') || p.startsWith(r'\')) return true;
    return isWindows && p.length >= 2 && p[1] == ':';
  }

  static bool _isFilesystemRoot(String normalized, {required bool isWindows}) {
    if (normalized == '/' || normalized == r'\') return true;
    if (isWindows && RegExp(r'^[A-Za-z]:\\?$').hasMatch(normalized)) {
      return true;
    }
    return false;
  }

  static bool _pathsEqual(String a, String b, {required bool isWindows}) {
    return isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;
  }

  static String _stripTrailingSeparators(
    String path, {
    required bool isWindows,
  }) {
    var result = path;
    while (result.length > 1 &&
        (result.endsWith('/') || result.endsWith(r'\'))) {
      if (isWindows && RegExp(r'^[A-Za-z]:\\$').hasMatch(result)) {
        break;
      }
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static String _normalizeLexicalPath(String input, {required bool isWindows}) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';

    final sep = isWindows ? r'\' : '/';
    final unified = trimmed.replaceAll('/', sep).replaceAll(r'\', sep);

    String prefix = '';
    String body = unified;
    var isAbsolute = false;

    if (isWindows && RegExp(r'^[A-Za-z]:').hasMatch(unified)) {
      prefix = '${unified.substring(0, 2)}\\';
      body = unified.substring(2);
      isAbsolute = true;
    } else if (unified.startsWith(sep)) {
      prefix = sep;
      body = unified.substring(1);
      isAbsolute = true;
    }

    final stack = <String>[];
    for (final seg in body.split(sep)) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (stack.isNotEmpty && stack.last != '..') {
          stack.removeLast();
        } else if (!isAbsolute) {
          stack.add('..');
        }
      } else {
        stack.add(seg);
      }
    }

    if (!isAbsolute) {
      return stack.join(sep);
    }
    if (stack.isEmpty) {
      return prefix;
    }
    return '$prefix${stack.join(sep)}';
  }
}
