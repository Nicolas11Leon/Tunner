import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/instrument/domain/bass_studio_engine.dart';
import 'package:tunner/features/instrument/domain/drums_studio_engine.dart';
import 'package:tunner/features/instrument/domain/instrument_dsp_utils.dart';
import 'package:tunner/features/instrument/domain/piano_studio_engine.dart';
import 'package:tunner/features/instrument/presentation/bass_garageband_studio_widget.dart';
import 'package:tunner/features/instrument/presentation/drums_garageband_studio_widget.dart';
import 'package:tunner/features/instrument/presentation/piano_garageband_studio_widget.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

void main() {
  group('PianoStudioEngine Pure Dart', () {
    test(
      'resolves inversions and synthesizes non-silent Grand Staff measures',
      () {
        final rootNotes = PianoStudioEngine.resolveChordNotes(
          'C',
          baseOctave: 4,
          inversion: PianoChordInversion.root,
        );
        final firstInv = PianoStudioEngine.resolveChordNotes(
          'C',
          baseOctave: 4,
          inversion: PianoChordInversion.first,
        );
        expect(rootNotes.length, 4); // 1 bass + 3 right hand
        expect(firstInv[1].midiNote, 64); // E4 lowest right-hand in 1st inv
        expect(firstInv.last.midiNote, 72); // C5 on top

        final pcm = PianoStudioEngine.synthesizeChordPcm(
          chordName: 'Cmaj7',
          durationMs: 400,
          sampleRate: 22050,
        );
        double sumSq = 0.0;
        for (final s in pcm) {
          sumSq += s * s;
        }
        expect(math.sqrt(sumSq / pcm.length), greaterThan(0.05));

        for (final pattern in PianoCompPattern.values) {
          final measures = PianoStudioEngine.progressionToMeasures(
            chords: const ['C', 'G', 'Am', 'F'],
            pattern: pattern,
            timeSignature: pattern == PianoCompPattern.waltzComping
                ? TimeSignature.waltzTime34
                : TimeSignature.commonTime44,
          );
          expect(measures.length, 4);
          expect(measures.every((m) => m.isValidMeasure), isTrue);
        }
      },
    );
  });

  group('BassStudioEngine Pure Dart', () {
    test(
      'resolves 5-string low B0 range, synthesizes PCM, and builds bass clef',
      () {
        final notes5 = BassStudioEngine.resolveChordBassNotes(
          'B',
          tuning: BassTuning.fiveString,
        );
        expect(notes5.first.midiNote, 23); // B0 on 5-string bass
        expect(notes5.first.frequencyHz, closeTo(30.8677, 1e-3));

        final pcm = BassStudioEngine.synthesizeGroovePcm(
          chordName: 'Em',
          pattern: BassGroovePattern.octaveBounce,
          durationMs: 400,
          sampleRate: 22050,
        );
        double sumSq = 0.0;
        for (final s in pcm) {
          sumSq += s * s;
        }
        expect(math.sqrt(sumSq / pcm.length), greaterThan(0.05));

        for (final pattern in BassGroovePattern.values) {
          final measures = BassStudioEngine.progressionToMeasures(
            chords: const ['C', 'G', 'Am', 'F'],
            pattern: pattern,
          );
          expect(measures.length, 4);
          expect(measures.every((m) => m.isValidMeasure), isTrue);
          expect(measures.first.notes.every((n) => n.staff == 2), isTrue);
        }
      },
    );
  });

  group('DrumsStudioEngine Pure Dart', () {
    test(
      'synthesizes kit pieces, full 16-step groove WAV, and valid measures',
      () {
        for (final piece in DrumPiece.values) {
          final pcm = DrumsStudioEngine.synthesizePiecePcm(
            piece,
            durationMs: 150,
            sampleRate: 22050,
          );
          double peak = 0.0;
          for (final s in pcm) {
            if (s.abs() > peak) peak = s.abs();
          }
          expect(peak, greaterThan(0.5));
        }

        for (final preset in DrumGroovePreset.values) {
          final grid = DrumsStudioEngine.presetPattern(preset);
          final pcm = DrumsStudioEngine.synthesizePatternPcm(
            pattern: grid,
            bpm: 120.0,
            sampleRate: 16000,
          );
          final wav = InstrumentDspUtils.encodePcmToWavBytes(
            pcm,
            sampleRate: 16000,
          );
          expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');

          final measures = DrumsStudioEngine.patternToMeasures(
            pattern: grid,
            bars: 2,
          );
          expect(measures.length, 2);
          expect(measures.every((m) => m.isValidMeasure), isTrue);
        }
      },
    );
  });

  group('Piano, Bass, Drums MCP Modules & Bootstrap', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tunner_band_mcp_');
      facade = TunnerHeadlessFacade.create(workspaceDirectory: tempDir);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'registers 21 modules including piano, bass, drums and executes tools',
      () async {
        final registry = TunnerMcpBootstrap.createRegistry(facade: facade);
        expect(
          registry.registeredModules,
          containsAll(['guitar', 'piano', 'bass', 'drums']),
        );
        expect(
          registry.registeredModules.length,
          TunnerMcpBootstrap.expectedModuleCount,
        );

        final pianoRes = await registry.callTool('piano.comp_to_score', {
          'chords': ['C', 'G', 'Am', 'F'],
          'pattern': 'albertiBass',
        });
        expect(pianoRes.isError, isFalse);
        expect(pianoRes.structuredData!['allValidMeasures'], isTrue);

        final bassRes = await registry.callTool('bass.synthesize_groove_wav', {
          'chord': 'G',
          'pattern': 'walkingQuarter',
          'durationMs': 300,
          'sampleRate': 16000,
        });
        expect(bassRes.isError, isFalse);
        expect(bassRes.structuredData!['rmsAmplitude'], greaterThan(0.05));

        final drumsRes = await registry.callTool('drums.pattern_to_score', {
          'preset': 'funkGroove',
          'bars': 2,
        });
        expect(drumsRes.isError, isFalse);
        expect(drumsRes.structuredData!['allValidMeasures'], isTrue);
      },
    );
  });

  group('GarageBand Multi-Instrument Widgets', () {
    testWidgets(
      'PianoGarageBandStudioWidget triggers chords and exports score',
      (tester) async {
        final freqs = <double>[];
        List<MeasureEntity>? exported;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PianoGarageBandStudioWidget(
                  onFrequencyTriggered: freqs.add,
                  onExportProgressionToScore: (m) => exported = m,
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('piano_full_C')));
        await tester.pump();
        expect(freqs.length, 4);

        await tester.tap(find.byKey(const Key('piano_export_score_button')));
        await tester.pump();
        expect(exported, isNotNull);
        expect(exported!.every((m) => m.isValidMeasure), isTrue);
      },
    );

    testWidgets('BassGarageBandStudioWidget triggers bass and exports score', (
      tester,
    ) async {
      final freqs = <double>[];
      List<MeasureEntity>? exported;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BassGarageBandStudioWidget(
                onFrequencyTriggered: freqs.add,
                onExportProgressionToScore: (m) => exported = m,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('bass_root_C')));
      await tester.pump();
      expect(freqs.length, 1);

      await tester.tap(find.byKey(const Key('bass_export_score_button')));
      await tester.pump();
      expect(exported, isNotNull);
      expect(exported!.every((m) => m.isValidMeasure), isTrue);
    });

    testWidgets(
      'DrumsGarageBandStudioWidget toggles step, renders, and exports',
      (tester) async {
        Float32List? renderedPcm;
        List<MeasureEntity>? exported;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrumsGarageBandStudioWidget(
                  onPatternPcmGenerated: (p) => renderedPcm = p,
                  onExportPatternToScore: (m) => exported = m,
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('drum_step_kick_2')));
        await tester.tap(find.byKey(const Key('drums_render_preview_button')));
        await tester.pump();
        expect(renderedPcm, isNotNull);
        expect(renderedPcm!.length, greaterThan(1000));

        await tester.tap(find.byKey(const Key('drums_export_score_button')));
        await tester.pump();
        expect(exported, isNotNull);
        expect(exported!.every((m) => m.isValidMeasure), isTrue);
      },
    );
  });
}
