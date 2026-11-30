import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../scripts/check_coverage_threshold.dart' as coverage_checker;

String _resolveDartExecutable() {
  final dartBinaryName = Platform.isWindows ? 'dart.exe' : 'dart';
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final candidate = File(
      '${dir.path}${Platform.pathSeparator}cache${Platform.pathSeparator}'
      'dart-sdk${Platform.pathSeparator}bin${Platform.pathSeparator}'
      '$dartBinaryName',
    );
    if (candidate.existsSync()) {
      return candidate.path;
    }
    final sibling = File('${dir.path}${Platform.pathSeparator}$dartBinaryName');
    if (sibling.existsSync()) {
      return sibling.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      break;
    }
    dir = parent;
  }
  return dartBinaryName;
}

void main() {
  group('A2-US-0.4 CI Multiplatform & Coverage Gate Contract', () {
    test(
      '.gitignore ignora coverage/ y no hay coverage/lcov.info rastreado en git',
      () {
        final gitignoreFile = File('.gitignore');
        expect(gitignoreFile.existsSync(), isTrue);

        final gitignoreLines = gitignoreFile
            .readAsLinesSync()
            .map((line) => line.trim())
            .toList();
        expect(
          gitignoreLines.contains('coverage/') ||
              gitignoreLines.contains('/coverage/'),
          isTrue,
          reason: '.gitignore debe ignorar el directorio coverage/',
        );

        final gitResult = Process.runSync('git', [
          'ls-files',
          'coverage/lcov.info',
        ]);
        expect(gitResult.exitCode, 0);
        expect(
          (gitResult.stdout as String).trim(),
          isEmpty,
          reason: 'coverage/lcov.info obsoleto no debe estar versionado en git',
        );
      },
    );

    test(
      'parseLcovLibCoverage suma solo registros SF:lib/... e ignora test/',
      () {
        const sampleLcov = '''
SF:lib/core/audio/a.dart
LF:100
LH:75
end_of_record
SF:lib\\core\\audio\\b.dart
LF:100
LH:65
end_of_record
SF:test/core/audio/a_test.dart
LF:500
LH:0
end_of_record
''';

        final summary = coverage_checker.parseLcovLibCoverage(sampleLcov);
        expect(summary.fileCount, 2);
        expect(summary.totalFound, 200);
        expect(summary.totalHit, 140);
        expect(summary.percent, closeTo(70.0, 1e-9));
      },
    );

    test('evaluateLcovContent falla con 69.9% y aprueba con 70.0%', () {
      const belowThreshold = '''
SF:lib/sample.dart
LF:1000
LH:699
end_of_record
''';
      const atThreshold = '''
SF:lib/sample.dart
LF:1000
LH:700
end_of_record
''';

      final failResult = coverage_checker.evaluateLcovContent(
        belowThreshold,
        minPercent: 70.0,
      );
      expect(failResult.passed, isFalse);
      expect(failResult.summary.percent, closeTo(69.9, 1e-9));

      final passResult = coverage_checker.evaluateLcovContent(
        atThreshold,
        minPercent: 70.0,
      );
      expect(passResult.passed, isTrue);
      expect(passResult.summary.percent, closeTo(70.0, 1e-9));
    });

    test(
      'CLI check_coverage_threshold.dart retorna exit 1 para 69.9%, vacio o inexistente y exit 0 para 70.0%',
      () async {
        final dartExe = _resolveDartExecutable();
        final tempDir = Directory.systemTemp.createTempSync('tunner_cov_test_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final belowFile =
            File('${tempDir.path}${Platform.pathSeparator}below.info')
              ..writeAsStringSync('''
SF:lib/sample.dart
LF:1000
LH:699
end_of_record
''');

        final passFile =
            File('${tempDir.path}${Platform.pathSeparator}pass.info')
              ..writeAsStringSync('''
SF:lib/sample.dart
LF:1000
LH:700
end_of_record
''');

        final emptyFile = File(
          '${tempDir.path}${Platform.pathSeparator}empty.info',
        )..writeAsStringSync('');

        final belowRun = await Process.run(dartExe, [
          'run',
          'scripts/check_coverage_threshold.dart',
          '--lcov=${belowFile.path}',
          '--min-percent=70.0',
        ]);
        expect(belowRun.exitCode, 1);

        final passRun = await Process.run(dartExe, [
          'run',
          'scripts/check_coverage_threshold.dart',
          '--lcov=${passFile.path}',
          '--min-percent=70.0',
        ]);
        expect(passRun.exitCode, 0, reason: '${passRun.stderr}');

        final emptyRun = await Process.run(dartExe, [
          'run',
          'scripts/check_coverage_threshold.dart',
          '--lcov=${emptyFile.path}',
          '--min-percent=70.0',
        ]);
        expect(emptyRun.exitCode, 1);

        final missingRun = await Process.run(dartExe, [
          'run',
          'scripts/check_coverage_threshold.dart',
          '--lcov=${tempDir.path}${Platform.pathSeparator}does_not_exist.info',
          '--min-percent=70.0',
        ]);
        expect(missingRun.exitCode, 1);
      },
    );

    test(
      '.github/workflows/ci.yml cumple el contrato multiplataforma, formato, cobertura y 5 targets',
      () {
        final workflowFile = File('.github/workflows/ci.yml');
        expect(workflowFile.existsSync(), isTrue);

        final content = workflowFile.readAsStringSync();

        // Matriz multiplataforma completa
        expect(content.contains('matrix:'), isTrue);
        expect(content.contains('ubuntu-latest'), isTrue);
        expect(content.contains('windows-latest'), isTrue);
        expect(content.contains('macos-latest'), isTrue);

        // Nombre de check compatible y gates de calidad
        expect(content.contains('Flutter Analyze, Test & Coverage'), isTrue);
        expect(
          content.contains('dart format --output=none --set-exit-if-changed'),
          isTrue,
        );
        expect(content.contains('flutter analyze --no-fatal-infos'), isTrue);
        expect(content.contains('flutter test --coverage'), isTrue);
        expect(content.contains('check_coverage_threshold.dart'), isTrue);
        expect(content.contains('--min-percent=70.0'), isTrue);

        // Scripts de compilacion nativa DSP
        expect(content.contains('scripts/build_native_dsp.sh'), isTrue);
        expect(content.contains('scripts/build_native_dsp.ps1'), isTrue);
        expect(File('scripts/build_native_dsp.sh').existsSync(), isTrue);
        expect(File('scripts/build_native_dsp.ps1').existsSync(), isTrue);

        // 5 targets de compilacion multiplataforma
        expect(content.contains('flutter build linux'), isTrue);
        expect(content.contains('flutter build windows'), isTrue);
        expect(content.contains('flutter build macos'), isTrue);
        expect(content.contains('flutter build apk'), isTrue);
        expect(
          RegExp(r'flutter build ios[^\n]*--no-codesign').hasMatch(content),
          isTrue,
        );
      },
    );
  });
}
