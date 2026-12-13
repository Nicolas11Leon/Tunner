part of 'dj_hardware_console_painter.dart';

extension _DjHardwareConsolePainterControls on DjHardwareConsolePainter {
  void _paintZone(Canvas canvas, Size size, DjSkinZoneEntity zone) {
    final rect = Rect.fromLTWH(
      zone.normalizedX * size.width,
      zone.normalizedY * size.height,
      zone.normalizedWidth * size.width,
      zone.normalizedHeight * size.height,
    );

    switch (zone.controlType) {
      case DjControlType.jogWheel:
        _paintJogWheel(canvas, rect, zone);
        break;
      case DjControlType.button:
        _paintButton(canvas, rect, zone);
        break;
      case DjControlType.pad:
        _paintPerformancePad(canvas, rect, zone);
        break;
      case DjControlType.knob:
        _paintKnob(canvas, rect, zone);
        break;
      case DjControlType.fader:
        _paintFader(canvas, rect, zone);
        break;
    }

    // Overlaid Key Shortcut Badge
    if (showKeyBadges && keymapProfile != null) {
      final badge = keymapProfile!.findKeyBadgeForAction(zone.action);
      if (badge != null && badge.isNotEmpty) {
        _paintKeyBadge(canvas, rect, badge, zone.controlType);
      }
    }
  }

  void _paintJogWheel(Canvas canvas, Rect rect, DjSkinZoneEntity zone) {
    final center = rect.center;
    final radius = math.min(rect.width, rect.height) / 2.0;

    // 1. Outer Aluminum Plinth with knurling dots
    final plinthPaint = Paint()
      ..shader = RadialGradient(
        colors: [tokens.borderSubtle, tokens.panelBackground],
      ).createShader(rect);
    canvas.drawCircle(center, radius, plinthPaint);

    // Plinth outer rim stroke
    final rimPaint = Paint()
      ..color = tokens.borderHairline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, radius, rimPaint);

    // Textured Knurled Grip Ring (Pioneer / Traktor grip teeth)
    final gripPaint = Paint()
      ..color = tokens.borderHairline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (double a = 0; a < math.pi * 2; a += math.pi / 24) {
      final p1 = Offset(
        center.dx + (radius * 0.94) * math.cos(a),
        center.dy + (radius * 0.94) * math.sin(a),
      );
      final p2 = Offset(
        center.dx + (radius * 0.88) * math.cos(a),
        center.dy + (radius * 0.88) * math.sin(a),
      );
      canvas.drawLine(p1, p2, gripPaint);
    }

    // 2. Vinyl Platter (Deep carbon black with subtle circular grooves)
    final platterPaint = Paint()
      ..shader = RadialGradient(
        colors: [tokens.panelHeaderBackground, tokens.inputSurface],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 0.88));
    canvas.drawCircle(center, radius * 0.88, platterPaint);

    // Platter grooves (Concentric micro-grooves)
    final groovePaint = Paint()
      ..color = tokens.elevatedSurface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (double r = radius * 0.44; r < radius * 0.86; r += 5.5) {
      canvas.drawCircle(center, r, groovePaint);
    }

    // 3. Central Digital Display Hub (CDJ / DDJ jog screen)
    final hubRadius = radius * 0.38;
    final hubPaint = Paint()
      ..shader = RadialGradient(
        colors: [tokens.hoverSurface, tokens.inputSurface],
      ).createShader(Rect.fromCircle(center: center, radius: hubRadius));
    canvas.drawCircle(center, hubRadius, hubPaint);

    // Outer Hub LED Ring (Red / Cyan / Amber)
    final isDeckB = zone.deckId == 'deckB';
    final deckColor = isDeckB ? tokens.accentWarning : tokens.accentPrimary;
    final hubBorderPaint = Paint()
      ..color = deckColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, hubRadius, hubBorderPaint);

    // Rotating Needle / Track Marker (Sub-10ms visual tracking)
    final rotation = isDeckB ? jogRotationB : jogRotationA;
    final needleEnd = Offset(
      center.dx + (hubRadius * 0.88) * math.cos(rotation),
      center.dy + (hubRadius * 0.88) * math.sin(rotation),
    );

    final needlePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, needleEnd, needlePaint);

    // Inner Display Hub (Center Screen info)
    _paintText(
      canvas,
      isDeckB ? 'DECK B' : 'DECK A',
      Offset(center.dx, center.dy - 6.0),
      fontSize: 8.5,
      textColor: deckColor,
      bold: true,
    );
    _paintText(
      canvas,
      'VINYL',
      Offset(center.dx, center.dy + 6.0),
      fontSize: 7.0,
      textColor: tokens.textSecondary,
      bold: true,
    );
  }

  void _paintButton(Canvas canvas, Rect rect, DjSkinZoneEntity zone) {
    final isLit = zone.isLedLit;
    final isRoundPioneer =
        zone.action == DjAction.deckAPlayPause ||
        zone.action == DjAction.deckBPlayPause ||
        zone.action == DjAction.deckACue ||
        zone.action == DjAction.deckBCue;

    final baseColor = Color(zone.ledColor);

    if (isRoundPioneer) {
      // Circular Pioneer DJ Metallic Bezel Button
      final center = rect.center;
      final radius = math.min(rect.width, rect.height) / 2.0;

      // Outer bezel ring
      final bezelPaint = Paint()
        ..color = tokens.hoverSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(center, radius, bezelPaint);

      // Vivid Neon Halo Glow when button is active/lit
      if (isLit) {
        final glow = Paint()
          ..color = baseColor.withValues(alpha: 0.75)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10.0);
        canvas.drawCircle(center, radius * 0.9, glow);
      }

      // Button body
      final bodyPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            isLit ? baseColor.withValues(alpha: 0.5) : tokens.elevatedSurface,
            tokens.panelBackground,
          ],
        ).createShader(rect);
      canvas.drawCircle(center, radius * 0.88, bodyPaint);

      // Illuminated Ring
      final ringPaint = Paint()
        ..color = isLit ? baseColor : baseColor.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isLit ? 2.5 : 2.0;
      canvas.drawCircle(center, radius * 0.88, ringPaint);

      // Icon / Label
      if (zone.action == DjAction.deckAPlayPause ||
          zone.action == DjAction.deckBPlayPause) {
        // Draw Triangle Play & Pause bars
        _paintPlayPauseIcon(canvas, center, isLit ? Colors.white : baseColor);
      } else {
        _paintText(
          canvas,
          'CUE',
          center,
          fontSize: 9.0,
          textColor: isLit ? Colors.white : baseColor,
          bold: true,
        );
      }
    } else {
      // Standard Rectangular Button with LED rim
      final btnRRect = RRect.fromRectAndRadius(rect, const Radius.circular(6));

      if (isLit) {
        final glow = Paint()
          ..color = baseColor.withValues(alpha: 0.4)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0);
        canvas.drawRRect(btnRRect, glow);
      }

      final btnPaint = Paint()
        ..color = isLit
            ? baseColor.withValues(alpha: 0.3)
            : tokens.panelHeaderBackground
        ..style = PaintingStyle.fill;
      canvas.drawRRect(btnRRect, btnPaint);

      final border = Paint()
        ..color = isLit ? baseColor : tokens.borderHairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawRRect(btnRRect, border);

      _paintText(
        canvas,
        zone.label,
        rect.center,
        fontSize: 8.5,
        textColor: isLit ? Colors.white : tokens.textSecondary,
        bold: true,
      );
    }
  }

  void _paintPlayPauseIcon(Canvas canvas, Offset center, Color color) {
    final iconPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Play triangle
    final path = Path();
    path.moveTo(center.dx - 4, center.dy - 4);
    path.lineTo(center.dx + 4, center.dy);
    path.lineTo(center.dx - 4, center.dy + 4);
    path.close();
    canvas.drawPath(path, iconPaint);
  }

  void _paintPerformancePad(Canvas canvas, Rect rect, DjSkinZoneEntity zone) {
    final isLit = zone.isLedLit;
    final padColor = Color(zone.ledColor);

    final padRRect = RRect.fromRectAndRadius(rect, const Radius.circular(5));

    // Glow if pressed
    if (isLit) {
      final glow = Paint()
        ..color = padColor.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8.0);
      canvas.drawRRect(padRRect, glow);
    }

    // Translucent silicone rubber body
    final padPaint = Paint()
      ..color = isLit ? padColor : tokens.elevatedSurface
      ..style = PaintingStyle.fill;
    canvas.drawRRect(padRRect, padPaint);

    final padBorder = Paint()
      ..color = isLit ? Colors.white : padColor.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(padRRect, padBorder);

    _paintText(
      canvas,
      zone.label,
      rect.center,
      fontSize: 8.0,
      textColor: isLit ? Colors.black : tokens.textPrimary,
      bold: true,
    );
  }

  void _paintKnob(Canvas canvas, Rect rect, DjSkinZoneEntity zone) {
    final center = rect.center;
    final radius = math.min(rect.width, rect.height) / 2.0;

    // Knob Perimeter Graduation Ticks (7 o'clock to 5 o'clock)
    final tickPaint = Paint()
      ..color = tokens.borderHairline
      ..strokeWidth = 1.0;
    const startAngle = math.pi * 0.75;
    const sweepAngle = math.pi * 1.5;
    for (int i = 0; i <= 10; i++) {
      final a = startAngle + (sweepAngle * (i / 10.0));
      final p1 = Offset(
        center.dx + (radius + 2.0) * math.cos(a),
        center.dy + (radius + 2.0) * math.sin(a),
      );
      final p2 = Offset(
        center.dx + (radius + 4.5) * math.cos(a),
        center.dy + (radius + 4.5) * math.sin(a),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    // Outer knob body
    final knobPaint = Paint()
      ..shader = RadialGradient(
        colors: [tokens.borderSubtle, tokens.panelBackground],
      ).createShader(rect);
    canvas.drawCircle(center, radius, knobPaint);

    final knobBorder = Paint()
      ..color = tokens.borderHairline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius, knobBorder);

    // Indicator Pip / Needle Notch oriented along real analog rotary dial
    final indicatorPaint = Paint()
      ..color = zone.isLedLit ? Color(zone.ledColor) : tokens.accentPrimary
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final value = (controlValues[zone.id] ?? 0.5).clamp(0.0, 1.0);
    final dialAngle = startAngle + (sweepAngle * value);

    final notchStart = Offset(
      center.dx + (radius * 0.25) * math.cos(dialAngle),
      center.dy + (radius * 0.25) * math.sin(dialAngle),
    );
    final notchEnd = Offset(
      center.dx + (radius * 0.85) * math.cos(dialAngle),
      center.dy + (radius * 0.85) * math.sin(dialAngle),
    );
    canvas.drawLine(notchStart, notchEnd, indicatorPaint);

    // Label under knob
    _paintText(
      canvas,
      zone.label,
      Offset(center.dx, center.dy + radius + 6.0),
      fontSize: 7.0,
      textColor: tokens.textSecondary,
    );
  }

  void _paintFader(Canvas canvas, Rect rect, DjSkinZoneEntity zone) {
    final isHorizontal = rect.width > rect.height;
    final value = (controlValues[zone.id] ?? 0.5).clamp(0.0, 1.0);

    // Track Groove
    final trackPaint = Paint()
      ..color = tokens.inputSurface
      ..style = PaintingStyle.fill;

    if (isHorizontal) {
      // Horizontal Crossfader
      final trackRect = Rect.fromCenter(
        center: rect.center,
        width: rect.width * 0.88,
        height: 6.0,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(trackRect, const Radius.circular(3)),
        trackPaint,
      );

      // Track Border
      final border = Paint()
        ..color = tokens.elevatedSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(trackRect, const Radius.circular(3)),
        border,
      );

      // Fader Cap positioned by value [0.0..1.0]
      const capWidth = 14.0;
      final minCapX = trackRect.left + (capWidth / 2);
      final maxCapX = trackRect.right - (capWidth / 2);
      final capCenterX = minCapX + (value * (maxCapX - minCapX));

      final capRect = Rect.fromCenter(
        center: Offset(capCenterX, trackRect.center.dy),
        width: capWidth,
        height: rect.height * 0.75,
      );
      _paintFaderCap(canvas, capRect);
    } else {
      // Vertical Channel Fader / Pitch Fader
      final trackRect = Rect.fromCenter(
        center: rect.center,
        width: 6.0,
        height: rect.height * 0.86,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(trackRect, const Radius.circular(3)),
        trackPaint,
      );

      // Track Border
      final border = Paint()
        ..color = tokens.elevatedSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(trackRect, const Radius.circular(3)),
        border,
      );

      // dB Level Hash Marks
      final hashPaint = Paint()
        ..color = tokens.borderHairline
        ..strokeWidth = 1.0;
      for (double y = trackRect.top + 4; y <= trackRect.bottom - 4; y += 12) {
        canvas.drawLine(
          Offset(trackRect.left - 4, y),
          Offset(trackRect.left - 1, y),
          hashPaint,
        );
        canvas.drawLine(
          Offset(trackRect.right + 1, y),
          Offset(trackRect.right + 4, y),
          hashPaint,
        );
      }

      // Fader Cap positioned by value [0.0..1.0] (1.0 at top, 0.0 at bottom)
      const capHeight = 12.0;
      final minCapY = trackRect.bottom - (capHeight / 2);
      final maxCapY = trackRect.top + (capHeight / 2);
      final capCenterY = minCapY - (value * (minCapY - maxCapY));

      final capRect = Rect.fromCenter(
        center: Offset(trackRect.center.dx, capCenterY),
        width: rect.width * 0.75,
        height: capHeight,
      );
      _paintFaderCap(canvas, capRect);
    }

    _paintText(
      canvas,
      zone.label,
      Offset(rect.center.dx, rect.bottom + 5.0),
      fontSize: 7.0,
      textColor: tokens.textSecondary,
    );
  }

  void _paintFaderCap(Canvas canvas, Rect capRect) {
    final capPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [tokens.textPrimary, tokens.textMuted],
      ).createShader(capRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(capRect, const Radius.circular(2)),
      capPaint,
    );

    // Center white indicator line
    final linePaint = Paint()
      ..color = tokens.textPrimary
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(capRect.left, capRect.center.dy),
      Offset(capRect.right, capRect.center.dy),
      linePaint,
    );
  }

  void _paintKeyBadge(
    Canvas canvas,
    Rect rect,
    String badge,
    DjControlType type,
  ) {
    // Determine optimal position for the key badge based on control type
    final badgeWidth = math.max(18.0, badge.length * 7.0 + 8.0);
    const badgeHeight = 13.0;

    Offset badgeCenter;
    if (type == DjControlType.jogWheel) {
      badgeCenter = Offset(rect.center.dx, rect.bottom - 12);
    } else if (type == DjControlType.fader) {
      badgeCenter = Offset(rect.center.dx, rect.top - 6);
    } else {
      badgeCenter = Offset(rect.right - 2, rect.top + 2);
    }

    final badgeRect = Rect.fromCenter(
      center: badgeCenter,
      width: badgeWidth,
      height: badgeHeight,
    );

    // Pill background
    final bgPaint = Paint()..color = tokens.panelBackground;
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(3)),
      bgPaint,
    );

    final borderPaint = Paint()
      ..color = tokens.accentPrimary.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(3)),
      borderPaint,
    );

    _paintText(
      canvas,
      badge,
      badgeCenter,
      fontSize: 7.5,
      textColor: tokens.accentPrimary,
      bold: true,
    );
  }
}
