import 'package:flutter/material.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

enum ModuleCpuLoadTier { nominal, elevated, critical }

class ModuleDspCpuMetric {
  const ModuleDspCpuMetric({required this.cpuPercent});

  final double cpuPercent;

  double get clampedPercent =>
      cpuPercent.isFinite ? cpuPercent.clamp(0.0, 100.0) : 0.0;

  ModuleCpuLoadTier get tier {
    final p = clampedPercent;
    if (p >= 80.0) return ModuleCpuLoadTier.critical;
    if (p >= 50.0) return ModuleCpuLoadTier.elevated;
    return ModuleCpuLoadTier.nominal;
  }

  String get formattedLabel => '${clampedPercent.toStringAsFixed(1)}%';
}

/// Compact per-module DSP CPU badge for `RackUnitCard` headers.
class ModuleDspCpuBadge extends StatelessWidget {
  const ModuleDspCpuBadge({
    super.key,
    required this.cpuPercent,
    this.tokens = StudioDesignTokens.studioObsidian,
  });

  final double cpuPercent;
  final StudioDesignTokens tokens;

  Color _colorForTier(ModuleCpuLoadTier tier) {
    switch (tier) {
      case ModuleCpuLoadTier.nominal:
        return tokens.accentSuccess;
      case ModuleCpuLoadTier.elevated:
        return tokens.accentWarning;
      case ModuleCpuLoadTier.critical:
        return tokens.accentDanger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final metric = ModuleDspCpuMetric(cpuPercent: cpuPercent);
    final color = _colorForTier(metric.tier);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.inputSurface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        'DSP ${metric.formattedLabel}',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}
