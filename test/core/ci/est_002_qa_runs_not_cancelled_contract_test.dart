import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contexto de una ejecución de GitHub Actions que determina el bloque `concurrency`.
class _RunContext {
  const _RunContext({
    required this.workflow,
    required this.eventName,
    required this.ref,
    required this.runId,
  });

  final String workflow;
  final String eventName;
  final String ref;
  final String runId;
}

/// Efecto de `concurrency` para una ejecución: el grupo en el que cae y si
/// cancela la ejecución en marcha que comparte ese grupo.
class _Effect {
  const _Effect(this.group, this.cancelsInProgress);

  final String group;
  final bool cancelsInProgress;
}

/// Expresiones `${{ ... }}` que aparecen en los bloques `concurrency` de los flujos,
/// tanto en la forma antigua como en la nueva. Cada una devuelve lo que GitHub
/// calcula para ese contexto. Si un flujo usa otra expresión, la resolución falla
/// con un mensaje claro: hay que añadirla aquí a propósito, no ignorarla.
final Map<String, String Function(_RunContext)> _knownExpressions = {
  'github.workflow': (c) => c.workflow,
  'github.event_name': (c) => c.eventName,
  'github.ref': (c) => c.ref,
  'github.run_id': (c) => c.runId,
  "github.event_name == 'pull_request'": (c) =>
      (c.eventName == 'pull_request').toString(),
  // Con `&&` y `||`, GitHub devuelve el primer valor truthy: la referencia
  // del PR si el evento es pull_request (no vacía), y el run_id en el resto.
  "github.event_name == 'pull_request' && github.ref || github.run_id": (c) =>
      c.eventName == 'pull_request' ? c.ref : c.runId,
};

/// Lee las claves del bloque `concurrency` de nivel superior, sin dependencias YAML.
Map<String, String> _readTopLevelConcurrency(List<String> lines, String path) {
  final start = lines.indexOf('concurrency:');
  if (start == -1) {
    throw StateError('$path no tiene un bloque concurrency de nivel superior');
  }
  final fields = <String, String>{};
  for (final line in lines.skip(start + 1)) {
    if (line.trim().isEmpty) {
      continue;
    }
    if (!line.startsWith(' ')) {
      break;
    }
    final separator = line.indexOf(':');
    fields[line.substring(0, separator).trim()] = line
        .substring(separator + 1)
        .trim();
  }
  return fields;
}

String _readWorkflowName(List<String> lines) {
  final line = lines.firstWhere((l) => l.startsWith('name:'));
  return line.substring('name:'.length).trim();
}

String _resolve(String raw, _RunContext context, String path) {
  return raw.replaceAllMapped(RegExp(r'\$\{\{(.*?)\}\}'), (match) {
    final expression = match.group(1)!.trim();
    final evaluator = _knownExpressions[expression];
    if (evaluator == null) {
      throw StateError(
        'Expresión no reconocida en $path: "$expression". '
        'Añádela a _knownExpressions si el flujo la necesita.',
      );
    }
    return evaluator(context);
  });
}

_Effect _effectOf(String path, _RunContext context) {
  final lines = File(path).readAsLinesSync();
  final fields = _readTopLevelConcurrency(lines, path);
  final rawGroup = fields['group'];
  final rawCancel = fields['cancel-in-progress'];
  if (rawGroup == null || rawCancel == null) {
    throw StateError(
      '$path: el bloque concurrency debe tener group y cancel-in-progress',
    );
  }
  final resolvedCancel = _resolve(rawCancel, context, path);
  if (resolvedCancel != 'true' && resolvedCancel != 'false') {
    throw StateError(
      '$path: cancel-in-progress resuelve a "$resolvedCancel", no a true/false',
    );
  }
  return _Effect(_resolve(rawGroup, context, path), resolvedCancel == 'true');
}

void main() {
  // Flujos que se disparan con push a qa o main y con pull_request.
  const flowPaths = [
    '.github/workflows/ci.yml',
    '.github/workflows/secret-scan.yml',
  ];

  group('EST-002 (#1547): las fusiones en qa y main no se cancelan', () {
    for (final path in flowPaths) {
      group(path, () {
        final workflow = _readWorkflowName(File(path).readAsLinesSync());

        _RunContext run(String eventName, String ref, String runId) {
          return _RunContext(
            workflow: workflow,
            eventName: eventName,
            ref: ref,
            runId: runId,
          );
        }

        test('dos push a qa con run_id distintos no se cancelan entre sí', () {
          final first = _effectOf(path, run('push', 'refs/heads/qa', '1001'));
          final second = _effectOf(path, run('push', 'refs/heads/qa', '1002'));

          expect(
            second.group,
            isNot(first.group),
            reason: 'Dos fusiones en qa deben caer en grupos distintos',
          );
          expect(
            first.cancelsInProgress,
            isFalse,
            reason: 'La primera fusión en qa no debe cancelar nada',
          );
          expect(
            second.cancelsInProgress,
            isFalse,
            reason: 'La segunda fusión en qa no debe cancelar a la primera',
          );
        });

        test(
          'dos push a main con run_id distintos no se cancelan entre sí',
          () {
            final first = _effectOf(
              path,
              run('push', 'refs/heads/main', '2001'),
            );
            final second = _effectOf(
              path,
              run('push', 'refs/heads/main', '2002'),
            );

            expect(
              second.group,
              isNot(first.group),
              reason: 'Dos fusiones en main deben caer en grupos distintos',
            );
            expect(first.cancelsInProgress, isFalse);
            expect(second.cancelsInProgress, isFalse);
          },
        );

        test(
          'dos pull_request del mismo refs/pull/7/merge comparten grupo y se cancelan',
          () {
            final first = _effectOf(
              path,
              run('pull_request', 'refs/pull/7/merge', '3001'),
            );
            final second = _effectOf(
              path,
              run('pull_request', 'refs/pull/7/merge', '3002'),
            );

            expect(
              second.group,
              first.group,
              reason: 'Los cambios sucesivos de un PR deben compartir grupo',
            );
            expect(
              second.cancelsInProgress,
              isTrue,
              reason:
                  'Un cambio nuevo en el PR debe cancelar la ejecución antigua',
            );
          },
        );

        test('dos PR distintos tienen grupos distintos', () {
          final pr7 = _effectOf(
            path,
            run('pull_request', 'refs/pull/7/merge', '4001'),
          );
          final pr8 = _effectOf(
            path,
            run('pull_request', 'refs/pull/8/merge', '4002'),
          );

          expect(
            pr8.group,
            isNot(pr7.group),
            reason: 'Un PR no debe cancelar las ejecuciones de otro PR',
          );
        });

        test('un PR y un push nunca comparten grupo', () {
          final pr = _effectOf(
            path,
            run('pull_request', 'refs/pull/7/merge', '5001'),
          );
          final push = _effectOf(path, run('push', 'refs/heads/qa', '5002'));

          expect(
            push.group,
            isNot(pr.group),
            reason: 'Un push a qa no debe cancelar ni ser cancelado por un PR',
          );
          expect(push.cancelsInProgress, isFalse);
        });
      });
    }
  });
}
