import 'dart:io';

class ReleaseAuditSummary {
  const ReleaseAuditSummary({
    required this.dartFileCount,
    required this.flutterTestLeakFiles,
    required this.partDirectiveFiles,
  });

  final int dartFileCount;
  final List<String> flutterTestLeakFiles;
  final List<String> partDirectiveFiles;

  bool get isClean =>
      flutterTestLeakFiles.isEmpty && partDirectiveFiles.isEmpty;
}

/// Final release readiness audit scanning `lib/` for forbidden test-only
/// environment checks and `part`/`part of` directives.
class ReleaseReadinessAudit {
  const ReleaseReadinessAudit._();

  static final RegExp _forbiddenTestEnvRegex = RegExp(
    'FLUTTER_'
    'TEST',
  );

  static ReleaseAuditSummary scanLibDirectory([String rootPath = 'lib']) {
    final dir = Directory(rootPath);
    if (!dir.existsSync()) {
      return const ReleaseAuditSummary(
        dartFileCount: 0,
        flutterTestLeakFiles: [],
        partDirectiveFiles: [],
      );
    }

    var count = 0;
    final leaks = <String>[];
    final parts = <String>[];
    final partRegex = RegExp(r'^\s*part(\s+of)?\s+', multiLine: true);

    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      count++;
      final content = entity.readAsStringSync();
      if (_forbiddenTestEnvRegex.hasMatch(content)) {
        leaks.add(entity.path);
      }
      if (partRegex.hasMatch(content)) {
        parts.add(entity.path);
      }
    }

    return ReleaseAuditSummary(
      dartFileCount: count,
      flutterTestLeakFiles: leaks,
      partDirectiveFiles: parts,
    );
  }
}
