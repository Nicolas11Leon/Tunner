import 'package:flutter_test/flutter_test.dart';

import '../../../scripts/technical_health_report.dart';

void main() {
  test('combines repeated LCOV lines without double counting', () {
    final counts = coverageCounts(
      'SF:lib/a.dart\nDA:1,0\nDA:2,1\nend_of_record\n'
      'SF:lib/a.dart\nDA:1,2\nend_of_record\n'
      'SF:lib/b.dart\nDA:1,0\nend_of_record\n',
    );
    expect(counts.covered, 2);
    expect(counts.total, 3);
  });

  test('rejects missing and malformed coverage', () {
    expect(() => coverageCounts(''), throwsFormatException);
    expect(() => coverageCounts('SF:a\nDA:bad\n'), throwsFormatException);
  });

  test('reports metrics and coverage with two decimal places', () {
    final report = healthReport(
      revision: 'abc',
      loc: 12,
      covered: 2,
      total: 3,
      fileScc: 1,
      featureScc: 2,
      moduleScc: 3,
      issues: 4,
    );
    expect(report, contains('66.67% (2/3)'));
    expect(report, contains('Issues abiertos | 4'));
  });
}
