import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/presentation/module_dsp_cpu_badge.dart';

void main() {
  test(
    'ModuleDspCpuMetric classifies nominal, elevated, and critical tiers',
    () {
      expect(
        const ModuleDspCpuMetric(cpuPercent: 12.4).tier,
        ModuleCpuLoadTier.nominal,
      );
      expect(
        const ModuleDspCpuMetric(cpuPercent: 64.0).tier,
        ModuleCpuLoadTier.elevated,
      );
      expect(
        const ModuleDspCpuMetric(cpuPercent: 92.5).tier,
        ModuleCpuLoadTier.critical,
      );
    },
  );

  testWidgets('ModuleDspCpuBadge renders formatted DSP percentage', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ModuleDspCpuBadge(cpuPercent: 18.7)),
      ),
    );
    expect(find.text('DSP 18.7%'), findsOneWidget);
  });
}
