import 'dart:async';

import 'package:flutter/material.dart';

import '../atoms/studio_icon.dart';
import '../domain/studio_icon_catalog.dart';
import '../studio_theme_provider.dart';

/// Sección colapsable de divulgación progresiva para controles avanzados.
///
/// Forma parte de la arquitectura `Simple | Pro` (ADR-0363): mantiene limpias
/// las vistas en modo Simple ofreciendo acceso inmediato a ajustes expertos
/// mediante un cajón expandible estilizado con [StudioThemeScope.tokensOf].
class StudioAdvancedSection extends StatefulWidget {
  /// Título principal de la cabecera del cajón (por defecto `'Ajustes avanzados'`).
  final String title;

  /// Subtítulo descriptivo opcional mostrado bajo el título.
  final String? subtitle;

  /// Estado inicial de expansión (por defecto `false`, colapsado).
  final bool initiallyExpanded;

  /// Callback opcional invocado cada vez que cambia el estado de expansión.
  final ValueChanged<bool>? onExpansionChanged;

  /// Contenido avanzado mostrado cuando la sección está expandida.
  final Widget child;

  /// Clave semántica opcional aplicada al botón de cabecera para pruebas y accesibilidad.
  final Key? headerKey;

  /// Relleno interno aplicado alrededor de [child] cuando está expandido.
  final EdgeInsetsGeometry contentPadding;

  const StudioAdvancedSection({
    super.key,
    this.title = 'Ajustes avanzados',
    this.subtitle,
    this.initiallyExpanded = false,
    this.onExpansionChanged,
    required this.child,
    this.headerKey,
    this.contentPadding = const EdgeInsets.fromLTRB(12.0, 0.0, 12.0, 12.0),
  });

  @override
  State<StudioAdvancedSection> createState() => _StudioAdvancedSectionState();
}

class _StudioAdvancedSectionState extends State<StudioAdvancedSection>
    with SingleTickerProviderStateMixin {
  static const Duration _animationDuration = Duration(milliseconds: 200);
  static const double _minHeaderHeight = 44.0;

  late final AnimationController _controller;
  late final Animation<double> _heightFactor;
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
    _controller = AnimationController(
      duration: _animationDuration,
      vsync: this,
      value: _isExpanded ? 1.0 : 0.0,
    );
    _heightFactor = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
    _controller.addStatusListener(_handleAnimationStatus);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  void _toggleExpansion() {
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        unawaited(_controller.forward());
      } else {
        unawaited(_controller.reverse());
      }
    });
    widget.onExpansionChanged?.call(_isExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final bool isClosed = !_isExpanded && _controller.isDismissed;
    final hasSubtitle =
        widget.subtitle != null && widget.subtitle!.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(tokens.radiusMedium),
        border: Border.all(
          color: _isExpanded
              ? tokens.borderFocus.withValues(alpha: 0.45)
              : tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            button: true,
            expanded: _isExpanded,
            label: widget.title,
            hint: hasSubtitle ? widget.subtitle : null,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: widget.headerKey,
                onTap: _toggleExpansion,
                borderRadius: BorderRadius.circular(tokens.radiusMedium),
                hoverColor: tokens.hoverSurface,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: _minHeaderHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12.0,
                      vertical: 10.0,
                    ),
                    child: Row(
                      children: <Widget>[
                        StudioIcon(
                          StudioIconId.uiSettings,
                          size: 16.0,
                          color: _isExpanded
                              ? tokens.accentPrimary
                              : tokens.textSecondary,
                          tintCustomAsset: true,
                        ),
                        const SizedBox(width: 10.0),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                widget.title,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (hasSubtitle) ...<Widget>[
                                const SizedBox(height: 2.0),
                                Text(
                                  widget.subtitle!,
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 11.0,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8.0),
                        AnimatedRotation(
                          turns: _isExpanded ? 0.5 : 0.0,
                          duration: _animationDuration,
                          curve: Curves.easeInOutCubic,
                          child: SizedBox(
                            width: 18.0,
                            height: 18.0,
                            child: CustomPaint(
                              painter: _ChevronDownPainter(
                                color: _isExpanded
                                    ? tokens.accentPrimary
                                    : tokens.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!isClosed)
            AnimatedBuilder(
              animation: _heightFactor,
              builder: (context, child) {
                return ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: _heightFactor.value,
                    child: child,
                  ),
                );
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    height: tokens.borderWidth,
                    color: tokens.borderSubtle,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 10.0),
                    child: Padding(
                      padding: widget.contentPadding,
                      child: widget.child,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ChevronDownPainter extends CustomPainter {
  final Color color;

  const _ChevronDownPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.75
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.22, size.height * 0.36)
      ..lineTo(size.width * 0.50, size.height * 0.66)
      ..lineTo(size.width * 0.78, size.height * 0.36);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ChevronDownPainter oldDelegate) =>
      oldDelegate.color != color;
}
