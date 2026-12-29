import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';

void main() {
  group('US-9 Design Tokens and StudioIcon Migration Tests', () {
    testWidgets('StudioIcon renders correctly with fallback and tokens', (
      tester,
    ) async {
      final controller = StudioThemeController(
        initialTokens: StudioDesignTokens.studioOledMonochrome,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: StudioThemeScope(
            controller: controller,
            child: Builder(
              builder: (context) {
                final tokens = StudioThemeScope.tokensOf(context);
                return Container(
                  color: tokens.canvasBackground,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const StudioIcon(StudioIconId.uiSearch, size: 24),
                      Text('Play', style: TextStyle(color: tokens.textPrimary)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );

      expect(find.byType(StudioIcon), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
    });

    test(
      'Repository-wide Icons.* and hardcoded UI Color(0x...) stay below US-9 thresholds',
      () {
        final libDir = Directory('lib');
        expect(libDir.existsSync(), isTrue);

        final iconPattern = RegExp(r'\bIcons\.\w+');
        final colorPattern = RegExp(r'\bColor\(0x[0-9A-Fa-f]+');

        const colorCatalogAllowlist = <String>{
          'lib/core/theme/tunner_theme.dart',
          'lib/features/customization/presentation/theme_editor_dialog.dart',
          'lib/features/instrument/presentation/drum_pads_tactile_widget.dart',
          'lib/features/instrument/presentation/keybed_tactile_widget.dart',
        };

        var totalIcons = 0;
        var totalUiColors = 0;

        for (final entity in libDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) {
            continue;
          }
          final normalizedPath = entity.path.replaceAll('\\', '/');
          if (normalizedPath.startsWith('lib/core/design_system/') ||
              normalizedPath ==
                  'lib/features/tuner/presentation/tuner_viewmodel.dart') {
            continue;
          }

          final content = entity.readAsStringSync();
          totalIcons += iconPattern.allMatches(content).length;
          if (!colorCatalogAllowlist.contains(normalizedPath)) {
            totalUiColors += colorPattern.allMatches(content).length;
          }
        }

        expect(
          totalIcons,
          lessThan(150),
          reason:
              'Expected < 150 Icons.* remaining outside design_system/ and tuner_viewmodel.dart, found $totalIcons',
        );
        expect(
          totalUiColors,
          equals(0),
          reason:
              'Expected 0 hardcoded UI Color(0x...) outside theme/swatch/instrument catalogs, found $totalUiColors',
        );
      },
    );

    test(
      'Migrated high-density studio modules contain zero Icons.* and zero Color(0x...)',
      () {
        final iconPattern = RegExp(r'\bIcons\.\w+');
        final colorPattern = RegExp(r'\bColor\(0x[0-9A-Fa-f]+');

        const migratedFiles = <String>[
          'lib/features/navigation/presentation/studio_command_catalog_builder.dart',
          'lib/features/navigation/presentation/studio_prompt_suggestions_builder.dart',
          'lib/features/navigation/presentation/app_tool_item_ui_ext.dart',
          'lib/features/navigation/presentation/widgets/main_shell_navigation_tree.dart',
          'lib/features/navigation/presentation/quick_action_dock_widget.dart',
          'lib/features/modular_rack/presentation/rack_unit_card.dart',
          'lib/features/modular_rack/presentation/multitask_master_console_widget.dart',
          'lib/features/modular_rack/presentation/studio_patchbay_modal.dart',
          'lib/features/modular_rack/presentation/universal_instrument_search_modal.dart',
          'lib/features/dj_console/presentation/dj_console_modal.dart',
          'lib/features/dj_console/presentation/widgets/dj_workstation_master_header.dart',
          'lib/features/dj_console/presentation/widgets/dj_workstation_deck_panel.dart',
          'lib/features/dj_console/presentation/widgets/dj_workstation_mixer_stems.dart',
          'lib/features/dj_console/presentation/dj_console_model_builder_modal.dart',
          'lib/features/dj_console/presentation/dj_visual_mapping_overlay.dart',
          'lib/features/dj_console/presentation/dj_pro_workstation_panel.dart',
          'lib/features/dj_console/presentation/dj_interactive_keymap_visualizer_modal.dart',
          'lib/features/dj_console/presentation/dj_hardware_console_painter.dart',
          'lib/features/song_library/presentation/song_decomposer_modal.dart',
          'lib/features/song_library/presentation/studio_assets_modals.dart',
          'lib/features/media_vault/presentation/media_vault_workspace_modal.dart',
          'lib/features/workspaces/presentation/widgets/composition_dorico_bars.dart',
          'lib/features/workspaces/presentation/widgets/composition_canvas_toolbar.dart',
          'lib/features/score_editor/presentation/score_editor_modal.dart',
          'lib/core/file_system/presentation/studio_file_tree_tile.dart',
          'lib/core/file_system/presentation/studio_folder_tree_tile.dart',
          'lib/core/file_system/presentation/studio_explorer_action_header.dart',
          'lib/features/vocal_autotune/presentation/vocal_autotune_modal.dart',
          'lib/features/customization/presentation/theme_customization_modal.dart',
          'lib/features/audio_synthesizer/presentation/instrument_soundfont_selector_modal.dart',
          'lib/features/practice_recorder/presentation/practice_recording_player_modal.dart',
          'lib/features/universal_importer/presentation/omr_review_dialog.dart',
          'lib/features/practice_evaluator/presentation/practice_report_modal.dart',
          'lib/features/guided_lessons/presentation/guided_lessons_modal.dart',
        ];

        for (final path in migratedFiles) {
          final file = File(path);
          expect(file.existsSync(), isTrue, reason: 'Missing file: $path');
          final content = file.readAsStringSync();
          expect(
            iconPattern.allMatches(content).length,
            equals(0),
            reason: 'Expected 0 Icons.* in $path',
          );
          expect(
            colorPattern.allMatches(content).length,
            equals(0),
            reason: 'Expected 0 Color(0x...) in $path',
          );
        }
      },
    );
  });
}
