import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'A2-US-4.1: Verify Native Assets build hook configuration and artifact placement',
    () {
      // REQ-01: hook/build.dart must exist to configure Native Assets for compiling native/dsp/ across 5 platforms.
      final hookFile = File('hook/build.dart');
      expect(
        hookFile.existsSync(),
        isTrue,
        reason:
            'hook/build.dart must be present for Native Assets compilation.',
      );
      final hookContent = hookFile.readAsStringSync();
      expect(hookContent, contains('CBuilder.library'));
      expect(hookContent, contains('native/dsp/tunner_dsp.c'));

      // REQ-02: pubspec.yaml must declare hooks, code_assets and native_toolchain_c.
      final pubspecContent = File('pubspec.yaml').readAsStringSync();
      expect(pubspecContent, contains('hooks:'));
      expect(pubspecContent, contains('code_assets:'));
      expect(pubspecContent, contains('native_toolchain_c:'));

      // REQ-03: No compiled .so / .dll / .dylib binaries should be committed at the root level.
      final rootFiles = Directory('.').listSync();
      for (final entity in rootFiles) {
        if (entity is File) {
          final name = entity.path.split(Platform.pathSeparator).last;
          expect(
            name.endsWith('.so') ||
                name.endsWith('.dll') ||
                name.endsWith('.dylib'),
            isFalse,
            reason:
                'Native binaries must not be copied to the repository root.',
          );
        }
      }
    },
  );
}
