import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/qa/release_readiness_audit.dart';

void main() {
  test(
    'ReleaseReadinessAudit verifies zero FLUTTER_TEST in lib/ and clean new modules',
    () {
      final summary = ReleaseReadinessAudit.scanLibDirectory('lib');
      expect(summary.dartFileCount, greaterThan(50));
      expect(summary.flutterTestLeakFiles, isEmpty);
      expect(
        summary.partDirectiveFiles.where(
          (p) =>
              p.startsWith('lib/core/qa/') ||
              p.startsWith('lib/core/design_system/'),
        ),
        isEmpty,
      );
    },
  );
}
