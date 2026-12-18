import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/modular_factory_presets.dart';

void main() {
  group('ModularFactoryPresetsCatalog (MODULAR-16)', () {
    test('provides factory presets for every core modular rack unit', () {
      expect(ModularFactoryPresetsCatalog.presetsForModule('lfo'), isNotEmpty);
      expect(
        ModularFactoryPresetsCatalog.presetsForModule('svf_filter'),
        isNotEmpty,
      );
      expect(ModularFactoryPresetsCatalog.presetsForModule('adsr'), isNotEmpty);
      expect(
        ModularFactoryPresetsCatalog.presetsForModule('saturator'),
        isNotEmpty,
      );
      expect(
        ModularFactoryPresetsCatalog.presetsForModule('chorus_flanger'),
        isNotEmpty,
      );
    });
  });
}
