import 'package:flutter/material.dart';

import '../studio_design_tokens.dart';
import '../studio_theme_provider.dart';

/// Selector compacto en forma de píldora segmentada para alternar entre los
/// modos globales de experiencia `Simple` y `Pro` (ADR-0363).
class StudioExperienceModeToggle extends StatelessWidget {
  /// Indica si el modo Pro (`true`) está activo; `false` representa el modo Simple.
  final bool isProMode;

  /// Callback invocado con `true` para Pro o `false` para Simple al cambiar la selección.
  final ValueChanged<bool> onChanged;

  /// Etiqueta visible del segmento Simple (por defecto `'Simple'`).
  final String simpleLabel;

  /// Etiqueta visible del segmento Pro (por defecto `'Pro'`).
  final String proLabel;

  /// Clave opcional para el segmento Simple.
  final Key? simpleKey;

  /// Clave opcional para el segmento Pro.
  final Key? proKey;

  /// Altura total del control segmentado en píxeles lógicos.
  final double height;

  const StudioExperienceModeToggle({
    super.key,
    required this.isProMode,
    required this.onChanged,
    this.simpleLabel = 'Simple',
    this.proLabel = 'Pro',
    this.simpleKey,
    this.proKey,
    this.height = 32.0,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final outerRadius = height / 2.0;
    final innerRadius = (height - 4.0) / 2.0;

    return Semantics(
      container: true,
      label: 'Modo de experiencia',
      child: Container(
        height: height,
        padding: const EdgeInsets.all(2.0),
        decoration: BoxDecoration(
          color: tokens.inputSurface,
          borderRadius: BorderRadius.circular(outerRadius),
          border: Border.all(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _buildSegment(
              key: simpleKey,
              label: simpleLabel,
              isSelected: !isProMode,
              innerRadius: innerRadius,
              tokens: tokens,
              onTap: () {
                if (isProMode) {
                  onChanged(false);
                }
              },
            ),
            const SizedBox(width: 2.0),
            _buildSegment(
              key: proKey,
              label: proLabel,
              isSelected: isProMode,
              innerRadius: innerRadius,
              tokens: tokens,
              onTap: () {
                if (!isProMode) {
                  onChanged(true);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegment({
    Key? key,
    required String label,
    required bool isSelected,
    required double innerRadius,
    required StudioDesignTokens tokens,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(innerRadius),
          hoverColor: tokens.hoverSurface,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? tokens.accentPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(innerRadius),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: isSelected ? tokens.textOnAccent : tokens.textSecondary,
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
