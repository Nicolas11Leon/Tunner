import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_engine.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/core/design_system/data/studio_theme_catalog_service.dart';
import 'package:tunner/core/file_system/data/studio_workspace_file_system_service.dart';

import 'import_graph/architecture_debt_allowlist.dart';
import 'import_graph/import_graph_analyzer.dart';

/// Argumentos propios de cada `name(...)` o `name.otro(...)` en [source].
///
/// Deja fuera lo que va entre paréntesis dentro de ellos: el registrador que
/// recibe un servicio anidado no cuenta como recibido por el de fuera.
///
/// [named] son los constructores con nombre; así `name.metodoEstatico(` no
/// cuenta como una construcción.
Iterable<String> _argumentsOf(
  String name,
  String source, [
  Set<String> named = const <String>{},
]) sync* {
  final suffix = named.isEmpty ? '' : '(?:\\.(?:${named.join('|')}))?';
  for (final call in RegExp('(?<![\\w.])$name$suffix\\(').allMatches(source)) {
    final own = StringBuffer();
    var depth = 1;
    for (var i = call.end; i < source.length && depth > 0; i++) {
      final char = source[i];
      if (char == '(') depth++;
      if (depth == 1) own.write(char);
      if (char == ')') depth--;
    }
    yield own.toString();
  }
}

void main() {
  group('A2-US-8.2 (#375): No Service Locator, Singletons or Concrete Fallbacks', () {
    List<File> listDartFiles(Directory dir) {
      if (!dir.existsSync()) return const <File>[];
      return dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
    }

    test(
      'ARCH-03: Zero StudioCompositionRoot references in lib/features or presentation/',
      () {
        final libDir = Directory('lib');
        final offenders = <String>[];

        for (final file in listDartFiles(libDir)) {
          final normalized = file.path.replaceAll('\\', '/');
          final isFeatureOrPresentation =
              normalized.startsWith('lib/features/') ||
              normalized.contains('/presentation/');
          if (!isFeatureOrPresentation) continue;

          final content = file.readAsStringSync();
          if (content.contains('StudioCompositionRoot')) {
            offenders.add(normalized);
          }
        }

        expect(
          offenders,
          isEmpty,
          reason:
              'Presentation and feature layers must never read or import StudioCompositionRoot: $offenders',
        );
      },
    );

    test(
      'ARCH-04: Zero presentation -> infrastructure/data violations in import graph and allowlist',
      () {
        final report = const ImportGraphAnalyzer().analyzeDirectory(
          Directory('lib'),
        );
        final presentationViolations = report.violations
            .where((v) => v.rule == ArchitectureRuleId.presentationBoundary)
            .map((v) => v.key)
            .toList();

        expect(
          presentationViolations,
          isEmpty,
          reason:
              'Expected zero presentation -> infrastructure/data imports, found: $presentationViolations',
        );

        final allowlistedArch04 = kAllowlistedBoundaryViolations
            .where(
              (entry) =>
                  entry.auditId == 'ARCH-04' &&
                  entry.key.startsWith('presentationBoundary:'),
            )
            .map((entry) => entry.key)
            .toList();

        expect(
          allowlistedArch04,
          isEmpty,
          reason:
              'Expected zero ARCH-04 entries remaining in architecture_debt_allowlist.dart: $allowlistedArch04',
        );
      },
    );

    test(
      'ARCH-05: Zero concrete infrastructure/service fallbacks in navigation/presentation/',
      () {
        final navPresentation = Directory(
          'lib/features/navigation/presentation',
        );
        final forbiddenPatterns = <RegExp>[
          RegExp(r'\bFfmpegAudioTranscoderService\b'),
          RegExp(r'\bStudioAudioEngine\b'),
          RegExp(r'\bStudioAudioInputEngine\b'),
          RegExp(r'\bStudioAudioHardwarePersistenceService\b'),
          RegExp(r'\bStudioAudioDeviceMatrixService\b'),
          RegExp(r'\bStudioMasterClockService\b'),
          RegExp(r'\bStudioDebugLogger\b'),
          RegExp(r'\bStudioPatchbayRoutingService\s*\('),
        ];

        final offenders = <String>[];
        for (final file in listDartFiles(navPresentation)) {
          final content = file.readAsStringSync();
          for (final pattern in forbiddenPatterns) {
            if (pattern.hasMatch(content)) {
              offenders.add('${file.path}: matched ${pattern.pattern}');
            }
          }
        }

        expect(
          offenders,
          isEmpty,
          reason:
              'Navigation presentation must depend on typed domain ports, not concrete services: $offenders',
        );
      },
    );

    test(
      'ARCH-06: Zero hidden factory singletons (_instance / factory => _instance) in lib/',
      () {
        final libDir = Directory('lib');
        final singletonPattern = RegExp(
          r'static\s+final\s+[^\n]*\b_instance\b|factory\s+[A-Za-z0-9_.]+\s*\([^)]*\)\s*=>\s*_instance',
        );
        final offenders = <String>[];

        for (final file in listDartFiles(libDir)) {
          final content = file.readAsStringSync();
          if (singletonPattern.hasMatch(content)) {
            offenders.add(file.path.replaceAll('\\', '/'));
          }
        }

        expect(
          offenders,
          isEmpty,
          reason: 'Hidden factory singletons are forbidden in lib/: $offenders',
        );
      },
    );

    test('ARCH-07: Only main.dart reads the global logger', () {
      final globalLogger = RegExp(r'\bStudioDebugLogger\s*\.\s*instance\b');
      final stderrLogger = RegExp(r'\bStudioStderrLogger\s*\.\s*instance\b');
      const allowed = {
        'lib/main.dart',
        'lib/core/logging/infrastructure/studio_debug_logger.dart',
      };
      final offenders = <String>[];

      for (final file in listDartFiles(Directory('lib'))) {
        final path = file.path.replaceAll('\\', '/');
        final source = file.readAsStringSync();
        if ((!allowed.contains(path) && globalLogger.hasMatch(source)) ||
            (path.startsWith('lib/app/') && stderrLogger.hasMatch(source))) {
          offenders.add(path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'These files must use an injected logger: $offenders',
      );
    });

    test('ARCH-07: Composition roots give their logger to every service', () {
      // Formas en que un constructor declara que acepta un registrador.
      final declaresLogger = RegExp(
        r'(?:IStudioLogger\??\s+|\bsuper\.|\bthis\.)logger\b',
      );
      const roots = {
        'StudioCompositionRoot': 'lib/app/studio_composition_root.dart',
        'HeadlessCompositionRoot': 'lib/app/headless_composition_root.dart',
      };

      // Constructores con nombre de cada clase que acepta un registrador.
      final accepting = <String, Set<String>>{};
      for (final file in listDartFiles(Directory('lib'))) {
        final source = file.readAsStringSync();
        for (final match in RegExp(r'\bclass (\w+)').allMatches(source)) {
          final name = match.group(1)!;
          final named = RegExp(
            '^\\s*(?:const\\s+|factory\\s+)?$name\\.(\\w+)\\(',
            multiLine: true,
          ).allMatches(source).map((m) => m.group(1)!).toSet();
          if (_argumentsOf(name, source, named).any(declaresLogger.hasMatch)) {
            accepting[name] = named;
          }
        }
      }
      // Los propios roots aparecen en su archivo como declaración, no como uso.
      roots.keys.forEach(accepting.remove);

      for (final path in roots.values) {
        final root = File(path).readAsStringSync();
        final built = <String>{};
        final forgotten = <String>{};
        for (final MapEntry(key: name, value: named) in accepting.entries) {
          for (final arguments in _argumentsOf(name, root, named)) {
            built.add(name);
            if (!arguments.contains('logger:')) forgotten.add(name);
          }
        }

        // Evita que la prueba pase por no encontrar ninguno.
        expect(built, isNotEmpty, reason: 'No service found in $path');
        expect(
          forgotten,
          isEmpty,
          reason: '$path builds services without its logger: $forgotten',
        );
      }
    });

    test(
      'ARCH-06 runtime: Core services construct distinct isolated instances',
      () {
        final engineA = StudioAudioEngine();
        final engineB = StudioAudioEngine();
        expect(identical(engineA, engineB), isFalse);

        final patchbayA = StudioPatchbayRoutingService();
        final patchbayB = StudioPatchbayRoutingService();
        expect(identical(patchbayA, patchbayB), isFalse);
        patchbayA.dispose();
        patchbayB.dispose();

        final fsA = StudioWorkspaceFileSystemService();
        final fsB = StudioWorkspaceFileSystemService();
        expect(identical(fsA, fsB), isFalse);
        fsA.dispose();
        fsB.dispose();

        final themeA = StudioThemeCatalogService();
        final themeB = StudioThemeCatalogService();
        expect(identical(themeA, themeB), isFalse);
        themeA.dispose();
        themeB.dispose();
      },
    );
  });
}
