import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'unused_code_checker.dart';

/// Crea un repositorio de mentira en una carpeta temporal que se borra al final.
Directory _tempRepo() {
  final root = Directory.systemTemp.createTempSync('tunner_unused_code_');
  addTearDown(() {
    if (root.existsSync()) {
      root.deleteSync(recursive: true);
    }
  });
  return root;
}

void _writeFiles(Directory root, Map<String, String> files) {
  for (final entry in files.entries) {
    final file = File('${root.path}/${entry.key}');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
}

/// Rutas de los `.dart` de `lib/` del repositorio, relativas a `lib/`.
Set<String> _libFiles(Directory root) {
  final lib = Directory('${root.path}/lib');
  final prefix = '${lib.absolute.path.replaceAll('\\', '/')}/';
  return lib
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .map(
        (file) =>
            file.absolute.path.replaceAll('\\', '/').substring(prefix.length),
      )
      .toSet();
}

/// Bloque de un trabajo de `ci.yml`: desde su cabecera hasta el siguiente trabajo.
String _jobBlock(String workflow, String jobName) {
  final lines = workflow.split('\n');
  final start = lines.indexOf('  $jobName:');
  expect(start, isNot(-1), reason: 'Falta el trabajo $jobName en ci.yml');
  final jobHeader = RegExp(r'^  [A-Za-z0-9_-]+:$');
  var end = lines.length;
  for (var i = start + 1; i < lines.length; i++) {
    if (jobHeader.hasMatch(lines[i])) {
      end = i;
      break;
    }
  }
  return lines.sublist(start, end).join('\n');
}

/// Bloque de un paso dentro de un trabajo, identificado por su nombre.
String _stepBlock(String job, String stepName) {
  final lines = job.split('\n');
  final start = lines.indexOf('      - name: $stepName');
  expect(start, isNot(-1), reason: 'Falta el paso "$stepName" en test-shard');
  final stepHeader = RegExp(r'^      - name:');
  var end = lines.length;
  for (var i = start + 1; i < lines.length; i++) {
    if (stepHeader.hasMatch(lines[i])) {
      end = i;
      break;
    }
  }
  return lines.sublist(start, end).join('\n');
}

void main() {
  group('Comprobación de código sin usar (ADR 0368)', () {
    test('A. sigue imports, export, part, ramas condicionales y ciclos', () {
      final root = _tempRepo();
      _writeFiles(root, {
        'lib/main.dart': """
import 'chain/a.dart';
import 'cond.dart'
    if (dart.library.io) 'cond_io.dart'
    if (dart.library.html) 'cond_web.dart';
""",
        'lib/chain/a.dart': "import 'b.dart';\n",
        'lib/chain/b.dart': "export 'exported.dart';\npart 'part_file.dart';\n",
        'lib/chain/exported.dart': '',
        'lib/chain/part_file.dart': "part of 'b.dart';\n",
        'lib/cond.dart': '',
        'lib/cond_io.dart': '',
        'lib/cond_web.dart': '',
        'lib/mcp/server_only.dart': '',
        'bin/tunner_mcp_server.dart':
            "import 'package:tunner/mcp/server_only.dart';\n",
        'lib/cycle_a.dart': "import 'cycle_b.dart';\n",
        'lib/cycle_b.dart': "import 'cycle_a.dart';\n",
        'lib/only_tests.dart': '',
        'test/uso_test.dart': "import 'package:tunner/only_tests.dart';\n",
        'tool/uso.dart': "import 'package:tunner/only_tests.dart';\n",
      });

      final unused = findUnusedFiles(root);

      expect(unused, ['cycle_a.dart', 'cycle_b.dart', 'only_tests.dart']);
    });

    test(
      'B. un archivo nuevo sin usar da un mensaje con su ruta y qué hacer',
      () {
        final root = _tempRepo();
        _writeFiles(root, {
          'lib/main.dart': '',
          'lib/features/nuevo/nuevo_widget.dart': '',
        });

        final unused = findUnusedFiles(root);
        final problems = describeProblems(
          existing: _libFiles(root),
          unused: unused,
          listed: const <String>[],
        );

        expect(problems, hasLength(1));
        expect(
          problems.single,
          contains('lib/features/nuevo/nuevo_widget.dart'),
        );
        expect(problems.single, contains('Conéctalos desde la app o el MCP'));
      },
    );

    test(
      'C. un archivo de la lista ya usado o inexistente da el segundo mensaje',
      () {
        final problems = describeProblems(
          existing: const {'main.dart', 'usado.dart'},
          unused: const <String>[],
          listed: const ['usado.dart', 'desaparecido.dart'],
        );

        expect(problems, hasLength(1));
        expect(problems.single, contains('lib/usado.dart'));
        expect(problems.single, contains('lib/desaparecido.dart'));
        expect(problems.single, contains('unused_code_list.txt'));
      },
    );

    test(
      'D. con lista de destino: añadir da el tercer mensaje, quitar no da ninguno',
      () {
        final added = describeProblems(
          existing: const {'a.dart', 'b.dart'},
          unused: const ['a.dart', 'b.dart'],
          listed: const ['a.dart', 'b.dart'],
          baseListed: const ['a.dart'],
        );
        expect(added, hasLength(1));
        expect(added.single, contains('La lista solo puede reducirse'));
        expect(added.single, contains('lib/b.dart'));

        final removed = describeProblems(
          existing: const {'a.dart', 'b.dart'},
          unused: const ['a.dart'],
          listed: const ['a.dart'],
          baseListed: const ['a.dart', 'b.dart'],
        );
        expect(removed, isEmpty);

        final withoutBase = describeProblems(
          existing: const {'a.dart', 'b.dart'},
          unused: const ['a.dart', 'b.dart'],
          listed: const ['a.dart', 'b.dart'],
        );
        expect(withoutBase, isEmpty);
      },
    );

    test('E. readListAt lee la lista de una revisión de Git de verdad', () {
      final repo = _tempRepo();
      // Configuración de Git aislada de quien ejecuta la prueba.
      final isolated = <String, String>{
        'GIT_CONFIG_GLOBAL': _emptyConfigFile(repo),
        'GIT_CONFIG_NOSYSTEM': '1',
      };

      String git(List<String> arguments) {
        final result = runGit(
          [
            '-c',
            'user.name=Prueba',
            '-c',
            'user.email=prueba@example.invalid',
            '-c',
            'commit.gpgsign=false',
            ...arguments,
          ],
          repository: repo,
          environment: isolated,
        );
        expect(
          result.exitCode,
          0,
          reason: 'git ${arguments.join(' ')} falló: ${result.stderr}',
        );
        return (result.stdout as String).trim();
      }

      git(['init', '-q']);
      _writeFiles(repo, {'lib/main.dart': ''});
      git(['add', '-A']);
      git(['commit', '-q', '-m', 'sin lista']);
      final beforeList = git(['rev-parse', 'HEAD']);

      _writeFiles(repo, {
        'test/core/architecture/unused_code/unused_code_list.txt':
            'features/a.dart\n',
      });
      git(['add', '-A']);
      git(['commit', '-q', '-m', 'con lista']);
      final withList = git(['rev-parse', 'HEAD']);

      expect(readListAt(withList, repository: repo), ['features/a.dart']);
      expect(readListAt(beforeList, repository: repo), isNull);
      expect(
        () => readListAt('no-existe', repository: repo),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains('no-existe'), contains('fetch-depth: 2')),
          ),
        ),
      );
    });

    test('F. la lectura de la lista ignora comentarios, vacías y CRLF', () {
      const content =
          '# cabecera\r\n'
          '\r\n'
          'features/a.dart\r\n'
          '  # comentario con sangría\r\n'
          'core/b.dart\r\n'
          '\n';

      expect(parseUnusedCodeList(content), ['features/a.dart', 'core/b.dart']);
    });

    test('G. la lista real no tiene problemas frente al repositorio', () {
      final root = Directory.current;
      final unused = findUnusedFiles(root);
      final listed = parseUnusedCodeList(
        File(unusedCodeListPath).readAsStringSync(),
      );

      final baseRef = Platform.environment['UNUSED_CODE_BASE_REF']?.trim();
      final baseListed = (baseRef == null || baseRef.isEmpty)
          ? null
          : readListAt(baseRef, repository: root);

      final problems = describeProblems(
        existing: _libFiles(root),
        unused: unused,
        listed: listed,
        baseListed: baseListed,
      );
      expect(problems, isEmpty, reason: problems.join('\n\n'));
    });

    test('H. la lista real está en orden y sin repetidos', () {
      final listed = parseUnusedCodeList(
        File(unusedCodeListPath).readAsStringSync(),
      );
      final sorted = List<String>.of(listed)..sort();

      expect(listed, orderedEquals(sorted));
      expect(listed.toSet(), hasLength(listed.length));
    });

    test('I. test-shard descarga dos commits y pasa UNUSED_CODE_BASE_REF', () {
      final workflow = File('.github/workflows/ci.yml').readAsStringSync();
      final job = _jobBlock(workflow, 'test-shard');

      expect(
        _stepBlock(job, 'Checkout Repository'),
        contains('fetch-depth: 2'),
      );
      expect(
        _stepBlock(job, 'Run Automated Test Shard with Coverage'),
        contains('UNUSED_CODE_BASE_REF: HEAD^1'),
      );
    });
  });
}

/// Archivo de configuración de Git vacío, para que no se lea la del usuario.
/// En Windows no existe `/dev/null`, así que se usa un archivo vacío.
String _emptyConfigFile(Directory repo) {
  if (Platform.isWindows) {
    final file = File('${repo.path}/gitconfig_vacio');
    file.writeAsStringSync('');
    return file.path;
  }
  return '/dev/null';
}
