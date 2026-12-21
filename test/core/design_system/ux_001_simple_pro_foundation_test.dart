import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';
import 'package:tunner/features/tuner/presentation/controllers/tuner_vm_context.dart';

void main() {
  group('UX-001: Simple | Pro Progressive Disclosure Foundation', () {
    test(
      'AppUserSettingsEntity and TunerVmContext default to AppDisplayMode.essential',
      () {
        const freshSettings = AppUserSettingsEntity();
        expect(freshSettings.displayMode, equals(AppDisplayMode.essential));
        expect(
          AppUserSettingsEntity.defaultSettings.displayMode,
          equals(AppDisplayMode.essential),
        );
        expect(
          AppUserSettingsEntity.fromMap(const {}).displayMode,
          equals(AppDisplayMode.essential),
        );
        expect(
          AppUserSettingsEntity.fromMap(const {
            'displayMode': 'corrupt_mode',
          }).displayMode,
          equals(AppDisplayMode.essential),
        );

        final vmContext = TunerVmContext();
        addTearDown(vmContext.dispose);
        expect(vmContext.displayMode, equals(AppDisplayMode.essential));
      },
    );

    testWidgets(
      'StudioAdvancedSection defaults collapsed, exposes accessible >= 40px header, and expands/collapses smoothly',
      (tester) async {
        final events = <bool>[];
        final themeController = StudioThemeController(
          initialTokens: StudioDesignTokens.studioOledMonochrome,
        );

        await tester.pumpWidget(
          StudioThemeScope(
            controller: themeController,
            child: MaterialApp(
              home: Scaffold(
                body: StudioAdvancedSection(
                  headerKey: const Key('adv_section_header'),
                  subtitle: 'Configuración de micrófono y temperamento',
                  onExpansionChanged: events.add,
                  child: const Text('Control avanzado oculto'),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Ajustes avanzados'), findsOneWidget);
        expect(
          find.text('Configuración de micrófono y temperamento'),
          findsOneWidget,
        );
        expect(find.text('Control avanzado oculto'), findsNothing);

        final headerSize = tester.getSize(
          find.byKey(const Key('adv_section_header')),
        );
        expect(headerSize.height, greaterThanOrEqualTo(40.0));

        await tester.tap(find.byKey(const Key('adv_section_header')));
        await tester.pumpAndSettle();

        expect(events, equals(<bool>[true]));
        expect(find.text('Control avanzado oculto'), findsOneWidget);

        await tester.tap(find.byKey(const Key('adv_section_header')));
        await tester.pumpAndSettle();

        expect(events, equals(<bool>[true, false]));
        expect(find.text('Control avanzado oculto'), findsNothing);
      },
    );

    testWidgets(
      'StudioAdvancedSection supports initiallyExpanded=true and custom title',
      (tester) async {
        final themeController = StudioThemeController(
          initialTokens: StudioDesignTokens.studioLight,
        );

        await tester.pumpWidget(
          StudioThemeScope(
            controller: themeController,
            child: const MaterialApp(
              home: Scaffold(
                body: StudioAdvancedSection(
                  title: 'Opciones de afinación',
                  initiallyExpanded: true,
                  child: Text('Slider de cents'),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Opciones de afinación'), findsOneWidget);
        expect(find.text('Slider de cents'), findsOneWidget);
      },
    );

    testWidgets(
      'StudioExperienceModeToggle toggles Simple vs Pro using StudioThemeScope tokens',
      (tester) async {
        bool isPro = false;
        final calls = <bool>[];
        final themeController = StudioThemeController(
          initialTokens: StudioDesignTokens.studioObsidian,
        );

        await tester.pumpWidget(
          StudioThemeScope(
            controller: themeController,
            child: StatefulBuilder(
              builder: (context, setState) {
                return MaterialApp(
                  home: Scaffold(
                    body: StudioExperienceModeToggle(
                      isProMode: isPro,
                      simpleKey: const Key('mode_toggle_simple'),
                      proKey: const Key('mode_toggle_pro'),
                      onChanged: (nextPro) {
                        calls.add(nextPro);
                        setState(() => isPro = nextPro);
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        );

        expect(find.text('Simple'), findsOneWidget);
        expect(find.text('Pro'), findsOneWidget);

        // Tapping already-active Simple does not emit redundant change.
        await tester.tap(find.byKey(const Key('mode_toggle_simple')));
        await tester.pumpAndSettle();
        expect(calls, isEmpty);

        // Switching Simple -> Pro.
        await tester.tap(find.byKey(const Key('mode_toggle_pro')));
        await tester.pumpAndSettle();
        expect(isPro, isTrue);
        expect(calls, equals(<bool>[true]));

        // Tapping already-active Pro does not emit redundant change.
        await tester.tap(find.byKey(const Key('mode_toggle_pro')));
        await tester.pumpAndSettle();
        expect(calls, equals(<bool>[true]));

        // Switching Pro -> Simple.
        await tester.tap(find.byKey(const Key('mode_toggle_simple')));
        await tester.pumpAndSettle();
        expect(isPro, isFalse);
        expect(calls, equals(<bool>[true, false]));
      },
    );
  });
}
