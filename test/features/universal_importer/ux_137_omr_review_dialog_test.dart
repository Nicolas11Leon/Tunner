import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/domain/parsed_score_result_entity.dart';
import 'package:tunner/features/universal_importer/presentation/omr_review_dialog.dart';

import '../../helpers/icon_accessibility.dart';

ParsedScoreResult _buildOmrFixture({List<String> warnings = const []}) {
  return ParsedScoreResult(
    package: SongPackage(
      id: 'ux_137_fixture',
      title: 'Estudio OMR Polifónico',
      composer: 'OMR',
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: 110,
      score: HierarchicalScore(
        title: 'Estudio OMR Polifónico',
        staffCount: 2,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: const TimeSignature(4, 4),
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 4,
                noteName: 'Do4',
                staff: 1,
                voice: 1,
              ),
              HierarchicalNote.rest(startTick: 4, durationTicks: 4),
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 8,
                noteName: 'Sol4',
                staff: 1,
                voice: 2,
              ),
            ],
          ),
          MeasureEntity(
            index: 1,
            timeSignature: const TimeSignature(4, 4),
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 16,
                noteName: 'Mi5',
                staff: 2,
                voice: 1,
              ),
            ],
          ),
        ],
      ),
      tracks: const [],
    ),
    format: 'PDF',
    totalMeasures: 2,
    totalNotes: 3,
    warnings: warnings,
  );
}

void main() {
  testWidgets(
    'Staff and Voice dropdown changes persist visually without snapping back and are returned on confirm',
    (tester) async {
      final source = _buildOmrFixture();
      final themeController = StudioThemeController(
        initialTokens: StudioDesignTokens.studioDark,
      );
      addTearDown(themeController.dispose);

      ParsedScoreResult? confirmed;
      await tester.pumpWidget(
        StudioThemeScope(
          controller: themeController,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    confirmed = await showDialog<ParsedScoreResult>(
                      context: context,
                      builder: (_) => OmrReviewDialog(result: source),
                    );
                  },
                  child: const Text('Abrir revisión'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir revisión'));
      await tester.pumpAndSettle();

      expect(find.text('Notas modificadas: 0'), findsOneWidget);
      expect(
        find.text('Revisa o ajusta las voces y staves detectadas.'),
        findsOneWidget,
      );

      // Expand measure 1 and verify initial dropdown values.
      await tester.tap(find.text('Compás 1'));
      await tester.pumpAndSettle();

      DropdownButton<int> staffDropdown0() => tester
          .widget<DropdownButton<int>>(find.byKey(const Key('omr_staff_0_0')));
      DropdownButton<int> voiceDropdown0() => tester
          .widget<DropdownButton<int>>(find.byKey(const Key('omr_voice_0_0')));

      expect(staffDropdown0().value, 1);
      expect(voiceDropdown0().value, 1);

      // Change Staff 1 -> Staff 2 on measure 0, note 0.
      await tester.tap(find.byKey(const Key('omr_staff_0_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Staff 2').last);
      await tester.pumpAndSettle();

      expect(staffDropdown0().value, 2);
      expect(
        find.descendant(
          of: find.byKey(const Key('omr_staff_0_0')),
          matching: find.text('Staff 2'),
        ),
        findsOneWidget,
      );
      expect(find.text('Notas modificadas: 1'), findsOneWidget);
      expect(find.text('Original: staff 1, voz 1'), findsOneWidget);

      // Change Voice 1 -> Voz 3 on measure 0, note 0.
      await tester.tap(find.byKey(const Key('omr_voice_0_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voz 3').last);
      await tester.pumpAndSettle();

      expect(voiceDropdown0().value, 3);
      expect(staffDropdown0().value, 2);
      expect(
        find.descendant(
          of: find.byKey(const Key('omr_voice_0_0')),
          matching: find.text('Voz 3'),
        ),
        findsOneWidget,
      );

      // Trigger a parent rebuild (theme switch) and ensure selections persist.
      themeController.setTokens(StudioDesignTokens.studioLight);
      await tester.pumpAndSettle();

      expect(staffDropdown0().value, 2);
      expect(voiceDropdown0().value, 3);

      // Expand measure 2 and change its note (index 0) from Voice 1 -> Voz 4.
      await tester.tap(find.text('Compás 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('omr_voice_1_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voz 4').last);
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<DropdownButton<int>>(find.byKey(const Key('omr_voice_1_0')))
            .value,
        4,
      );
      expect(find.text('Notas modificadas: 2'), findsOneWidget);

      // Confirm and verify returned copy vs untouched original.
      await tester.tap(find.text('Confirmar e importar'));
      await tester.pumpAndSettle();

      expect(confirmed, isNotNull);
      expect(source.package.score.measures[0].notes[0].staff, 1);
      expect(source.package.score.measures[0].notes[0].voice, 1);
      expect(source.package.score.measures[1].notes[0].voice, 1);

      expect(confirmed!.package.score.measures[0].notes[0].staff, 2);
      expect(confirmed!.package.score.measures[0].notes[0].voice, 3);
      expect(confirmed!.package.score.measures[1].notes[0].staff, 2);
      expect(confirmed!.package.score.measures[1].notes[0].voice, 4);
    },
  );

  testWidgets(
    'displays ALL result.warnings (not just first) and handles long lists without overflow',
    (tester) async {
      final warnings = [
        'Página 1: baja confianza en armadura de clave.',
        'Página 2: compás 4 incompleto (3/4 detectado).',
        'Página 3: repetición sin cierre explícito.',
        'Página 4: voz secundaria inferida en pentagrama inferior.',
      ];
      final source = _buildOmrFixture(warnings: warnings);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: OmrReviewDialog(result: source)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('omr_warnings_banner')), findsOneWidget);
      expect(find.text('4 advertencias de reconocimiento'), findsOneWidget);
      for (final warning in warnings) {
        expect(find.text(warning), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final tokens in const [
    StudioDesignTokens.studioOledMonochrome,
    StudioDesignTokens.studioLight,
  ]) {
    testWidgets(
      'warning icon is readable and its text names it in ${tokens.id} (#1530)',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final themeController = StudioThemeController(initialTokens: tokens);
        addTearDown(themeController.dispose);
        await tester.pumpWidget(
          StudioThemeScope(
            controller: themeController,
            child: MaterialApp(
              home: Scaffold(
                body: OmrReviewDialog(
                  result: _buildOmrFixture(warnings: const ['Clave dudosa']),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await loadRealIcons(tester);

        final banner = find.byKey(const Key('omr_warnings_banner'));
        final icon = find.descendant(
          of: banner,
          matching: find.byType(StudioIcon),
        );
        expect(tester.widget<StudioIcon>(icon).id, StudioIconId.uiWarning);
        expect(
          await paintedIconContrast(tester, icon),
          greaterThanOrEqualTo(minimumIconContrast),
        );
        expect(
          find.descendant(
            of: banner,
            matching: find.textContaining('dvertencia'),
          ),
          findsWidgets,
        );
        expect(unnamedImages(tester), isEmpty);
        semantics.dispose();
      },
    );
  }

  testWidgets('canceling review dialog returns null without mutating source', (
    tester,
  ) async {
    final source = _buildOmrFixture(warnings: ['Advertencia única']);
    var callbackFired = false;
    ParsedScoreResult? dialogResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                dialogResult = await showDialog<ParsedScoreResult>(
                  context: context,
                  builder: (_) => OmrReviewDialog(result: source),
                );
                callbackFired = true;
              },
              child: const Text('Abrir revisión'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir revisión'));
    await tester.pumpAndSettle();
    expect(find.text('1 advertencia de reconocimiento'), findsOneWidget);
    expect(find.text('Advertencia única'), findsOneWidget);

    await tester.tap(find.text('Compás 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('omr_staff_0_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Staff 2').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancelar importación'));
    await tester.pumpAndSettle();

    expect(callbackFired, isTrue);
    expect(dialogResult, isNull);
    expect(source.package.score.measures[0].notes[0].staff, 1);
  });
}
