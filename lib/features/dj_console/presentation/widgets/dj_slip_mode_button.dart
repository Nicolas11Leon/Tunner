import 'package:flutter/material.dart';

/// Compact Slip Mode toggle button shared across DJ deck panels.
class DjSlipModeButton extends StatelessWidget {
  final bool isSlipModeActive;
  final Color activeColor;
  final VoidCallback onPressed;

  const DjSlipModeButton({
    super.key,
    required this.isSlipModeActive,
    required this.activeColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: isSlipModeActive ? Colors.black : activeColor,
        backgroundColor: isSlipModeActive ? activeColor : Colors.transparent,
        side: BorderSide(color: activeColor),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
      ),
      child: const Text(
        'SLIP',
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
