import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/dj_action.dart';
import '../domain/dj_hardware_skin_entity.dart';
import '../domain/dj_keymap_profile_entity.dart';
import '../domain/dj_skin_zone_entity.dart';
import 'dj_cached_custom_paint.dart';

part 'dj_hardware_console_painter_controls.dart';

/// Renders a responsive, ultra-crisp vector skin mimicking real DJ hardware controllers.
///
/// Features authentic industrial metal textures, vinyl grooves, illuminated jog displays,
/// Pioneer/Club style play & cue buttons, rubber performance pads, rotary potentiometers with graduation ticks,
/// and overlaid interactive QWERTY key badges.
class DjHardwareConsolePainter extends CustomPainter {
  final StudioDesignTokens tokens;
  final DjHardwareSkinEntity skin;
  final DjSkinZoneEntity? selectedZone;
  final bool isLearnModeActive;
  final double jogRotationA;
  final double jogRotationB;
  final DjKeymapProfileEntity? keymapProfile;
  final bool showKeyBadges;
  final Map<String, double> controlValues;
  final DjTextLayoutCache? textLayoutCache;

  DjHardwareConsolePainter({
    this.tokens = StudioDesignTokens.studioOledMonochrome,
    required this.skin,
    this.selectedZone,
    this.isLearnModeActive = false,
    this.jogRotationA = 0.0,
    this.jogRotationB = 0.0,
    this.keymapProfile,
    this.showKeyBadges = true,
    this.controlValues = const {},
    this.textLayoutCache,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // 1. Draw Hardware Chassis (Industrial Dark Matte Brushed Aluminum)
    final chassisRect = Offset.zero & size;
    final chassisPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(skin.chassisColor), tokens.canvasBackground],
      ).createShader(chassisRect);

    final chassisRRect = RRect.fromRectAndRadius(
      chassisRect,
      const Radius.circular(12.0),
    );
    canvas.drawRRect(chassisRRect, chassisPaint);

    // Chassis bevel / outer rim border
    final borderPaint = Paint()
      ..color = tokens.hoverSurface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRRect(chassisRRect, borderPaint);

    // Corner Hex Screws (Industrial hardware feel)
    _paintCornerScrews(canvas, size);

    // Mixer section plate boundary
    _paintMixerFaceplate(canvas, size);

    // Manufacturer & Model Branding Plaque (Top Center)
    _paintBrandingPlaque(canvas, size);

    // 2. Render all interactive skin zones
    for (final zone in skin.zones) {
      _paintZone(canvas, size, zone);
    }

    // 3. Highlight selected zone in Learn Mode
    if (isLearnModeActive && selectedZone != null) {
      _paintSelectedZoneHighlight(canvas, size, selectedZone!);
    }
  }

  void _paintCornerScrews(Canvas canvas, Size size) {
    final screwOffsets = [
      const Offset(10, 10),
      Offset(size.width - 10, 10),
      Offset(10, size.height - 10),
      Offset(size.width - 10, size.height - 10),
    ];

    final screwOuter = Paint()..color = tokens.panelHeaderBackground;
    final screwInner = Paint()..color = tokens.borderHairline;
    final screwSlot = Paint()
      ..color = tokens.inputSurface
      ..strokeWidth = 1.0;

    for (final o in screwOffsets) {
      canvas.drawCircle(o, 4.0, screwOuter);
      canvas.drawCircle(o, 3.0, screwInner);
      canvas.drawLine(
        Offset(o.dx - 2.0, o.dy),
        Offset(o.dx + 2.0, o.dy),
        screwSlot,
      );
    }
  }

  void _paintMixerFaceplate(Canvas canvas, Size size) {
    final mixerLeft = size.width * 0.36;
    final mixerRight = size.width * 0.64;

    // Dark brushed steel background for central mixer
    final mixerRect = Rect.fromLTWH(
      mixerLeft,
      6,
      mixerRight - mixerLeft,
      size.height - 12,
    );
    final mixerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [tokens.panelBackground, tokens.inputSurface],
      ).createShader(mixerRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(mixerRect, const Radius.circular(6)),
      mixerPaint,
    );

    // Boundary vertical grooves
    final separatorPaint = Paint()
      ..color = tokens.elevatedSurface
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(mixerLeft, 6),
      Offset(mixerLeft, size.height - 6),
      separatorPaint,
    );
    canvas.drawLine(
      Offset(mixerRight, 6),
      Offset(mixerRight, size.height - 6),
      separatorPaint,
    );
  }

  void _paintBrandingPlaque(Canvas canvas, Size size) {
    final plaqueRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, 14),
      width: 180,
      height: 18,
    );

    final plaquePaint = Paint()..color = tokens.inputSurface;
    canvas.drawRRect(
      RRect.fromRectAndRadius(plaqueRect, const Radius.circular(4)),
      plaquePaint,
    );

    final border = Paint()
      ..color = tokens.borderSubtle
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(plaqueRect, const Radius.circular(4)),
      border,
    );

    _paintText(
      canvas,
      '${skin.manufacturer.toUpperCase()} | ${skin.name.toUpperCase()}',
      Offset(size.width * 0.5, 14),
      fontSize: 8.5,
      textColor: tokens.textSecondary,
      bold: true,
      letterSpacing: 0.8,
    );
  }

  void _paintSelectedZoneHighlight(
    Canvas canvas,
    Size size,
    DjSkinZoneEntity zone,
  ) {
    final rect = Rect.fromLTWH(
      zone.normalizedX * size.width - 4,
      zone.normalizedY * size.height - 4,
      zone.normalizedWidth * size.width + 8,
      zone.normalizedHeight * size.height + 8,
    );

    final haloPaint = Paint()
      ..color = tokens.accentWarning.withValues(alpha: 0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      haloPaint,
    );

    final highlightPaint = Paint()
      ..color = tokens.accentWarning
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      highlightPaint,
    );

    // Prompt badge over selected zone
    final bannerRect = Rect.fromCenter(
      center: Offset(rect.center.dx, rect.top - 12),
      width: 100,
      height: 16,
    );
    final bannerBg = Paint()..color = tokens.accentWarning;
    canvas.drawRRect(
      RRect.fromRectAndRadius(bannerRect, const Radius.circular(4)),
      bannerBg,
    );

    _paintText(
      canvas,
      'PULSAR TECLA',
      Offset(rect.center.dx, rect.top - 12),
      fontSize: 8.0,
      textColor: Colors.black,
      bold: true,
    );
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset position, {
    required double fontSize,
    required Color textColor,
    bool bold = false,
    double letterSpacing = 0.0,
  }) {
    final style = TextStyle(
      color: textColor,
      fontSize: fontSize,
      fontWeight: bold ? FontWeight.bold : FontWeight.w500,
      fontFamily: 'monospace',
      letterSpacing: letterSpacing,
    );

    final textPainter =
        textLayoutCache?.obtain(
          text: text,
          style: style,
          direction: TextDirection.ltr,
        ) ??
        (TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout());

    final drawOffset = Offset(
      position.dx - (textPainter.width / 2.0),
      position.dy - (textPainter.height / 2.0),
    );
    textPainter.paint(canvas, drawOffset);
    if (textLayoutCache == null) textPainter.dispose();
  }

  @override
  bool shouldRepaint(covariant DjHardwareConsolePainter oldDelegate) {
    return oldDelegate.tokens != tokens ||
        oldDelegate.skin != skin ||
        oldDelegate.selectedZone?.id != selectedZone?.id ||
        oldDelegate.isLearnModeActive != isLearnModeActive ||
        oldDelegate.jogRotationA != jogRotationA ||
        oldDelegate.jogRotationB != jogRotationB ||
        oldDelegate.showKeyBadges != showKeyBadges ||
        oldDelegate.keymapProfile != keymapProfile ||
        !mapEquals(oldDelegate.controlValues, controlValues);
  }
}
