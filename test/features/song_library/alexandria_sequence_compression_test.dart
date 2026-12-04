import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/instrument/domain/guitar_studio_engine.dart';
import 'package:tunner/features/instrument/domain/piano_studio_engine.dart';
import 'package:tunner/features/song_library/domain/alexandria_library_catalog.dart';
import 'package:tunner/features/song_library/domain/sequence_lossless_codec.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/tunner_mcp_bootstrap.dart';

void main() {
  group('LinearSequencePcmCodec (TSEQ)', () {
    test('annihilates quadratic sequence residuals and decodes bit-exact', () {
      // Quadratic integer sequence fits safely in Int16 for 0..120.
      final samples = Int16List(120);
      for (int i = 0; i < samples.length; i++) {
        samples[i] = (i * i) - (10 * i) + 5;
      }

      final encoded = LinearSequencePcmCodec.encodePcm16(
        samples,
        sampleRate: 22050,
      );
      expect(encoded.stats.predictorOrder, greaterThanOrEqualTo(2));
      expect(encoded.stats.compressedBytes, lessThan(samples.length * 2));

      final decoded = LinearSequencePcmCodec.decodePcm16(encoded.bytes);
      expect(decoded.sampleRate, 22050);
      expect(decoded.samples.length, samples.length);
      for (int i = 0; i < samples.length; i++) {
        expect(decoded.samples[i], samples[i]);
      }
    });

    test('compresses real Guitar and Piano PCM16 audio with zero bit loss', () {
      final guitarPcm = LinearSequencePcmCodec.float32ToInt16(
        GuitarStudioEngine.synthesizeStrumPcm(
          chordName: 'C',
          durationMs: 500,
          sampleRate: 22050,
        ),
      );
      final encodedG = LinearSequencePcmCodec.encodePcm16(
        guitarPcm,
        sampleRate: 22050,
      );
      expect(encodedG.stats.compressionRatio, greaterThan(1.05));
      final decodedG = LinearSequencePcmCodec.decodePcm16(encodedG.bytes);
      expect(decodedG.samples, equals(guitarPcm));

      final pianoPcm = LinearSequencePcmCodec.float32ToInt16(
        PianoStudioEngine.synthesizeChordPcm(
          chordName: 'Am',
          durationMs: 500,
          sampleRate: 22050,
        ),
      );
      final encodedP = LinearSequencePcmCodec.encodePcm16(
        pianoPcm,
        sampleRate: 22050,
      );
      expect(encodedP.stats.compressionRatio, greaterThan(1.05));
      final decodedP = LinearSequencePcmCodec.decodePcm16(encodedP.bytes);
      expect(decodedP.samples, equals(pianoPcm));
    });
  });

  group('SymbolicSequenceCodec & AlexandriaLibraryCatalog', () {
    test('roundtrips all 8 multi-track songs losslessly at >500x vs WAV', () {
      expect(AlexandriaLibraryCatalog.presets.length, 8);

      for (final preset in AlexandriaLibraryCatalog.presets) {
        final original = preset.buildDocument();
        final encoded = SymbolicSequenceCodec.encodeSong(original);
        expect(encoded.stats.compressionRatio, greaterThan(500.0));

        final decoded = SymbolicSequenceCodec.decodeSong(encoded.bytes);
        expect(decoded.id, original.id);
        expect(decoded.title, original.title);
        expect(decoded.bpm, original.bpm);
        expect(
          decoded.tracks.keys,
          containsAll(['guitar', 'piano', 'bass', 'drums']),
        );

        for (final trackName in original.tracks.keys) {
          final origMeasures = original.tracks[trackName]!;
          final decMeasures = decoded.tracks[trackName]!;
          expect(decMeasures.length, origMeasures.length);
          for (int i = 0; i < origMeasures.length; i++) {
            expect(decMeasures[i].isValidMeasure, isTrue);
            expect(decMeasures[i].toMap(), equals(origMeasures[i].toMap()));
          }
        }
      }
    });

    test(
      'assets/alexandria_library contains valid manifest and .tunner.seq files',
      () {
        final dir = Directory('assets/alexandria_library');
        expect(dir.existsSync(), isTrue);

        final manifestFile = File('assets/alexandria_library/manifest.json');
        expect(manifestFile.existsSync(), isTrue);
        final manifest =
            jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
        expect(manifest['songCount'], 8);
        expect(
          (manifest['overallCompressionRatio'] as num),
          greaterThan(500.0),
        );

        final songs = (manifest['songs'] as List).cast<Map<String, dynamic>>();
        for (final item in songs) {
          final seqFile = File('assets/alexandria_library/${item['file']}');
          expect(seqFile.existsSync(), isTrue);
          final decoded = SymbolicSequenceCodec.decodeSong(
            seqFile.readAsBytesSync(),
          );
          expect(decoded.id, item['id']);
        }
      },
    );
  });

  group('AlexandriaLibraryMcpModule & Bootstrap', () {
    late Directory tempDir;
    late TunnerHeadlessFacade facade;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tunner_alex_mcp_');
      facade = TunnerHeadlessFacade.create(workspaceDirectory: tempDir);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'registers 22 modules and executes Alexandria MCP resource & tools',
      () async {
        final registry = TunnerMcpBootstrap.createRegistry(facade: facade);
        expect(registry.registeredModules, contains('alexandria'));
        expect(
          registry.registeredModules.length,
          TunnerMcpBootstrap.expectedModuleCount,
        );

        final catalogRes = await registry.readResource(
          'tunner://alexandria/catalog',
        );
        final catalogJson =
            jsonDecode(catalogRes.text!) as Map<String, dynamic>;
        expect(catalogJson['songCount'], 8);

        final riffRes = await registry.callTool('alexandria.get_riff_tracks', {
          'chords': ['C', 'G', 'Am', 'F'],
          'bpm': 120,
        });
        expect(riffRes.isError, isFalse);
        expect(riffRes.structuredData!['trackCount'], 4);
        expect(riffRes.structuredData!['compressionRatio'], greaterThan(200.0));

        final compressRes = await registry.callTool(
          'alexandria.compress_song',
          {'songId': 'alex_rock_anthem'},
        );
        expect(compressRes.isError, isFalse);
        expect(compressRes.structuredData!['roundtripTrackCount'], 4);

        final pcmRes = await registry.callTool(
          'alexandria.compress_pcm_lossless',
          {'chord': 'G', 'durationMs': 250, 'sampleRate': 16000},
        );
        expect(pcmRes.isError, isFalse);
        expect(pcmRes.structuredData!['bitExactLossless'], isTrue);
        expect(pcmRes.structuredData!['rmsAmplitude'], greaterThan(0.05));
      },
    );
  });
}
