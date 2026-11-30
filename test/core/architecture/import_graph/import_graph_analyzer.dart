import 'dart:io';

/// Kind of Dart library directive that creates a dependency edge.
enum DirectiveKind { import, export, part }

/// Architectural layer derived from a file's normalized path under `lib/`.
enum ArchitectureLayer {
  domain,
  data,
  infrastructure,
  presentation,
  mcp,
  app,
  other,
}

/// Identifiers for architectural boundary rules enforced by the graph analyzer.
enum ArchitectureRuleId { domainPurity, coreIsolation, presentationBoundary }

/// Raw directive extracted from a Dart source file before path resolution.
class ParsedDirective {
  const ParsedDirective({
    required this.kind,
    required this.rawUri,
    required this.line,
    this.isConditional = false,
  });

  final DirectiveKind kind;
  final String rawUri;
  final int line;
  final bool isConditional;

  @override
  String toString() => '${kind.name}($rawUri)@L$line';
}

/// Resolved dependency edge originating from a Dart file under `lib/`.
class ImportEdge {
  const ImportEdge({
    required this.fromFile,
    required this.target,
    required this.isExternal,
    required this.kind,
    required this.line,
    required this.rawUri,
  });

  /// Normalized POSIX path relative to `lib/` (e.g. `features/tuner/domain/note_entity.dart`).
  final String fromFile;

  /// Normalized POSIX path relative to `lib/` for internal edges, or raw URI for external edges.
  final String target;

  final bool isExternal;
  final DirectiveKind kind;
  final int line;
  final String rawUri;

  @override
  String toString() => '$fromFile -> $target (${kind.name}, line $line)';
}

/// Node in the import graph representing a single `.dart` file under `lib/`.
class DartFileNode {
  const DartFileNode({
    required this.path,
    required this.layer,
    required this.module,
    required this.edges,
  });

  final String path;
  final ArchitectureLayer layer;
  final String module;
  final List<ImportEdge> edges;
}

/// Boundary rule violation discovered on an [ImportEdge].
class ArchitectureViolation {
  const ArchitectureViolation({
    required this.rule,
    required this.fromFile,
    required this.target,
    required this.kind,
    required this.line,
    required this.reason,
  });

  final ArchitectureRuleId rule;
  final String fromFile;
  final String target;
  final DirectiveKind kind;
  final int line;
  final String reason;

  /// Line-independent canonical identifier used for allowlist matching.
  String get key => '${rule.name}:$fromFile->$target';

  @override
  String toString() =>
      '[${rule.name}] $fromFile:$line -> $target (${kind.name}): $reason';
}

/// Non-trivial Strongly Connected Component detected by Tarjan's algorithm.
class SccCycle {
  SccCycle(List<String> members)
    : members = List<String>.unmodifiable([...members]..sort());

  final List<String> members;

  /// Deterministic canonical key for allowlist matching.
  String get canonicalKey => members.join(' <-> ');

  int get size => members.length;

  @override
  String toString() => 'SCC(${members.length}): ${members.join(' <-> ')}';
}

/// Complete analysis snapshot of a Dart `lib/` directory.
class ImportGraphReport {
  const ImportGraphReport({
    required this.files,
    required this.violations,
    required this.fileSccs,
    required this.featureSccs,
    required this.moduleSccs,
  });

  final Map<String, DartFileNode> files;
  final List<ArchitectureViolation> violations;
  final List<SccCycle> fileSccs;
  final List<SccCycle> featureSccs;
  final List<SccCycle> moduleSccs;
}

/// Static analyzer that parses Dart directives under `lib/` and evaluates
/// Clean Architecture boundaries and Strongly Connected Components (Tarjan).
class ImportGraphAnalyzer {
  const ImportGraphAnalyzer({this.packageName = 'tunner'});

  final String packageName;

  /// Analyzes all `.dart` files under [libDirectory].
  ImportGraphReport analyzeDirectory(Directory libDirectory) {
    if (!libDirectory.existsSync()) {
      throw ArgumentError('Directory does not exist: ${libDirectory.path}');
    }

    final rootPath = _toPosix(libDirectory.absolute.path);
    final dartFiles =
        libDirectory
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    final nodes = <String, DartFileNode>{};
    for (final file in dartFiles) {
      final absPath = _toPosix(file.absolute.path);
      final relPath = _relativeToRoot(absPath, rootPath);
      final source = file.readAsStringSync();
      final directives = parseDartDirectives(source);

      final edges = <ImportEdge>[];
      for (final directive in directives) {
        final resolved = resolveUri(
          fromFile: relPath,
          rawUri: directive.rawUri,
        );
        edges.add(
          ImportEdge(
            fromFile: relPath,
            target: resolved.target,
            isExternal: resolved.isExternal,
            kind: directive.kind,
            line: directive.line,
            rawUri: directive.rawUri,
          ),
        );
      }

      nodes[relPath] = DartFileNode(
        path: relPath,
        layer: classifyLayer(relPath),
        module: classifyModule(relPath),
        edges: List<ImportEdge>.unmodifiable(edges),
      );
    }

    final violations = _evaluateRules(nodes);
    final fileAdj = _buildFileAdjacency(nodes);
    final featureAdj = _buildFeatureAdjacency(nodes);
    final moduleAdj = _buildModuleAdjacency(nodes);

    return ImportGraphReport(
      files: Map<String, DartFileNode>.unmodifiable(nodes),
      violations: List<ArchitectureViolation>.unmodifiable(violations),
      fileSccs: List<SccCycle>.unmodifiable(
        computeStronglyConnectedComponents(fileAdj),
      ),
      featureSccs: List<SccCycle>.unmodifiable(
        computeStronglyConnectedComponents(featureAdj),
      ),
      moduleSccs: List<SccCycle>.unmodifiable(
        computeStronglyConnectedComponents(moduleAdj),
      ),
    );
  }

  /// Classifies a POSIX path relative to `lib/` into an [ArchitectureLayer].
  static ArchitectureLayer classifyLayer(String posixLibPath) {
    final segments = posixLibPath.split('/');
    if (posixLibPath == 'main.dart' ||
        (segments.isNotEmpty && segments.first == 'app')) {
      return ArchitectureLayer.app;
    }
    if (segments.isNotEmpty && segments.first == 'mcp') {
      return ArchitectureLayer.mcp;
    }
    if (segments.contains('domain')) {
      return ArchitectureLayer.domain;
    }
    if (segments.contains('data')) {
      return ArchitectureLayer.data;
    }
    if (segments.contains('infrastructure')) {
      return ArchitectureLayer.infrastructure;
    }
    if (segments.contains('presentation')) {
      return ArchitectureLayer.presentation;
    }
    if (posixLibPath == 'features/tuner_screen.dart' ||
        posixLibPath == 'features/tuner_viewmodel.dart') {
      return ArchitectureLayer.presentation;
    }
    return ArchitectureLayer.other;
  }

  /// Classifies a POSIX path relative to `lib/` into a logical module:
  /// `core/<submodule>`, `features/<feature>`, `mcp`, `app`, or `other`.
  static String classifyModule(String posixLibPath) {
    final segments = posixLibPath.split('/');
    if (posixLibPath == 'main.dart' ||
        (segments.isNotEmpty && segments.first == 'app')) {
      return 'app';
    }
    if (segments.isNotEmpty && segments.first == 'mcp') {
      return 'mcp';
    }
    if (segments.first == 'core' && segments.length >= 2) {
      return 'core/${segments[1]}';
    }
    if (segments.first == 'features') {
      if (posixLibPath == 'features/tuner_screen.dart' ||
          posixLibPath == 'features/tuner_viewmodel.dart') {
        return 'features/tuner';
      }
      if (segments.length >= 2 && !segments[1].endsWith('.dart')) {
        return 'features/${segments[1]}';
      }
      return 'features';
    }
    return 'other';
  }

  /// Resolves a raw directive URI relative to [fromFile] into either an
  /// external URI or a normalized POSIX path relative to `lib/`.
  ({String target, bool isExternal}) resolveUri({
    required String fromFile,
    required String rawUri,
  }) {
    final cleaned = rawUri.replaceAll('\\', '/').trim();
    if (cleaned.startsWith('dart:')) {
      return (target: cleaned, isExternal: true);
    }
    if (cleaned.startsWith('package:')) {
      final prefix = 'package:$packageName/';
      if (cleaned.startsWith(prefix)) {
        final internal = _normalizePosixSegments(
          cleaned.substring(prefix.length).split('/'),
        );
        return (target: internal, isExternal: false);
      }
      return (target: cleaned, isExternal: true);
    }

    final fromParts = fromFile.split('/');
    final baseDirParts = fromParts.length > 1
        ? fromParts.sublist(0, fromParts.length - 1)
        : <String>[];
    final targetParts = <String>[...baseDirParts, ...cleaned.split('/')];
    return (target: _normalizePosixSegments(targetParts), isExternal: false);
  }

  /// Parses all `import`, `export`, and `part` directives from Dart [source],
  /// supporting single/double quotes, multiline directives, conditional `if (...)`
  /// URIs, and ignoring comments, strings in declarations, and `part of`.
  static List<ParsedDirective> parseDartDirectives(String source) {
    final tokens = _tokenizeDart(source);
    final directives = <ParsedDirective>[];

    var depth = 0;
    var i = 0;
    while (i < tokens.length) {
      final token = tokens[i];
      if (token.type == _TokenType.openGroup) {
        depth++;
        i++;
        continue;
      }
      if (token.type == _TokenType.closeGroup) {
        if (depth > 0) depth--;
        i++;
        continue;
      }

      if (depth == 0 &&
          token.type == _TokenType.word &&
          (token.value == 'import' ||
              token.value == 'export' ||
              token.value == 'part')) {
        if (i + 1 < tokens.length && tokens[i + 1].type == _TokenType.string) {
          final kind = switch (token.value) {
            'import' => DirectiveKind.import,
            'export' => DirectiveKind.export,
            'part' => DirectiveKind.part,
            _ => DirectiveKind.import,
          };

          final primaryToken = tokens[i + 1];
          directives.add(
            ParsedDirective(
              kind: kind,
              rawUri: primaryToken.value,
              line: token.line,
            ),
          );

          var j = i + 2;
          var localDepth = 0;
          while (j < tokens.length) {
            final current = tokens[j];
            if (current.type == _TokenType.openGroup) {
              localDepth++;
              j++;
              continue;
            }
            if (current.type == _TokenType.closeGroup) {
              if (localDepth > 0) {
                localDepth--;
                j++;
                continue;
              }
              break;
            }
            if (localDepth == 0 && current.type == _TokenType.semicolon) {
              j++;
              break;
            }
            if (localDepth == 0 &&
                current.type == _TokenType.word &&
                current.value == 'if') {
              // Skip `if (condition)` and capture the conditional URI literal.
              var k = j + 1;
              if (k < tokens.length && tokens[k].value == '(') {
                var parenCount = 0;
                while (k < tokens.length) {
                  if (tokens[k].value == '(') parenCount++;
                  if (tokens[k].value == ')') {
                    parenCount--;
                    if (parenCount == 0) {
                      k++;
                      break;
                    }
                  }
                  k++;
                }
                if (k < tokens.length && tokens[k].type == _TokenType.string) {
                  directives.add(
                    ParsedDirective(
                      kind: kind,
                      rawUri: tokens[k].value,
                      line: tokens[k].line,
                      isConditional: true,
                    ),
                  );
                  j = k + 1;
                  continue;
                }
              }
            }
            j++;
          }
          i = j;
          continue;
        }
      }

      i++;
    }

    return directives;
  }

  /// Computes all non-trivial Strongly Connected Components using Tarjan's
  /// algorithm. An SCC is non-trivial when it has more than one node or a
  /// single node with a self-loop.
  static List<SccCycle> computeStronglyConnectedComponents(
    Map<String, Set<String>> adjacency,
  ) {
    final allNodes = <String>{
      ...adjacency.keys,
      for (final targets in adjacency.values) ...targets,
    }.toList()..sort();

    var currentIndex = 0;
    final indices = <String, int>{};
    final lowlink = <String, int>{};
    final stack = <String>[];
    final onStack = <String>{};
    final sccs = <SccCycle>[];

    void strongConnect(String v) {
      indices[v] = currentIndex;
      lowlink[v] = currentIndex;
      currentIndex++;
      stack.add(v);
      onStack.add(v);

      final neighbors = (adjacency[v]?.toList() ?? <String>[])..sort();
      for (final w in neighbors) {
        if (!indices.containsKey(w)) {
          strongConnect(w);
          final lowW = lowlink[w]!;
          if (lowW < lowlink[v]!) {
            lowlink[v] = lowW;
          }
        } else if (onStack.contains(w)) {
          final idxW = indices[w]!;
          if (idxW < lowlink[v]!) {
            lowlink[v] = idxW;
          }
        }
      }

      if (lowlink[v] == indices[v]) {
        final component = <String>[];
        while (true) {
          final w = stack.removeLast();
          onStack.remove(w);
          component.add(w);
          if (w == v) break;
        }
        final hasSelfLoop = adjacency[v]?.contains(v) ?? false;
        if (component.length > 1 || hasSelfLoop) {
          sccs.add(SccCycle(component));
        }
      }
    }

    for (final node in allNodes) {
      if (!indices.containsKey(node)) {
        strongConnect(node);
      }
    }

    sccs.sort((a, b) {
      final cmp = b.size.compareTo(a.size);
      return cmp != 0 ? cmp : a.canonicalKey.compareTo(b.canonicalKey);
    });
    return sccs;
  }

  List<ArchitectureViolation> _evaluateRules(Map<String, DartFileNode> nodes) {
    final violations = <ArchitectureViolation>[];
    final sortedPaths = nodes.keys.toList()..sort();

    for (final path in sortedPaths) {
      final node = nodes[path]!;
      for (final edge in node.edges) {
        // 1. Domain purity rule.
        if (node.layer == ArchitectureLayer.domain) {
          final reason = _checkDomainPurity(edge, nodes);
          if (reason != null) {
            violations.add(
              ArchitectureViolation(
                rule: ArchitectureRuleId.domainPurity,
                fromFile: edge.fromFile,
                target: edge.target,
                kind: edge.kind,
                line: edge.line,
                reason: reason,
              ),
            );
          }
        }

        // 2. Core isolation rule.
        if (node.path.startsWith('core/') && !edge.isExternal) {
          if (edge.target.startsWith('features/') ||
              edge.target.startsWith('mcp/') ||
              edge.target.startsWith('app/') ||
              edge.target == 'main.dart') {
            violations.add(
              ArchitectureViolation(
                rule: ArchitectureRuleId.coreIsolation,
                fromFile: edge.fromFile,
                target: edge.target,
                kind: edge.kind,
                line: edge.line,
                reason: 'core/ must not depend on ${edge.target}',
              ),
            );
          }
        }

        // 3. Presentation boundary rule (no direct data/ or infrastructure/).
        if (node.layer == ArchitectureLayer.presentation && !edge.isExternal) {
          final targetLayer =
              nodes[edge.target]?.layer ?? classifyLayer(edge.target);
          if (targetLayer == ArchitectureLayer.data ||
              targetLayer == ArchitectureLayer.infrastructure) {
            violations.add(
              ArchitectureViolation(
                rule: ArchitectureRuleId.presentationBoundary,
                fromFile: edge.fromFile,
                target: edge.target,
                kind: edge.kind,
                line: edge.line,
                reason:
                    'presentation/ must not depend directly on ${targetLayer.name}/',
              ),
            );
          }
        }
      }
    }

    return violations;
  }

  String? _checkDomainPurity(ImportEdge edge, Map<String, DartFileNode> nodes) {
    if (edge.isExternal) {
      if (edge.target == 'dart:ui' ||
          edge.target == 'dart:io' ||
          edge.target == 'dart:ffi' ||
          edge.target == 'dart:isolate') {
        return 'domain/ must not depend on ${edge.target}';
      }
      if (edge.target == 'package:flutter' ||
          edge.target.startsWith('package:flutter/') ||
          edge.target.startsWith('package:flutter_')) {
        return 'domain/ must not depend on Flutter (${edge.target})';
      }
      return null;
    }

    final targetLayer = nodes[edge.target]?.layer ?? classifyLayer(edge.target);
    switch (targetLayer) {
      case ArchitectureLayer.data:
      case ArchitectureLayer.infrastructure:
      case ArchitectureLayer.presentation:
      case ArchitectureLayer.mcp:
      case ArchitectureLayer.app:
        return 'domain/ must not depend on ${targetLayer.name}/';
      case ArchitectureLayer.domain:
      case ArchitectureLayer.other:
        return null;
    }
  }

  Map<String, Set<String>> _buildFileAdjacency(
    Map<String, DartFileNode> nodes,
  ) {
    final adj = <String, Set<String>>{};
    for (final node in nodes.values) {
      final targets = adj.putIfAbsent(node.path, () => <String>{});
      for (final edge in node.edges) {
        if (!edge.isExternal && nodes.containsKey(edge.target)) {
          targets.add(edge.target);
        }
      }
    }
    return adj;
  }

  Map<String, Set<String>> _buildFeatureAdjacency(
    Map<String, DartFileNode> nodes,
  ) {
    final adj = <String, Set<String>>{};
    for (final node in nodes.values) {
      if (!node.module.startsWith('features/')) continue;
      final targets = adj.putIfAbsent(node.module, () => <String>{});
      for (final edge in node.edges) {
        if (edge.isExternal) continue;
        final targetModule =
            nodes[edge.target]?.module ?? classifyModule(edge.target);
        if (targetModule.startsWith('features/') &&
            targetModule != node.module) {
          targets.add(targetModule);
        }
      }
    }
    return adj;
  }

  Map<String, Set<String>> _buildModuleAdjacency(
    Map<String, DartFileNode> nodes,
  ) {
    final adj = <String, Set<String>>{};
    for (final node in nodes.values) {
      final targets = adj.putIfAbsent(node.module, () => <String>{});
      for (final edge in node.edges) {
        if (edge.isExternal) continue;
        final targetModule =
            nodes[edge.target]?.module ?? classifyModule(edge.target);
        if (targetModule != node.module) {
          targets.add(targetModule);
        }
      }
    }
    return adj;
  }

  static String _toPosix(String path) => path.replaceAll('\\', '/');

  static String _relativeToRoot(String absPosix, String rootPosix) {
    final prefix = rootPosix.endsWith('/') ? rootPosix : '$rootPosix/';
    if (absPosix.startsWith(prefix)) {
      return absPosix.substring(prefix.length);
    }
    return absPosix;
  }

  static String _normalizePosixSegments(List<String> rawSegments) {
    final stack = <String>[];
    for (final segment in rawSegments) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') {
        if (stack.isNotEmpty && stack.last != '..') {
          stack.removeLast();
        } else {
          stack.add(segment);
        }
      } else {
        stack.add(segment);
      }
    }
    return stack.join('/');
  }
}

enum _TokenType { word, string, openGroup, closeGroup, semicolon, other }

class _DartToken {
  const _DartToken(this.type, this.value, this.line);

  final _TokenType type;
  final String value;
  final int line;
}

List<_DartToken> _tokenizeDart(String source) {
  final tokens = <_DartToken>[];
  final length = source.length;
  var i = 0;
  var line = 1;

  bool isWordStart(int c) =>
      (c >= 65 && c <= 90) || // A-Z
      (c >= 97 && c <= 122) || // a-z
      c == 95 || // _
      c == 36; // $

  bool isWordPart(int c) => isWordStart(c) || (c >= 48 && c <= 57); // 0-9

  while (i < length) {
    final code = source.codeUnitAt(i);

    // Whitespace & newlines.
    if (code == 10) {
      line++;
      i++;
      continue;
    }
    if (code == 13 || code == 32 || code == 9) {
      i++;
      continue;
    }

    // Line comments: //
    if (code == 47 && i + 1 < length && source.codeUnitAt(i + 1) == 47) {
      i += 2;
      while (i < length && source.codeUnitAt(i) != 10) {
        i++;
      }
      continue;
    }

    // Block comments: /* ... */ (Dart supports nested block comments).
    if (code == 47 && i + 1 < length && source.codeUnitAt(i + 1) == 42) {
      i += 2;
      var commentDepth = 1;
      while (i < length && commentDepth > 0) {
        final c = source.codeUnitAt(i);
        if (c == 10) {
          line++;
          i++;
          continue;
        }
        if (c == 47 && i + 1 < length && source.codeUnitAt(i + 1) == 42) {
          commentDepth++;
          i += 2;
          continue;
        }
        if (c == 42 && i + 1 < length && source.codeUnitAt(i + 1) == 47) {
          commentDepth--;
          i += 2;
          continue;
        }
        i++;
      }
      continue;
    }

    // Raw string literals: r'...' / r"..." / r'''...''' / r"""..."""
    if (code == 114 &&
        i + 1 < length &&
        (source.codeUnitAt(i + 1) == 39 || source.codeUnitAt(i + 1) == 34)) {
      final strLine = line;
      final consumed = _consumeRawString(source, i, line);
      i = consumed.nextIndex;
      line = consumed.nextLine;
      tokens.add(_DartToken(_TokenType.string, consumed.value, strLine));
      continue;
    }

    // Standard string literals: '...' / "..." / '''...''' / """..."""
    if (code == 39 || code == 34) {
      final strLine = line;
      final consumed = _consumeStandardString(source, i, line);
      i = consumed.nextIndex;
      line = consumed.nextLine;
      tokens.add(_DartToken(_TokenType.string, consumed.value, strLine));
      continue;
    }

    // Grouping delimiters.
    if (code == 123 || code == 40 || code == 91) {
      tokens.add(
        _DartToken(_TokenType.openGroup, String.fromCharCode(code), line),
      );
      i++;
      continue;
    }
    if (code == 125 || code == 41 || code == 93) {
      tokens.add(
        _DartToken(_TokenType.closeGroup, String.fromCharCode(code), line),
      );
      i++;
      continue;
    }

    if (code == 59) {
      tokens.add(_DartToken(_TokenType.semicolon, ';', line));
      i++;
      continue;
    }

    // Identifiers / keywords.
    if (isWordStart(code)) {
      final start = i;
      final wordLine = line;
      i++;
      while (i < length && isWordPart(source.codeUnitAt(i))) {
        i++;
      }
      tokens.add(
        _DartToken(_TokenType.word, source.substring(start, i), wordLine),
      );
      continue;
    }

    tokens.add(_DartToken(_TokenType.other, String.fromCharCode(code), line));
    i++;
  }

  return tokens;
}

({String value, int nextIndex, int nextLine}) _consumeRawString(
  String source,
  int startIndex,
  int startLine,
) {
  final length = source.length;
  final quote = source.codeUnitAt(startIndex + 1);
  final isTriple =
      startIndex + 3 < length &&
      source.codeUnitAt(startIndex + 2) == quote &&
      source.codeUnitAt(startIndex + 3) == quote;
  var i = startIndex + (isTriple ? 4 : 2);
  var line = startLine;
  final buf = StringBuffer();

  while (i < length) {
    final c = source.codeUnitAt(i);
    if (c == 10) line++;
    if (isTriple) {
      if (c == quote &&
          i + 2 < length &&
          source.codeUnitAt(i + 1) == quote &&
          source.codeUnitAt(i + 2) == quote) {
        i += 3;
        break;
      }
    } else if (c == quote) {
      i++;
      break;
    }
    buf.writeCharCode(c);
    i++;
  }

  return (value: buf.toString(), nextIndex: i, nextLine: line);
}

({String value, int nextIndex, int nextLine}) _consumeStandardString(
  String source,
  int startIndex,
  int startLine,
) {
  final length = source.length;
  final quote = source.codeUnitAt(startIndex);
  final isTriple =
      startIndex + 2 < length &&
      source.codeUnitAt(startIndex + 1) == quote &&
      source.codeUnitAt(startIndex + 2) == quote;
  var i = startIndex + (isTriple ? 3 : 1);
  var line = startLine;
  final buf = StringBuffer();

  while (i < length) {
    final c = source.codeUnitAt(i);
    if (c == 10) line++;
    if (c == 92 && i + 1 < length) {
      final next = source.codeUnitAt(i + 1);
      if (next == 10) line++;
      buf.writeCharCode(next);
      i += 2;
      continue;
    }
    if (c == 36 && i + 1 < length && source.codeUnitAt(i + 1) == 123) {
      final skipped = _skipInterpolation(source, i + 2, line);
      i = skipped.nextIndex;
      line = skipped.nextLine;
      continue;
    }
    if (isTriple) {
      if (c == quote &&
          i + 2 < length &&
          source.codeUnitAt(i + 1) == quote &&
          source.codeUnitAt(i + 2) == quote) {
        i += 3;
        break;
      }
    } else if (c == quote) {
      i++;
      break;
    }
    buf.writeCharCode(c);
    i++;
  }

  return (value: buf.toString(), nextIndex: i, nextLine: line);
}

({int nextIndex, int nextLine}) _skipInterpolation(
  String source,
  int startIndex,
  int startLine,
) {
  final length = source.length;
  var i = startIndex;
  var line = startLine;
  var braceDepth = 1;

  while (i < length && braceDepth > 0) {
    final c = source.codeUnitAt(i);
    if (c == 10) {
      line++;
      i++;
      continue;
    }
    if (c == 114 &&
        i + 1 < length &&
        (source.codeUnitAt(i + 1) == 39 || source.codeUnitAt(i + 1) == 34)) {
      final consumed = _consumeRawString(source, i, line);
      i = consumed.nextIndex;
      line = consumed.nextLine;
      continue;
    }
    if (c == 39 || c == 34) {
      final consumed = _consumeStandardString(source, i, line);
      i = consumed.nextIndex;
      line = consumed.nextLine;
      continue;
    }
    if (c == 123) {
      braceDepth++;
    } else if (c == 125) {
      braceDepth--;
    }
    i++;
  }

  return (nextIndex: i, nextLine: line);
}
