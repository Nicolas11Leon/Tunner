import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/domain/studio_design_system_compliance_audit.dart';

void main() {
  test(
    'StudioDesignSystemComplianceAudit flags raw Icons & Color literals',
    () {
      expect(
        StudioDesignSystemComplianceAudit.findViolations(
          'Icon(Icons.play_arrow)',
        ),
        isNotEmpty,
      );
      expect(
        StudioDesignSystemComplianceAudit.findViolations(
          'color: tokens.accentPrimary',
        ),
        isEmpty,
      );

      final f = File('lib/core/design_system/studio_design_tokens.dart');
      expect(f.existsSync(), isTrue);
    },
  );
}
