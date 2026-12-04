import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';

class DjQuickLoadChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const DjQuickLoadChip({
    super.key,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? StudioThemeScope.tokensOf(context).accentPrimary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: effectiveColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: effectiveColor.withValues(alpha: 0.4)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: effectiveColor,
            fontSize: 9,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class DjQuickScrubChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final StudioIconId? studioIconId;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;

  const DjQuickScrubChip({
    super.key,
    required this.label,
    this.icon,
    this.studioIconId,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final effectiveColor = color ?? tokens.textSecondary;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: tokens.textPrimary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (studioIconId != null)
                StudioIcon(
                  studioIconId!,
                  size: 12,
                  color: effectiveColor,
                  tintCustomAsset: true,
                )
              else
                Icon(
                  icon ?? Icons.fast_forward,
                  size: 12,
                  color: effectiveColor,
                ),
              const SizedBox(width: 2),
              Text(
                label,
                style: TextStyle(
                  color: effectiveColor,
                  fontSize: 9.5,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
