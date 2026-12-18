import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/domain/studio_icon_catalog.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

void main() {
  test('QA-01 critical design system & token paths exercise full catalog', () {
    const tokensList = [
      StudioDesignTokens.studioOledMonochrome,
      StudioDesignTokens.studioDark,
      StudioDesignTokens.studioObsidian,
      StudioDesignTokens.studioLight,
      StudioDesignTokens.obsidianPro,
      StudioDesignTokens.neve88rs,
      StudioDesignTokens.cyberpunkSynth,
      StudioDesignTokens.nordCrimson,
      StudioDesignTokens.conservatoryIvory,
    ];
    for (final t in tokensList) {
      expect(t.id, isNotEmpty);
      expect(t.displayName, isNotEmpty);
      expect(t.toolbarHeight, greaterThan(0));
    }

    for (final icon in StudioIconId.values) {
      expect(icon.name, isNotEmpty);
    }
  });
}
