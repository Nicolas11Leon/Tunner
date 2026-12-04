import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/instrument/domain/ensemble_instrument_studio_engine.dart';
import 'package:tunner/features/instrument/presentation/garageband_multi_instrument_hub_widget.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

void main() {
  group('EnsembleInstrumentStudioEngine (6 Extended Studios)', () {
    test(
      'all 6 extended studios synthesize non-silent PCM and valid measures',
      () {
        expect(SimulableStudioInstrument.values.length, 6);

        for (final inst in SimulableStudioInstrument.values) {
          for (final art in EnsembleArticulation.values) {
            final pcm = EnsembleInstrumentStudioEngine.synthesizePcm(
              instrument: inst,
              chordName: 'G',
              articulation: art,
              durationMs: 350,
              sampleRate: 22050,
            );
            double sumSq = 0.0;
            for (final s in pcm) {
              sumSq += s * s;
            }
            final rms = math.sqrt(sumSq / pcm.length);
            expect(
              rms,
              greaterThan(0.02),
              reason: '${inst.id} (${art.name}) should produce audible PCM',
            );

            final measures =
                EnsembleInstrumentStudioEngine.progressionToMeasures(
                  instrument: inst,
                  chords: const ['C', 'G', 'Am', 'F'],
                  articulation: art,
                );
            expect(measures.length, 4);
            expect(measures.every((m) => m.isValidMeasure), isTrue);
          }
        }
      },
    );
  });

  group('EnsembleStudiosMcpModule & Bootstrap', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tunner_ext_studios_');
      facade = TunnerHeadlessFacade.create(workspaceDirectory: tempDir);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'registers 23 modules and lists 10 total GarageBand-class studios',
      () async {
        final registry = TunnerMcpBootstrap.createRegistry(facade: facade);
        expect(registry.registeredModules, contains('ensemble_studios'));
        expect(
          registry.registeredModules.length,
          TunnerMcpBootstrap.expectedModuleCount,
        );

        final catRes = await registry.readResource(
          'tunner://ensemble_studios/catalog',
        );
        final catJson = jsonDecode(catRes.text!) as Map<String, dynamic>;
        expect(catJson['totalGarageBandStudios'], 10);

        final listRes = await registry.callTool(
          'ensemble_studios.list_instruments',
          {},
        );
        expect(listRes.isError, isFalse);
        expect(listRes.structuredData!['totalCount'], 10);

        final scoreRes = await registry.callTool(
          'ensemble_studios.play_to_score',
          {
            'instrument': 'strings',
            'chords': ['C', 'G', 'Am', 'F'],
            'articulation': 'sustained',
          },
        );
        expect(scoreRes.isError, isFalse);
        expect(scoreRes.structuredData!['allValidMeasures'], isTrue);

        final wavRes = await registry.callTool(
          'ensemble_studios.synthesize_wav',
          {
            'instrument': 'brass',
            'chord': 'D',
            'durationMs': 250,
            'sampleRate': 16000,
          },
        );
        expect(wavRes.isError, isFalse);
        expect(wavRes.structuredData!['rmsAmplitude'], greaterThan(0.02));
      },
    );
  });

  group('GarageBandMultiInstrumentHubWidget (10 Studios)', () {
    testWidgets(
      'switches across all 10 studio tabs, plays, and exports score',
      (tester) async {
        Float32List? lastPcm;
        List<MeasureEntity>? exported;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: GarageBandMultiInstrumentHubWidget(
                  onPcmGenerated: (p) => lastPcm = p,
                  onExportProgressionToScore: (m) => exported = m,
                ),
              ),
            ),
          ),
        );

        expect(GarageBandMultiInstrumentHubWidget.studioTabs.length, 10);

        await tester.tap(find.byKey(const Key('hub_tab_strings')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('ensemble_strip_strings_C')));
        await tester.pump();
        expect(lastPcm, isNotNull);
        expect(lastPcm!.length, greaterThan(1000));

        await tester.tap(find.byKey(const Key('ensemble_export_strings')));
        await tester.pump();
        expect(exported, isNotNull);
        expect(exported!.every((m) => m.isValidMeasure), isTrue);

        final latinTab = find.byKey(const Key('hub_tab_latin_percussion'));
        await tester.ensureVisible(latinTab);
        await tester.pumpAndSettle();
        await tester.tap(latinTab);
        await tester.pump();
        expect(find.text('Latin Percussion'), findsOneWidget);
      },
    );
  });
}
