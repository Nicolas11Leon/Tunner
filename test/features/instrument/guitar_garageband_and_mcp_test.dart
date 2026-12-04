import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/instrument/domain/guitar_studio_engine.dart';
import 'package:tunner/features/instrument/presentation/guitar_garageband_studio_widget.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

void main() {
  group('GuitarStudioEngine Pure Dart', () {
    test(
      'all standard chords have 6 frets and resolve to valid frequencies',
      () {
        expect(GuitarStudioEngine.standardChords.length, 14);
        for (final entry in GuitarStudioEngine.standardChords.entries) {
          expect(entry.value.frets.length, 6);
          final notes = GuitarStudioEngine.resolveChordNotes(entry.key);
          expect(notes, isNotEmpty);
          for (final n in notes) {
            final expectedHz = 440.0 * math.pow(2.0, (n.midiNote - 69) / 12.0);
            expect(n.frequencyHz, closeTo(expectedHz, 1e-6));
          }
        }
      },
    );

    test('capo transposes all sounding strings by exact semitones', () {
      final base = GuitarStudioEngine.resolveChordNotes('C', capo: 0);
      final capo3 = GuitarStudioEngine.resolveChordNotes('C', capo: 3);
      expect(capo3.length, base.length);
      for (int i = 0; i < base.length; i++) {
        expect(capo3[i].midiNote, base[i].midiNote + 3);
        expect(
          capo3[i].frequencyHz / base[i].frequencyHz,
          closeTo(math.pow(2.0, 3 / 12.0), 1e-6),
        );
      }
    });

    test('dropD tuning lowers string 6 by 2 semitones', () {
      final stdE = GuitarStudioEngine.resolveChordNotes(
        'E',
        tuning: GuitarTuning.standard,
      );
      final dropDE = GuitarStudioEngine.resolveChordNotes(
        'E',
        tuning: GuitarTuning.dropD,
      );
      expect(stdE.first.stringNumber, 6);
      expect(stdE.first.midiNote, 40); // E2
      expect(dropDE.first.midiNote, 38); // D2
      expect(dropDE.first.noteName, 'Re2');
    });

    test(
      'synthesizeStrumPcm produces normalized non-silent audio and valid WAV',
      () {
        final pcm = GuitarStudioEngine.synthesizeStrumPcm(
          chordName: 'G',
          durationMs: 500,
          sampleRate: 22050,
        );
        expect(pcm.length, 11025);

        double peak = 0.0;
        double sumSq = 0.0;
        for (final s in pcm) {
          sumSq += s * s;
          if (s.abs() > peak) peak = s.abs();
        }
        final rms = math.sqrt(sumSq / pcm.length);
        expect(peak, inInclusiveRange(0.5, 0.91));
        expect(rms, greaterThan(0.05));

        final wav = GuitarStudioEngine.encodePcmToWavBytes(
          pcm,
          sampleRate: 22050,
        );
        expect(wav.length, 44 + pcm.length * 2);
        expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
        expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
        expect(ascii.decode(wav.sublist(36, 40)), 'data');
      },
    );

    test('progressionToMeasures generates valid measures for all patterns', () {
      for (final pattern in GuitarStrumPattern.values) {
        final measures = GuitarStudioEngine.progressionToMeasures(
          chords: const ['C', 'G', 'Am', 'F'],
          pattern: pattern,
          capo: 2,
          timeSignature: TimeSignature.commonTime44,
        );
        expect(measures.length, 4);
        for (int i = 0; i < measures.length; i++) {
          expect(measures[i].index, i);
          expect(
            measures[i].isValidMeasure,
            isTrue,
            reason: 'Pattern ${pattern.name} measure $i should be valid',
          );
        }
      }
    });
  });

  group('GuitarMcpModule & Bootstrap', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tunner_guitar_mcp_');
      facade = TunnerHeadlessFacade.create(workspaceDirectory: tempDir);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('registers guitar module with resource and 3 tools', () async {
      final registry = TunnerMcpBootstrap.createRegistry(facade: facade);
      expect(registry.registeredModules, contains('guitar'));
      expect(
        registry.registeredModules.length,
        TunnerMcpBootstrap.expectedModuleCount,
      );

      final res = await registry.readResource('tunner://guitar/chords');
      final decoded = jsonDecode(res.text!) as Map<String, dynamic>;
      expect(decoded['instrument'], 'guitar');
      expect(decoded['chordCount'], 14);

      final voicingRes = await registry.callTool('guitar.get_chord_voicing', {
        'chord': 'Am',
        'capo': 3,
      });
      expect(voicingRes.isError, isFalse);
      final voicingData = voicingRes.structuredData!;
      expect((voicingData['soundingNotes'] as List).length, 5);

      final scoreRes = await registry.callTool('guitar.strum_to_score', {
        'chords': ['C', 'G', 'Am', 'F'],
        'pattern': 'arpeggioPima',
        'timeSignature': '4/4',
      });
      expect(scoreRes.isError, isFalse);
      expect(scoreRes.structuredData!['measureCount'], 4);
      expect(scoreRes.structuredData!['allValidMeasures'], isTrue);

      final wavRes = await registry.callTool('guitar.synthesize_chord_wav', {
        'chord': 'D',
        'durationMs': 250,
        'sampleRate': 16000,
      });
      expect(wavRes.isError, isFalse);
      final wavBytes = base64Decode(
        wavRes.structuredData!['wavBase64'] as String,
      );
      expect(ascii.decode(wavBytes.sublist(0, 4)), 'RIFF');
      expect(wavRes.structuredData!['rmsAmplitude'], greaterThan(0.05));

      final invalidRes = await registry.callTool('guitar.get_chord_voicing', {
        'chord': 'Xmaj99',
      });
      expect(invalidRes.isError, isTrue);
    });
  });

  group('GuitarGarageBandStudioWidget', () {
    testWidgets('strums chord strips, adds to progression, and exports score', (
      tester,
    ) async {
      final triggeredFreqs = <double>[];
      Float32List? lastPcm;
      List<MeasureEntity>? exportedMeasures;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GuitarGarageBandStudioWidget(
                onFrequencyTriggered: triggeredFreqs.add,
                onStrumPcmGenerated: (pcm) => lastPcm = pcm,
                onExportProgressionToScore: (m) => exportedMeasures = m,
              ),
            ),
          ),
        ),
      );

      expect(find.text('My Guitar Studio'), findsOneWidget);
      expect(find.byKey(const Key('chord_strip_C')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chord_strip_C')));
      await tester.pump();
      expect(triggeredFreqs.length, 5); // C major has 5 sounding strings
      expect(lastPcm, isNotNull);
      expect(lastPcm!.length, greaterThan(1000));

      await tester.tap(find.byKey(const Key('add_chord_Em')));
      await tester.pump();

      await tester.tap(find.byKey(const Key('guitar_export_score_button')));
      await tester.pump();
      expect(exportedMeasures, isNotNull);
      expect(exportedMeasures!.length, 5); // C, G, Am, F + Em
      expect(exportedMeasures!.every((m) => m.isValidMeasure), isTrue);

      await tester.tap(find.text('Fretboard'));
      await tester.pump();
      expect(find.textContaining('Fretboard View'), findsOneWidget);
    });
  });
}
