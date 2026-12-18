import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

enum AbMixSlot { mixA, mixB }

/// Computes loudness-matching gain offset (in dB) so Mix A and Mix B can be
/// auditioned at equal perceived LUFS without bias.
class AbMixLoudnessMatcher {
  const AbMixLoudnessMatcher._();

  static double compensationDb({
    required double mixALufs,
    required double mixBLufs,
    required AbMixSlot activeSlot,
  }) {
    if (activeSlot == AbMixSlot.mixA) return 0.0;
    final delta = (mixALufs - mixBLufs).clamp(-18.0, 18.0);
    return delta;
  }

  static double dbToLinear(double db) => math.pow(10.0, db / 20.0).toDouble();
}

class VaultAbMixComparator extends StatelessWidget {
  const VaultAbMixComparator({
    super.key,
    required this.activeSlot,
    required this.mixALabel,
    required this.mixBLabel,
    required this.mixALufs,
    required this.mixBLufs,
    required this.onSelectSlot,
    this.tokens = StudioDesignTokens.studioObsidian,
  });

  final AbMixSlot activeSlot;
  final String mixALabel;
  final String mixBLabel;
  final double mixALufs;
  final double mixBLufs;
  final ValueChanged<AbMixSlot> onSelectSlot;
  final StudioDesignTokens tokens;

  @override
  Widget build(BuildContext context) {
    final compDb = AbMixLoudnessMatcher.compensationDb(
      mixALufs: mixALufs,
      mixBLufs: mixBLufs,
      activeSlot: activeSlot,
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _slotButton(AbMixSlot.mixA, 'A: $mixALabel'),
          const SizedBox(width: 8),
          _slotButton(AbMixSlot.mixB, 'B: $mixBLabel'),
          const SizedBox(width: 12),
          Text(
            'Trim ${compDb >= 0 ? '+' : ''}${compDb.toStringAsFixed(1)} dB',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 11,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _slotButton(AbMixSlot slot, String label) {
    final selected = activeSlot == slot;
    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: selected ? tokens.accentPrimary : tokens.inputSurface,
        foregroundColor: selected ? tokens.textOnAccent : tokens.textPrimary,
      ),
      onPressed: () => onSelectSlot(slot),
      child: Text(label),
    );
  }
}
