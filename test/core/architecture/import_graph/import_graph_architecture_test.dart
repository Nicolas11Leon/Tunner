import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_debt_allowlist.dart';
import 'import_graph_analyzer.dart';

void main() {
  group('ARCH-07 Synthetic Import Graph & Tarjan SCC Unit Tests', () {
    Directory createTempLib(Map<String, String> files) {
      final root = Directory.systemTemp.createTempSync('tunner_import_graph_');
      addTearDown(() {
        if (root.existsSync()) {
          root.deleteSync(recursive: true);
        }
      });

      for (final entry in files.entries) {
        final file = File('${root.path}/${entry.key}');
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(entry.value);
      }
      return root;
    }

    test(
      'detects double-quoted imports, multiline directives, exports, parts, and conditional URIs while ignoring comments',
      () {
        final libDir = createTempLib({
          'features/synth/domain/double_quote_entity.dart': '''
// import 'package:flutter/material.dart';
/*
  import "dart:io";
  /* nested comment import 'dart:ffi'; */
*/
import "package:flutter/material.dart";
import
  "dart:io"
  as io;
export '../data/synth_repo.dart';
part 'double_quote_part.dart';
part of 'ignored_parent.dart';

const exampleSnippet = """
import 'dart:ffi';
""";

String interpolateExample(Map<String, String> m) => 'val=\${m['k']}';
''',
          'features/synth/domain/double_quote_part.dart': '''
part of 'double_quote_entity.dart';
''',
          'features/synth/data/synth_repo.dart': '''
class SynthRepo {}
''',
          'core/audio/infrastructure/bridge.dart': '''
export 'bridge_stub.dart'
    if (dart.library.ffi) 'bridge_native.dart';
''',
          'core/audio/infrastructure/bridge_stub.dart': '',
          'core/audio/infrastructure/bridge_native.dart': '',
        });

        final report = const ImportGraphAnalyzer().analyzeDirectory(libDir);
        final entityNode =
            report.files['features/synth/domain/double_quote_entity.dart']!;
        final targets = entityNode.edges.map((e) => e.target).toList();

        expect(
          targets,
          containsAll(<String>[
            'package:flutter/material.dart',
            'dart:io',
            'features/synth/data/synth_repo.dart',
            'features/synth/domain/double_quote_part.dart',
          ]),
        );
        expect(targets, isNot(contains('dart:ffi')));
        expect(
          targets,
          isNot(contains('features/synth/domain/ignored_parent.dart')),
        );

        final bridgeNode =
            report.files['core/audio/infrastructure/bridge.dart']!;
        expect(
          bridgeNode.edges.map((e) => e.target),
          containsAll(<String>[
            'core/audio/infrastructure/bridge_stub.dart',
            'core/audio/infrastructure/bridge_native.dart',
          ]),
        );

        final domainViolations = report.violations
            .where((v) => v.rule == ArchitectureRuleId.domainPurity)
            .map((v) => v.key)
            .toSet();
        expect(
          domainViolations,
          containsAll(<String>[
            'domainPurity:features/synth/domain/double_quote_entity.dart->package:flutter/material.dart',
            'domainPurity:features/synth/domain/double_quote_entity.dart->dart:io',
            'domainPurity:features/synth/domain/double_quote_entity.dart->features/synth/data/synth_repo.dart',
          ]),
        );
      },
    );

    test(
      'detects presentation -> infrastructure and presentation -> data via relative and package:tunner URIs',
      () {
        final libDir = createTempLib({
          'features/player/presentation/player_modal.dart': '''
import "package:tunner/features/player/data/player_repo.dart";
import '../../../core/logging/infrastructure/debug_logger.dart';
''',
          'features/player/data/player_repo.dart': '',
          'core/logging/infrastructure/debug_logger.dart': '',
          'core/audio/domain/audio_entity.dart': '''
import '../../../features/player/data/player_repo.dart';
''',
        });

        final report = const ImportGraphAnalyzer().analyzeDirectory(libDir);
        final keys = report.violations.map((v) => v.key).toSet();

        expect(
          keys,
          contains(
            'presentationBoundary:features/player/presentation/player_modal.dart->features/player/data/player_repo.dart',
          ),
        );
        expect(
          keys,
          contains(
            'presentationBoundary:features/player/presentation/player_modal.dart->core/logging/infrastructure/debug_logger.dart',
          ),
        );
        expect(
          keys,
          contains(
            'coreIsolation:core/audio/domain/audio_entity.dart->features/player/data/player_repo.dart',
          ),
        );
        expect(
          keys,
          contains(
            'domainPurity:core/audio/domain/audio_entity.dart->features/player/data/player_repo.dart',
          ),
        );
      },
    );

    test(
      'computes file-level and feature-level Tarjan SCCs without false positives on acyclic or intra-feature edges',
      () {
        final libDir = createTempLib({
          // 3-feature cycle: alpha -> beta -> gamma -> alpha
          'features/alpha/domain/a.dart': '''
import '../../beta/domain/b.dart';
''',
          'features/beta/domain/b.dart': '''
import '../../gamma/domain/c.dart';
''',
          'features/gamma/domain/c.dart': '''
import '../../alpha/domain/a.dart';
''',
          // Intra-feature 2-file cycle in delta (plus acyclic edge delta -> alpha)
          'features/delta/domain/d.dart': '''
import '../../alpha/domain/a.dart';
import 'd_helper.dart';
''',
          'features/delta/domain/d_helper.dart': '''
import 'd.dart';
''',
        });

        final report = const ImportGraphAnalyzer().analyzeDirectory(libDir);

        expect(report.fileSccs, hasLength(2));
        expect(
          report.fileSccs.map((s) => s.canonicalKey),
          containsAll(<String>[
            'features/alpha/domain/a.dart <-> features/beta/domain/b.dart <-> features/gamma/domain/c.dart',
            'features/delta/domain/d.dart <-> features/delta/domain/d_helper.dart',
          ]),
        );

        expect(report.featureSccs, hasLength(1));
        expect(
          report.featureSccs.single.canonicalKey,
          equals('features/alpha <-> features/beta <-> features/gamma'),
        );
      },
    );

    test(
      'filters allowlisted debt while flagging any new violation or expanded SCC',
      () {
        final libDir = createTempLib({
          'features/mod_a/domain/a.dart': '''
import "dart:isolate";
import '../../mod_b/domain/b.dart';
''',
          'features/mod_b/domain/b.dart': '''
import '../../mod_a/domain/a.dart';
''',
          'features/mod_a/presentation/a_view.dart': '''
import '../../../core/logging/infrastructure/logger.dart';
''',
          'core/logging/infrastructure/logger.dart': '',
        });

        final report = const ImportGraphAnalyzer().analyzeDirectory(libDir);
        final allowlist = <String>{
          'domainPurity:features/mod_a/domain/a.dart->dart:isolate',
        };

        final unexpectedViolations = report.violations
            .where((v) => !allowlist.contains(v.key))
            .map((v) => v.key)
            .toList();

        expect(
          unexpectedViolations,
          equals(<String>[
            'presentationBoundary:features/mod_a/presentation/a_view.dart->core/logging/infrastructure/logger.dart',
          ]),
        );

        final featureAllowlist = <String>{'features/mod_a <-> features/mod_b'};
        expect(
          report.featureSccs.where(
            (s) => !featureAllowlist.contains(s.canonicalKey),
          ),
          isEmpty,
        );

        // Expanding the cycle with a third feature invalidates the allowlist key.
        final expandedDir = createTempLib({
          'features/mod_a/domain/a.dart': '''
import '../../mod_b/domain/b.dart';
''',
          'features/mod_b/domain/b.dart': '''
import '../../mod_c/domain/c.dart';
''',
          'features/mod_c/domain/c.dart': '''
import '../../mod_a/domain/a.dart';
''',
        });
        final expandedReport = const ImportGraphAnalyzer().analyzeDirectory(
          expandedDir,
        );
        final unexpectedFeatureSccs = expandedReport.featureSccs
            .where((s) => !featureAllowlist.contains(s.canonicalKey))
            .toList();
        expect(unexpectedFeatureSccs, hasLength(1));
      },
    );

    test('classifies layers and modules consistently', () {
      expect(
        ImportGraphAnalyzer.classifyLayer('main.dart'),
        ArchitectureLayer.app,
      );
      expect(
        ImportGraphAnalyzer.classifyLayer('app/studio_composition_root.dart'),
        ArchitectureLayer.app,
      );
      expect(
        ImportGraphAnalyzer.classifyLayer('mcp/protocol/mcp_registry.dart'),
        ArchitectureLayer.mcp,
      );
      expect(
        ImportGraphAnalyzer.classifyLayer('core/audio/domain/pcm.dart'),
        ArchitectureLayer.domain,
      );
      expect(
        ImportGraphAnalyzer.classifyLayer('features/tuner/data/repo.dart'),
        ArchitectureLayer.data,
      );
      expect(
        ImportGraphAnalyzer.classifyLayer(
          'core/logging/infrastructure/logger.dart',
        ),
        ArchitectureLayer.infrastructure,
      );
      expect(
        ImportGraphAnalyzer.classifyLayer('features/tuner_viewmodel.dart'),
        ArchitectureLayer.presentation,
      );
      expect(
        ImportGraphAnalyzer.classifyLayer(
          'core/design_system/atoms/studio_badge.dart',
        ),
        ArchitectureLayer.other,
      );

      expect(
        ImportGraphAnalyzer.classifyModule('core/audio/domain/pcm.dart'),
        'core/audio',
      );
      expect(
        ImportGraphAnalyzer.classifyModule('features/tuner/domain/note.dart'),
        'features/tuner',
      );
      expect(
        ImportGraphAnalyzer.classifyModule('features/tuner_viewmodel.dart'),
        'features/tuner',
      );
      expect(
        ImportGraphAnalyzer.classifyModule('mcp/facade/facade.dart'),
        'mcp',
      );
      expect(ImportGraphAnalyzer.classifyModule('app/root.dart'), 'app');
    });
  });

  group('Repository Import Graph Architecture Gate (ARCH-07)', () {
    late ImportGraphReport report;

    setUpAll(() {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue, reason: 'lib/ directory must exist.');
      report = const ImportGraphAnalyzer().analyzeDirectory(libDir);
    });

    test('analyzes all Dart source files under lib/', () {
      expect(report.files.length, greaterThanOrEqualTo(500));
      expect(report.files.containsKey('main.dart'), isTrue);
    });

    test(
      'domain/ layer introduces zero new purity violations (ARCH-09 allowlist)',
      () {
        final unexpected = report.violations
            .where((v) => v.rule == ArchitectureRuleId.domainPurity)
            .where((v) => !kAllowlistedBoundaryViolationKeys.contains(v.key))
            .toList();

        expect(
          unexpected,
          isEmpty,
          reason:
              'New domain purity violations found outside allowlist:\n${unexpected.join('\n')}',
        );
      },
    );

    test(
      'patchbay domain service has no data or infrastructure dependencies',
      () {
        const service =
            'core/channels/domain/studio_patchbay_routing_service.dart';
        final node = report.files[service];
        expect(
          node,
          isNotNull,
          reason: 'Patchbay service must exist in the graph.',
        );
        final forbidden = node!.edges.where((edge) {
          if (edge.isExternal) return false;
          final segments = edge.target.split('/');
          return segments.contains('data') ||
              segments.contains('infrastructure');
        }).toList();
        expect(
          forbidden,
          isEmpty,
          reason: 'Forbidden patchbay dependencies: $forbidden',
        );
      },
    );

    test('core/ layer has zero imports from features/, mcp/, or app/', () {
      final coreViolations = report.violations
          .where((v) => v.rule == ArchitectureRuleId.coreIsolation)
          .where((v) => !kAllowlistedBoundaryViolationKeys.contains(v.key))
          .toList();

      expect(
        coreViolations,
        isEmpty,
        reason:
            'core/ isolation violations found:\n${coreViolations.join('\n')}',
      );
    });

    test('presentation/ has zero data/ or infrastructure/ imports (ARCH-04)', () {
      final violations = report.violations
          .where((v) => v.rule == ArchitectureRuleId.presentationBoundary)
          .toList();

      expect(
        violations,
        isEmpty,
        reason:
            'presentation -> data/infrastructure violations found:\n${violations.join('\n')}',
      );
    });

    test('ARCH-08 has no allowlisted presentation boundary exceptions', () {
      final exceptions = kAllowlistedBoundaryViolations
          .where((entry) => entry.key.startsWith('presentationBoundary:'))
          .toList();

      expect(
        exceptions,
        isEmpty,
        reason:
            'ARCH-08 requires zero presentationBoundary exceptions:\n$exceptions',
      );
    });

    test(
      'file-level import graph introduces zero new Tarjan SCC cycles (ARCH-02 allowlist)',
      () {
        final unexpected = report.fileSccs
            .where((scc) => !kAllowlistedFileSccKeys.contains(scc.canonicalKey))
            .toList();

        expect(
          unexpected,
          isEmpty,
          reason:
              'New file-level SCC cycles detected:\n${unexpected.join('\n')}',
        );
      },
    );

    test(
      'feature-level and module-level graphs introduce zero new Tarjan SCC cycles (ARCH-02 allowlist)',
      () {
        final unexpectedFeatures = report.featureSccs
            .where(
              (scc) => !kAllowlistedFeatureSccKeys.contains(scc.canonicalKey),
            )
            .toList();
        final unexpectedModules = report.moduleSccs
            .where(
              (scc) => !kAllowlistedModuleSccKeys.contains(scc.canonicalKey),
            )
            .toList();

        expect(
          unexpectedFeatures,
          isEmpty,
          reason:
              'New or expanded feature-level SCC cycles detected:\n${unexpectedFeatures.join('\n')}',
        );
        expect(
          unexpectedModules,
          isEmpty,
          reason:
              'New or expanded module-level SCC cycles detected:\n${unexpectedModules.join('\n')}',
        );
      },
    );
  });
}
