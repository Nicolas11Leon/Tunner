import 'package:flutter/material.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

class StudioResourceSnapshot {
  const StudioResourceSnapshot({
    required this.audioCpuPercent,
    required this.ramMegabytes,
    required this.latencyMs,
  });

  final double audioCpuPercent;
  final int ramMegabytes;
  final double latencyMs;
}

/// Lightweight 1 Hz bottom-bar status pill displaying Audio CPU, RAM, and Latency.
class StudioResourceStatusPill extends StatelessWidget {
  const StudioResourceStatusPill({
    super.key,
    required this.snapshot,
    this.tokens = StudioDesignTokens.studioObsidian,
  });

  final StudioResourceSnapshot snapshot;
  final StudioDesignTokens tokens;

  @override
  Widget build(BuildContext context) {
    final cpuColor = snapshot.audioCpuPercent >= 80
        ? tokens.accentDanger
        : snapshot.audioCpuPercent >= 50
        ? tokens.accentWarning
        : tokens.accentSuccess;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.inputSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'CPU ${snapshot.audioCpuPercent.toStringAsFixed(0)}%',
            style: TextStyle(
              color: cpuColor,
              fontSize: 11,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'RAM ${snapshot.ramMegabytes}MB',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 11,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${snapshot.latencyMs.toStringAsFixed(1)} ms',
            style: TextStyle(
              color: tokens.accentPrimary,
              fontSize: 11,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
