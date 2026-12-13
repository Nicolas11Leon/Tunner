/// Canonical logical path inside a Tunner workspace.
///
/// A leading slash is a virtual workspace-root marker, never a host path.
class WorkspaceRelativePath {
  final String value;

  WorkspaceRelativePath._(this.value);

  factory WorkspaceRelativePath.parse(String input, {bool allowRoot = false}) {
    final portable = input.replaceAll('\\', '/');
    if (portable.startsWith('//') ||
        RegExp(r'^[A-Za-z]:').hasMatch(portable) ||
        portable.contains('\x00')) {
      throw ArgumentError.value(input, 'input', 'Invalid workspace path');
    }
    final segments = <String>[];
    for (final segment in portable.split('/')) {
      if (segment.isEmpty) continue;
      if (segment == '.' || segment == '..') {
        throw ArgumentError.value(input, 'input', 'Traversal is not allowed');
      }
      segments.add(segment);
    }
    if (segments.isEmpty && !allowRoot) {
      throw ArgumentError.value(
        input,
        'input',
        'Workspace root is not allowed',
      );
    }
    return WorkspaceRelativePath._(segments.isEmpty ? '' : segments.join('/'));
  }

  String get rooted => value.isEmpty ? '/' : '/$value';

  @override
  String toString() => value;
}
