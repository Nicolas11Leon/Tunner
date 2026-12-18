import 'package:flutter/material.dart';

/// Clamps and applies global UI scale (0.80 to 1.50) for 4K/HiDPI displays.
class StudioUiScaleConfig {
  const StudioUiScaleConfig._();

  static const double minScale = 0.80;
  static const double maxScale = 1.50;

  static double clampScale(double scale) =>
      scale.isFinite ? scale.clamp(minScale, maxScale) : 1.0;
}

class StudioUiScaleScope extends StatelessWidget {
  const StudioUiScaleScope({
    super.key,
    required this.scale,
    required this.child,
  });

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final safeScale = StudioUiScaleConfig.clampScale(scale);
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.linear(safeScale)),
      child: child,
    );
  }
}
