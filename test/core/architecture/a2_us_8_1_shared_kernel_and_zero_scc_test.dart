import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'import_graph/architecture_debt_allowlist.dart';
import 'import_graph/import_graph_analyzer.dart';

void main() {
  group('A2-US-8.1 (#374) Shared Kernel core/music_domain & Zero Domain/File SCC', () {
    late ImportGraphReport report;

    setUpAll(() {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue, reason: 'lib/ must exist.');
      report = const ImportGraphAnalyzer().analyzeDirectory(libDir);
    });

    test(
      'lib/core/music_domain/ exists with canonical shared kernel files and is pure Dart',
      () {
        const expectedFiles = <String>[
          'lib/core/music_domain/music_domain.dart',
          'lib/core/music_domain/note_entity.dart',
          'lib/core/music_domain/score_tree.dart',
          'lib/core/music_domain/mixer_track_entity.dart',
          'lib/core/music_domain/song_package_entity.dart',
        ];

        for (final path in expectedFiles) {
          expect(
            File(path).existsSync(),
            isTrue,
            reason: 'Expected shared kernel file $path to exist.',
          );
        }

        final kernelViolations = report.violations
            .where((v) => v.fromFile.startsWith('core/music_domain/'))
            .toList();
        expect(
          kernelViolations,
          isEmpty,
          reason:
              'core/music_domain/ must have zero boundary/purity violations: $kernelViolations',
        );
      },
    );

    test(
      'tunner_project_package_transfer.dart moved from tuner/domain/ to project_format/domain/',
      () {
        expect(
          File(
            'lib/features/tuner/domain/tunner_project_package_transfer.dart',
          ).existsSync(),
          isFalse,
          reason: 'Old file under features/tuner/domain/ must be removed.',
        );
        expect(
          File(
            'lib/features/project_format/domain/tunner_project_package_transfer.dart',
          ).existsSync(),
          isTrue,
          reason: 'New file under features/project_format/domain/ must exist.',
        );
      },
    );

    test(
      'file-level import graph has SCC = 0 and kAllowlistedFileSccs is empty',
      () {
        expect(
          kAllowlistedFileSccs,
          isEmpty,
          reason:
              'kAllowlistedFileSccs must be empty once file-level SCCs are resolved.',
        );
        expect(
          report.fileSccs,
          isEmpty,
          reason:
              'Expected zero file-level Tarjan SCCs, found: ${report.fileSccs}',
        );
      },
    );

    test('domain/ layer feature graph has Tarjan SCC = 0', () {
      final domainFeatureAdj = <String, Set<String>>{};

      for (final node in report.files.values) {
        if (node.layer != ArchitectureLayer.domain) continue;
        if (!node.module.startsWith('features/')) continue;
        domainFeatureAdj.putIfAbsent(node.module, () => <String>{});

        for (final edge in node.edges) {
          if (edge.isExternal) continue;
          final targetNode = report.files[edge.target];
          if (targetNode == null) continue;
          if (targetNode.module.startsWith('features/') &&
              targetNode.module != node.module) {
            domainFeatureAdj[node.module]!.add(targetNode.module);
          }
        }
      }

      final domainSccs = ImportGraphAnalyzer.computeStronglyConnectedComponents(
        domainFeatureAdj,
      );
      expect(
        domainSccs,
        isEmpty,
        reason:
            'Expected zero Tarjan SCCs in domain/ across features, found: $domainSccs',
      );
    });
  });
}
