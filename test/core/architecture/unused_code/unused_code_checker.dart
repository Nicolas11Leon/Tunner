import 'dart:convert';
import 'dart:io';

import '../import_graph/import_graph_analyzer.dart';

/// Lista de archivos de `lib/` que no se usan. Ruta fijada por el ADR 0368:
/// la prueba la lee tanto en la rama de trabajo como en la de destino.
const String unusedCodeListPath =
    'test/core/architecture/unused_code/unused_code_list.txt';

/// Punto de entrada de la app, relativo a `lib/`. Sin él no hay forma de saber
/// qué se usa, así que la comprobación se niega a correr.
const String _entryPointPath = 'main.dart';

/// Devuelve las rutas de `lib/` (relativas a `lib/`, con `/`, en orden) a las
/// que no se llega desde `lib/main.dart` ni desde los `.dart` de `bin/`.
///
/// Sigue las aristas `import`, `export` y `part`, y cada rama de un import
/// condicional. Un recorrido con lista de pendientes marca cada archivo una
/// sola vez, así que un ciclo entre archivos no hace que la búsqueda no termine.
List<String> findUnusedFiles(Directory repositoryRoot) {
  final libPath = '${repositoryRoot.path}/lib';
  final entry = File('$libPath/$_entryPointPath');
  if (!entry.existsSync()) {
    throw StateError(
      'No existe lib/$_entryPointPath en ${repositoryRoot.path}. '
      'Sin punto de entrada no se puede saber qué archivos se usan.',
    );
  }

  final report = const ImportGraphAnalyzer().analyzeDirectory(
    Directory(libPath),
  );

  final pending = <String>[
    _entryPointPath,
    ..._binEntryTargets(repositoryRoot),
  ];
  final reached = <String>{};
  while (pending.isNotEmpty) {
    final path = pending.removeLast();
    if (!reached.add(path)) continue;
    final node = report.files[path];
    if (node == null) continue;
    for (final edge in node.edges) {
      if (edge.isExternal) continue;
      if (!report.files.containsKey(edge.target)) continue;
      if (reached.contains(edge.target)) continue;
      pending.add(edge.target);
    }
  }

  return report.files.keys.where((path) => !reached.contains(path)).toList()
    ..sort();
}

/// Destinos internos de los `package:tunner/…` que importan los `.dart` de
/// `bin/`, ya resueltos con el mismo `resolveUri` del analizador.
List<String> _binEntryTargets(Directory repositoryRoot) {
  final binDirectory = Directory('${repositoryRoot.path}/bin');
  if (!binDirectory.existsSync()) return const <String>[];

  const analyzer = ImportGraphAnalyzer();
  final binFiles =
      binDirectory
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  final targets = <String>[];
  for (final file in binFiles) {
    final name = file.uri.pathSegments.last;
    final directives = ImportGraphAnalyzer.parseDartDirectives(
      file.readAsStringSync(),
    );
    for (final directive in directives) {
      // Solo los package: tienen sentido desde bin/; una ruta relativa de bin/
      // no apunta a lib/ y se ignora.
      if (!directive.rawUri.startsWith('package:')) continue;
      final resolved = analyzer.resolveUri(
        fromFile: 'bin/$name',
        rawUri: directive.rawUri,
      );
      if (!resolved.isExternal) targets.add(resolved.target);
    }
  }
  return targets;
}

/// Lee la lista de excepciones: una ruta por línea. Ignora las líneas vacías y
/// las que empiezan por `#`. `LineSplitter` acepta finales LF, CRLF y CR.
List<String> parseUnusedCodeList(String content) {
  final entries = <String>[];
  for (final raw in const LineSplitter().convert(content)) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    entries.add(line);
  }
  return entries;
}

/// Devuelve un mensaje por cada tipo de problema. Lista vacía si todo está bien.
///
/// - [unused]: lo que calcula [findUnusedFiles] en la rama de trabajo.
/// - [listed]: lo que dice la lista de la rama de trabajo.
/// - [baseListed]: lo que dice la lista de la rama de destino; `null` si no se
///   compara.
/// - [existing]: todos los `.dart` de `lib/`. Un archivo de la lista que no
///   esté aquí ya no existe.
List<String> describeProblems({
  required Set<String> existing,
  required List<String> unused,
  required List<String> listed,
  List<String>? baseListed,
}) {
  final unusedSet = unused.toSet();
  final listedSet = listed.toSet();
  final problems = <String>[];

  final notListed = unused.where((path) => !listedSet.contains(path)).toList();
  if (notListed.isNotEmpty) {
    problems.add(
      _formatProblem(
        'Estos archivos no se usan ni en la app ni en el MCP:',
        notListed,
        'Conéctalos desde la app o el MCP, o bórralos. '
            'Si solo los usan las pruebas, llévalos a test/.',
      ),
    );
  }

  final stale = listed
      .where((path) => !existing.contains(path) || !unusedSet.contains(path))
      .toList();
  if (stale.isNotEmpty) {
    problems.add(
      _formatProblem(
        'Estos archivos de la lista ya se usan o ya no existen:',
        stale,
        'Quítalos de $unusedCodeListPath.',
      ),
    );
  }

  if (baseListed != null) {
    final baseSet = baseListed.toSet();
    final added = listed.where((path) => !baseSet.contains(path)).toList();
    if (added.isNotEmpty) {
      problems.add(
        _formatProblem(
          'La lista solo puede reducirse. '
          'Estos archivos no están en la de la rama de destino:',
          added,
          null,
        ),
      );
    }
  }

  return problems;
}

String _formatProblem(String header, List<String> paths, String? advice) {
  final buffer = StringBuffer(header);
  for (final path in paths) {
    buffer.write('\n  lib/$path');
  }
  if (advice != null) {
    buffer.write('\n$advice');
  }
  return buffer.toString();
}

/// Ejecuta Git en [repository].
///
/// Quita las variables `GIT_*` heredadas: dentro de un gancho de Git señalan
/// otro repositorio y mandan más que la carpeta de trabajo.
ProcessResult runGit(
  List<String> arguments, {
  required Directory repository,
  Map<String, String> environment = const {},
}) => Process.runSync(
  'git',
  arguments,
  workingDirectory: repository.path,
  environment: {
    for (final entry in Platform.environment.entries)
      if (!entry.key.toUpperCase().startsWith('GIT_')) entry.key: entry.value,
    ...environment,
  },
  includeParentEnvironment: false,
  stdoutEncoding: utf8,
  stderrEncoding: utf8,
);

/// Lee la lista tal como estaba en la revisión [revision] de Git.
///
/// Devuelve `null` si la revisión existe pero aún no tiene la lista. Lanza
/// [StateError] si la revisión no existe o si Git falla.
List<String>? readListAt(String revision, {required Directory repository}) {
  final verify = runGit([
    'rev-parse',
    '--verify',
    '--quiet',
    '$revision^{commit}',
  ], repository: repository);
  if (verify.exitCode != 0) {
    throw StateError(
      'No se pudo leer la revisión "$revision" de Git: no existe o Git falló. '
      'En CI, el paso de descarga necesita fetch-depth: 2 para tener el '
      'primer padre del commit de fusión.',
    );
  }

  final file = '$revision:$unusedCodeListPath';
  final present = runGit(['cat-file', '-e', file], repository: repository);
  if (present.exitCode != 0) return null;

  final show = runGit(['show', file], repository: repository);
  if (show.exitCode != 0) {
    throw StateError(
      'Git no pudo leer $unusedCodeListPath en la revisión "$revision": '
      '${(show.stderr as String).trim()}',
    );
  }
  return parseUnusedCodeList(show.stdout as String);
}
