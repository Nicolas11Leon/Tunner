import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_engine.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/core/design_system/data/studio_theme_catalog_service.dart';
import 'package:tunner/core/file_system/data/studio_workspace_file_system_service.dart';

import 'import_graph/architecture_debt_allowlist.dart';
import 'import_graph/import_graph_analyzer.dart';

/// Argumentos propios de cada `name(...)` que aparece en [source].
///
/// Deja fuera lo que va entre paréntesis dentro de ellos: el registrador que
/// recibe un servicio anidado no cuenta como recibido por el de fuera.
Iterable<String> _argumentsOf(String name, String source) sync* {
  for (final call in RegExp('(?<![\\w.])$name\\(').allMatches(source)) {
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

    test('ARCH-07: App composition roots do not read logger singletons', () {
      final appDir = Directory('lib/app');
      final singletonLoggerPattern = RegExp(
        r'Studio(?:Debug|Stderr)Logger\.instance',
      );
      final offenders = <String>[];

      for (final file in listDartFiles(appDir)) {
        if (singletonLoggerPattern.hasMatch(file.readAsStringSync())) {
          offenders.add(file.path.replaceAll('\\', '/'));
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'Application composition must inject its logger: $offenders',
      );
    });

    test('ARCH-07: The GUI root gives its logger to every audio service', () {
      final declaresLogger = RegExp(r'IStudioLogger\??\s+logger\b');
      final root = File(
        'lib/app/studio_composition_root.dart',
      ).readAsStringSync();
      final built = <String>{};
      final forgotten = <String>{};

      for (final file in [
        ...listDartFiles(Directory('lib/core/audio')),
        ...listDartFiles(Directory('lib/features/audio_synthesizer')),
      ]) {
        final source = file.readAsStringSync();
        for (final match in RegExp(r'\bclass (\w+)').allMatches(source)) {
          final name = match.group(1)!;
          if (!_argumentsOf(name, source).any(declaresLogger.hasMatch)) {
            continue;
          }
          for (final arguments in _argumentsOf(name, root)) {
            built.add(name);
            if (!arguments.contains('logger:')) forgotten.add(name);
          }
        }
      }

      // Evita que la prueba pase por no encontrar ninguno.
      expect(
        built,
        containsAll(['NativeStudioAudioEngine', 'StudioAudioInputEngine']),
      );
      expect(
        forgotten,
        isEmpty,
        reason: 'Audio services built without the injected logger: $forgotten',
      );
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
