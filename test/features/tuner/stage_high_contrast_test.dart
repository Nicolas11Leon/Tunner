import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/presentation/widgets/essential_tuner_panel.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
}

void main() {
  const palette = TunnerThemePalette.stageHighContrast;

  test(
    'stage preset is selectable and has readable text and status colors',
    () {
      expect(TunnerThemePalette.allPresets, contains(palette));
      expect(TunnerThemePalette.fromMode(palette.mode), same(palette));
      for (final color in [
        palette.textColor,
        palette.textMutedColor,
        palette.correctPitchColor,
        palette.warningPitchColor,
        palette.errorPitchColor,
      ]) {
        expect(
          contrast(color, palette.cardBackground),
          greaterThanOrEqualTo(7),
        );
      }
    },
  );

  testWidgets('stage mode enlarges the essential readout', (tester) async {
    final vm = TunerViewModel();
    addTearDown(vm.dispose);
    vm.setPaletteById(palette.id);
    expect(vm.currentPalette.id, palette.id);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EssentialTunerPanel(viewModel: vm, palette: palette),
        ),
      ),
    );
    final note = tester.widget<Text>(
      find.byKey(const Key('essential_note_display')),
    );
    expect(note.style?.fontSize, 120);
  });
}
