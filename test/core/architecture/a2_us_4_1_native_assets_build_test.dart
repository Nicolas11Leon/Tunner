import 'package:flutter_test/flutter_test.dart';
import 'dart:io';
import 'dart:convert';

void main() {
  test('A2-US-4.1: Verify Native Assets build hook configuration and artifact placement', () {
    // REQ-01: hook/build.dart must exist to configure Native Assets for compiling native/dsp/ across 5 platforms.
    final hookFile = File('hook/build.dart');
    expect(
      hookFile.existsSync(),
      isTrue,
      reason: 'hook/build.dart must be present for Native Assets compilation.',
    );

    // REQ-02: pubspec.yaml must declare native_assets_cli or hooks / native build dependencies as required.
    final pubspecContent = File('pubspec.yaml').readAsStringSync();
    expect(
      pubspecContent.contains('native_assets_cli') || pubspecContent.contains('hooks: true'),
      isTrue,
      reason: 'pubspec.yaml must enable hooks or reference native build tooling.',
    );

    // REQ-03: No compiled .so / .dll / .dylib binaries should be committed at the root level.
    final rootFiles = Directory('.').listSync();
    for (final entity in rootFiles) {
      if (entity is File) {
        final name = entity.path.split(Platform.pathSeparator).last;
        expect(
          name.endsWith('.so') || name.endsWith('.dll') || name.endsWith('.dylib'),
          isFalse,
          reason: 'Native binaries must not be copied to the repository root.',
        );
      }
    }
  });
}
