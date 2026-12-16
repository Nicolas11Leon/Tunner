import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';

void main() {
  group('TunnerThemePalette and pure DTO boundary', () {
    test('round trips through ThemePaletteData in either direction', () {
      final palette = TunnerThemePalette.createCustom(
        name: 'Stage light',
        baseStyle: 'light',
        customId: 'stage-light',
        primaryAccent: const Color(0xFF123456),
        secondaryAccent: const Color(0xFF654321),
      );
      final ThemePaletteData data = palette.toPaletteData();
      final restored = TunnerThemePalette.fromPaletteData(data);

      expect(restored.id, palette.id);
      expect(restored.mode, palette.mode);
      expect(restored.displayName, palette.displayName);
      expect(restored.isCustom, palette.isCustom);
      expect(restored.brightness, Brightness.light);
      expect(restored.scaffoldBackground, palette.scaffoldBackground);
      expect(restored.cardBackground, palette.cardBackground);
      expect(restored.staffBackground, palette.staffBackground);
      expect(restored.staffLinesColor, palette.staffLinesColor);
      expect(restored.musicalSymbolsColor, palette.musicalSymbolsColor);
      expect(restored.primaryAccent, palette.primaryAccent);
      expect(restored.secondaryAccent, palette.secondaryAccent);
      expect(restored.playheadColor, palette.playheadColor);
      expect(restored.correctPitchColor, palette.correctPitchColor);
      expect(restored.warningPitchColor, palette.warningPitchColor);
      expect(restored.errorPitchColor, palette.errorPitchColor);
      expect(restored.textColor, palette.textColor);
      expect(restored.textMutedColor, palette.textMutedColor);
      expect(
        identical(TunnerThemePalette.fromPaletteData(palette), palette),
        isTrue,
      );
    });

    test('copyWith replaces every field without losing palette values', () {
      const original = TunnerThemePalette.obsidianStudio;
      final copied = original.copyWith(
        id: 'custom-copy',
        mode: TunnerThemeMode.custom,
        displayName: 'Custom copy',
        isCustom: true,
        brightness: Brightness.light,
        scaffoldBackground: const Color(0xFF010203),
        cardBackground: const Color(0xFF111213),
        staffBackground: const Color(0xFF212223),
        staffLinesColor: const Color(0xFF313233),
        musicalSymbolsColor: const Color(0xFF414243),
        primaryAccent: const Color(0xFF515253),
        secondaryAccent: const Color(0xFF616263),
        playheadColor: const Color(0xFF717273),
        correctPitchColor: const Color(0xFF818283),
        warningPitchColor: const Color(0xFF919293),
        errorPitchColor: const Color(0xFFA1A2A3),
        textColor: const Color(0xFFB1B2B3),
        textMutedColor: const Color(0xFFC1C2C3),
      );

      expect(copied.id, 'custom-copy');
      expect(copied.mode, TunnerThemeMode.custom);
      expect(copied.displayName, 'Custom copy');
      expect(copied.isCustom, isTrue);
      expect(copied.brightness, Brightness.light);
      expect(copied.scaffoldBackground, const Color(0xFF010203));
      expect(copied.cardBackground, const Color(0xFF111213));
      expect(copied.staffBackground, const Color(0xFF212223));
      expect(copied.staffLinesColor, const Color(0xFF313233));
      expect(copied.musicalSymbolsColor, const Color(0xFF414243));
      expect(copied.primaryAccent, const Color(0xFF515253));
      expect(copied.secondaryAccent, const Color(0xFF616263));
      expect(copied.playheadColor, const Color(0xFF717273));
      expect(copied.correctPitchColor, const Color(0xFF818283));
      expect(copied.warningPitchColor, const Color(0xFF919293));
      expect(copied.errorPitchColor, const Color(0xFFA1A2A3));
      expect(copied.textColor, const Color(0xFFB1B2B3));
      expect(copied.textMutedColor, const Color(0xFFC1C2C3));
    });

    test('copyWith keeps existing fields when overrides are omitted', () {
      final palette = TunnerThemePalette.obsidianStudio;
      final copied = palette.copyWith();

      expect(copied.displayName, palette.displayName);
      expect(copied.id, palette.id);
      expect(copied.primaryAccent, palette.primaryAccent);
    });

    test(
      'parses short and ARGB hex strings and falls back on invalid colors',
      () {
        final palette = TunnerThemePalette.fromJson({
          'id': 'imported',
          'displayName': 'Imported',
          'brightness': 'light',
          'scaffoldBackground': '#123456',
          'cardBackground': '#80123456',
          'staffBackground': 'not-a-color',
          'staffLinesColor': true,
        });

        expect(palette.id, 'imported');
        expect(palette.displayName, 'Imported');
        expect(palette.brightness, Brightness.light);
        expect(palette.scaffoldBackground, const Color(0xFF123456));
        expect(palette.cardBackground, const Color(0x80123456));
        expect(palette.staffBackground, const Color(0xFF13131A));
        expect(palette.staffLinesColor, const Color(0xFF4A4A5A));
        expect(palette.primaryAccent, const Color(0xFF00E676));

        final defaults = TunnerThemePalette.fromJson(const {});
        expect(defaults.id, startsWith('custom_'));
        expect(defaults.displayName, 'Tema Personalizado');
        expect(defaults.brightness, Brightness.dark);
      },
    );

    test('uses dark contrast tokens for dark palettes', () {
      final palette = TunnerThemePalette.obsidianStudio;

      expect(palette.isDark, isTrue);
      expect(palette.onPrimaryColor, const Color(0xFF000000));
      expect(palette.dividerColor, const Color(0x26FFFFFF));
      expect(palette.subtleTextColor, const Color(0x99FFFFFF));
      expect(palette.cardBorderColor.a, closeTo(0.25, 0.001));
      expect(palette.toPaletteData().isDark, isTrue);
      expect(palette, palette.copyWith(displayName: 'Same palette identity'));
      expect(palette, isNot(TunnerThemePalette.oledPureBlack));
    });
  });
}
