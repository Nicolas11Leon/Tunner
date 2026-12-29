import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _workflowPath = '.github/workflows/ci.yml';

// Sangría de los pasos y de sus propiedades dentro de `jobs:` en ci.yml.
const _stepIndent = '      ';
const _propertyIndent = '        ';
const _jobIndent = '    ';
const _runBodyIndent = '          ';

/// Devuelve el texto de cada trabajo de `jobs:`, por nombre.
///
/// Un trabajo es una clave con dos espacios de sangría dentro de `jobs:`.
/// Se lee solo desde `jobs:` porque `on:` y `concurrency:` tambien tienen
/// claves con dos espacios.
Map<String, String> _jobBlocks(String yaml) {
  final lines = yaml.split('\n');
  final jobsIndex = lines.indexOf('jobs:');
  if (jobsIndex < 0) fail('falta la sección jobs: en $_workflowPath');
  final header = RegExp(r'^  ([a-z0-9-]+):\s*$');
  final heads = <int, String>{};
  for (var i = jobsIndex + 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.isNotEmpty && !line.startsWith(' ')) break;
    final match = header.firstMatch(line);
    if (match != null) heads[i] = match.group(1)!;
  }
  final starts = heads.keys.toList();
  final blocks = <String, String>{};
  for (var k = 0; k < starts.length; k++) {
    final end = k + 1 < starts.length ? starts[k + 1] : lines.length;
    blocks[heads[starts[k]]!] = lines.sublist(starts[k] + 1, end).join('\n');
  }
  return blocks;
}

String _job(Map<String, String> jobs, String name) {
  final block = jobs[name];
  if (block == null) fail('falta el trabajo "$name" en $_workflowPath');
  return block;
}

/// Devuelve el paso con ese nombre dentro del texto de un trabajo.
String _step(String jobBlock, String stepName) {
  final lines = jobBlock.split('\n');
  final start = lines.indexOf('$_stepIndent- name: $stepName');
  if (start < 0) fail('falta el paso "$stepName"');
  final out = <String>[lines[start]];
  for (
    var i = start + 1;
    i < lines.length && !lines[i].startsWith('$_stepIndent- name:');
    i++
  ) {
    out.add(lines[i]);
  }
  return out.join('\n');
}

/// Valor de la clave `if:` de un paso, o null si no la tiene.
String? _ifCondition(String step) {
  for (final line in step.split('\n')) {
    if (line.startsWith('${_propertyIndent}if: ')) {
      return line.substring('${_propertyIndent}if: '.length);
    }
  }
  return null;
}

/// Guion `run: |` de un paso, con la sangría quitada.
String _runScript(String step) {
  final lines = step.split('\n');
  final start = lines.indexOf('${_propertyIndent}run: |');
  if (start < 0) fail('el paso no tiene un run: | en bloque');
  final body = <String>[];
  for (var i = start + 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.isEmpty) {
      body.add('');
      continue;
    }
    if (!line.startsWith(_runBodyIndent)) break;
    body.add(line.substring(_runBodyIndent.length));
  }
  return body.join('\n');
}

/// Línea `needs:` de un trabajo, o null si no la tiene.
String? _needsLine(String jobBlock) {
  for (final line in jobBlock.split('\n')) {
    if (line.startsWith('${_jobIndent}needs:')) return line;
  }
  return null;
}

void main() {
  late Map<String, String> jobs;

  setUpAll(() {
    final workflow = File(_workflowPath);
    expect(workflow.existsSync(), isTrue);
    jobs = _jobBlocks(workflow.readAsStringSync());
  });

  group('EST-001 calidad estática visible aunque falle una prueba', () {
    test(
      'static-quality no tiene needs y reúne tamaño, formato, análisis y guiones',
      () {
        final job = _job(jobs, 'static-quality');
        expect(
          job.contains('${_jobIndent}needs:'),
          isFalse,
          reason: 'static-quality no debe esperar a las pruebas',
        );
        expect(job, contains('name: Static Quality (Size, Format, Analyze)'));

        // Cada comprobación tiene su paso propio y su comando.
        expect(job, contains('python3 scripts/check_loc_limit.py'));
        expect(
          job,
          contains('dart format --output=none --set-exit-if-changed'),
        );
        expect(job, contains('flutter analyze --fatal-infos'));
        expect(job, contains('bash scripts/tests/next_semver_test.sh'));
        expect(job, contains('bash scripts/tests/prepare_android_ndk_test.sh'));
        expect(job, contains('bash scripts/tests/release_signing_test.sh'));
        expect(
          job,
          contains('bash scripts/tests/android_release_signature_test.sh'),
        );
      },
    );

    test('el checkout de static-quality conserva el historial completo', () {
      final checkout = _step(
        _job(jobs, 'static-quality'),
        'Checkout Repository',
      );
      expect(checkout, contains('fetch-depth: 0'));
    });

    test('formato y análisis se ejecutan aunque falle un paso anterior', () {
      final job = _job(jobs, 'static-quality');
      final deps = _step(job, 'Install Package Dependencies');
      expect(
        deps.contains('${_propertyIndent}id: deps'),
        isTrue,
        reason: 'el paso de dependencias necesita id: deps',
      );

      const condition =
          "\${{ !cancelled() && steps.deps.outcome == 'success' }}";
      for (final name in [
        'Check Dart Formatting',
        'Run Static Code Analysis',
      ]) {
        expect(
          _ifCondition(_step(job, name)),
          condition,
          reason: '"$name" debe ejecutarse aunque falle un paso anterior',
        );
      }
    });

    test(
      'los guiones y el límite de líneas se ejecutan aunque falle un paso anterior',
      () {
        final job = _job(jobs, 'static-quality');
        for (final name in [
          'Verify semantic version bump rules',
          'Verify Android NDK recovery',
          'Verify release signing',
        ]) {
          expect(
            _ifCondition(_step(job, name)),
            r'${{ !cancelled() }}',
            reason: '"$name" debe ejecutarse aunque falle un paso anterior',
          );
        }

        final loc = _ifCondition(
          _step(job, 'Enforce 700 LOC limit on changed source files'),
        );
        expect(loc, isNotNull);
        expect(loc, contains('!cancelled()'));
        expect(
          loc,
          contains("github.event_name == 'pull_request'"),
          reason: 'la condición de solo pull_request se conserva',
        );
      },
    );

    test(
      'coverage necesita test-shard, no static-quality, y une informes con umbral del 70 %',
      () {
        final job = _job(jobs, 'coverage');
        final needs = _needsLine(job);
        expect(needs, isNotNull, reason: 'coverage debe declarar needs');
        expect(needs, contains('test-shard'));
        expect(
          needs,
          isNot(contains('static-quality')),
          reason: 'un fallo de calidad estática no debe ocultar la cobertura',
        );

        expect(job, contains('name: Merge Coverage & Enforce Threshold'));
        expect(job, contains('Merge Coverage Shards'));
        expect(job, contains('coverage/lcov.info'));
        expect(job, contains('check_coverage_threshold.dart'));
        expect(job, contains('--min-percent=70.0'));
        expect(job, contains('Enforce Coverage Threshold (70%)'));
      },
    );

    test(
      'coverage conserva el artefacto nativo para el gancho de dart run',
      () {
        final job = _job(jobs, 'coverage');
        expect(job, contains('name: native-dsp-lib'));
      },
    );

    test('ci-quality-gate lleva if: always() y necesita los tres trabajos', () {
      final job = _job(jobs, 'ci-quality-gate');
      expect(
        job.split('\n'),
        contains('${_jobIndent}if: always()'),
        reason: 'sin always() GitHub omitiría el control si falla un trabajo',
      );

      final needs = _needsLine(job);
      expect(needs, isNotNull);
      expect(needs, contains('static-quality'));
      expect(needs, contains('test-shard'));
      expect(needs, contains('coverage'));
    });

    test('ci-quality-gate conserva identificador y nombre del control', () {
      final job = _job(jobs, 'ci-quality-gate');
      expect(job, contains('name: Flutter Analyze, Test & Coverage'));
    });

    final gateSkip = Platform.isWindows
        ? 'el guion se ejecuta con bash, que no está disponible en Windows'
        : false;

    test(
      'el paso final termina en 0 con tres success y distinto de 0 si cualquiera no lo es',
      skip: gateSkip,
      () async {
        final gateStep = _step(
          _job(jobs, 'ci-quality-gate'),
          'Require every quality job to pass',
        );
        // Cada variable trae el resultado de su propio trabajo.
        for (final (variable, job) in [
          ('STATIC_QUALITY', 'static-quality'),
          ('TEST_SHARDS', 'test-shard'),
          ('COVERAGE', 'coverage'),
        ]) {
          expect(gateStep, contains('$variable: \${{ needs.$job.result }}'));
        }
        final script = _runScript(gateStep);
        expect(script, isNotEmpty);

        final tempDir = Directory.systemTemp.createTempSync('est001_gate_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });
        final scriptFile = File('${tempDir.path}/gate.sh')
          ..writeAsStringSync(script);

        Future<int> runWith({
          required String staticQuality,
          required String testShards,
          required String coverage,
        }) async {
          final result = await Process.run(
            'bash',
            ['-e', scriptFile.path],
            environment: {
              'STATIC_QUALITY': staticQuality,
              'TEST_SHARDS': testShards,
              'COVERAGE': coverage,
            },
          );
          return result.exitCode;
        }

        expect(
          await runWith(
            staticQuality: 'success',
            testShards: 'success',
            coverage: 'success',
          ),
          0,
          reason: 'con los tres en success el control debe pasar',
        );

        const positions = ['STATIC_QUALITY', 'TEST_SHARDS', 'COVERAGE'];
        for (final failing in positions) {
          for (final result in ['failure', 'skipped', 'cancelled']) {
            final values = {
              'STATIC_QUALITY': 'success',
              'TEST_SHARDS': 'success',
              'COVERAGE': 'success',
            };
            values[failing] = result;
            final code = await runWith(
              staticQuality: values['STATIC_QUALITY']!,
              testShards: values['TEST_SHARDS']!,
              coverage: values['COVERAGE']!,
            );
            expect(
              code,
              isNot(0),
              reason: '$failing=$result debe terminar con error',
            );
          }
        }
      },
    );
  });
}
