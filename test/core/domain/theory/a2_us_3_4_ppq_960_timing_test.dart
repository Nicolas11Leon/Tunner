import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/studio_master_clock_service.dart';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_interpreter.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';
import 'package:tunner/core/packaging/domain/tunner_project_package_entity.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_file_migrator.dart';
import 'package:tunner/features/audio_synthesizer/domain/offline_score_wav_renderer.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_audio_synthesizer.dart';
import 'package:tunner/features/metronome/data/metronome_service.dart';
import 'package:tunner/features/metronome/domain/offline_metronome_track_generator.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/project_format/data/tunner_binary_project_codec.dart';
import 'package:tunner/features/project_format/data/tunner_project_file_migrator.dart';
import 'package:tunner/features/project_format/domain/tunner_project_package.dart';
import 'package:tunner/features/project_format/domain/tunner_tool_preset.dart';
import 'package:tunner/features/sheet_music/domain/hierarchical_score_migrator.dart';
import 'package:tunner/features/sheet_music/domain/score_playback_coordinator.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart'
    as score_tree;
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/transcription/domain/live_transcription_engine.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';

void main() {
  group('A2-US-3.4 Defect Reproduction & PPQ 960 Timing Core', () {
    test('Canonical ppq = 960 is divisible by 2,3,4,5,6,8,10,12,15,16,32', () {
      expect(ppq, equals(960));
      for (final divisor in const [2, 3, 4, 5, 6, 8, 10, 12, 15, 16, 32]) {
        expect(ppq % divisor, equals(0), reason: '960 must divide by $divisor');
      }
    });

    test(
      '4/32 never collapses to 0 ticks (fixes TH-02 16~/32 == 0 truncation)',
      () {
        const canonical432 = TimeSignature(4, 32);
        expect(canonical432.totalTicks, equals(480));
        expect(canonical432.totalTicks, greaterThan(0));

        const legacy432 = score_tree.TimeSignature(4, 32);
        expect(legacy432.totalTicks, greaterThan(0));
        expect(legacy432.totalTicks960, equals(480));
      },
    );

    test(
      'MusicalDuration computes exact PPQ 960 ticks for 32nds, double dots, and tuplets',
      () {
        expect(
          MusicalDuration(base: NoteDurationBase.whole).ticks,
          equals(3840),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.half).ticks,
          equals(1920),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.quarter).ticks,
          equals(960),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.eighth).ticks,
          equals(480),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.sixteenth).ticks,
          equals(240),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.thirtySecond).ticks,
          equals(120),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.sixtyFourth).ticks,
          equals(60),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.oneHundredTwentyEighth).ticks,
          equals(30),
        );

        // Single and double dots
        expect(
          MusicalDuration(base: NoteDurationBase.quarter, dots: 1).ticks,
          equals(1440),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.quarter, dots: 2).ticks,
          equals(1680),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.eighth, dots: 2).ticks,
          equals(840),
        );
        expect(
          MusicalDuration(base: NoteDurationBase.thirtySecond, dots: 2).ticks,
          equals(210),
        );

        // Triplets and quintuplets
        expect(
          MusicalDuration(
            base: NoteDurationBase.eighth,
            tuplet: TupletRatio.triplet,
          ).ticks,
          equals(320),
        );
        expect(
          MusicalDuration(
            base: NoteDurationBase.quarter,
            tuplet: TupletRatio.triplet,
          ).ticks,
          equals(640),
        );
        expect(
          MusicalDuration(
            base: NoteDurationBase.sixteenth,
            tuplet: TupletRatio.triplet,
          ).ticks,
          equals(160),
        );
        expect(
          MusicalDuration(
            base: NoteDurationBase.sixteenth,
            tuplet: TupletRatio.quintuplet,
          ).ticks,
          equals(192),
        );

        // Sum of 3 triplet eighths == 1 quarter
        final tripletEighthTicks = MusicalDuration(
          base: NoteDurationBase.eighth,
          tuplet: TupletRatio.triplet,
        ).ticks;
        expect(tripletEighthTicks * 3, equals(960));

        expect(
          () => MusicalDuration(base: NoteDurationBase.quarter, dots: 3),
          throwsRangeError,
        );
        expect(() => TupletRatio(0, 2), throwsArgumentError);
      },
    );

    test(
      'TimeSignature supports additive meters (3+2+2/8) and explicit compound beats (6/8, 9/8, 12/8)',
      () {
        final aksak78 = TimeSignature.additive([3, 2, 2], 8);
        expect(aksak78.numerator, equals(7));
        expect(aksak78.denominator, equals(8));
        expect(aksak78.isAdditive, isTrue);
        expect(aksak78.totalTicks, equals(3360));
        expect(aksak78.beatCount, equals(3));
        expect(aksak78.beatDurationsInTicks, equals([1440, 960, 960]));
        expect(aksak78.beatStartTicks, equals([0, 1440, 2400]));
        expect(aksak78.toString(), equals('3+2+2/8'));
        expect(TimeSignature.parse('3+2+2/8'), equals(aksak78));

        const compound68 = TimeSignature.compoundTime68;
        expect(compound68.isCompound, isTrue);
        expect(compound68.beatDuration.ticks, equals(1440));
        expect(compound68.beatCount, equals(2));
        expect(compound68.beatStartTicks, equals([0, 1440]));
        expect(compound68.totalTicks, equals(2880));

        const compound98 = TimeSignature.compoundTime98;
        expect(compound98.beatDuration.ticks, equals(1440));
        expect(compound98.beatCount, equals(3));
        expect(compound98.totalTicks, equals(4320));

        const compound128 = TimeSignature.compoundTime128;
        expect(compound128.beatDuration.ticks, equals(1440));
        expect(compound128.beatCount, equals(4));
        expect(compound128.totalTicks, equals(5760));
      },
    );

    test('TempoMap, KeyMap, Anacrusis, and ticksToMs math', () {
      final tempoMap = TempoMap.fromEvents([
        TempoEvent(tick: 0, bpm: 120.0),
        TempoEvent(tick: 960, bpm: 60.0),
      ]);

      expect(ticksToMs(0, tempoMap), closeTo(0.0, 1e-9));
      expect(ticksToMs(960, tempoMap), closeTo(500.0, 1e-6));
      expect(ticksToMs(1920, tempoMap), closeTo(1500.0, 1e-6));
      expect(msToTicks(1500.0, tempoMap), equals(1920));

      // Linear accelerando from 60 BPM to 120 BPM over 1 quarter (960 ticks):
      // integral of 60000 / (960 * (60 + 60*u/960)) du = 1000 * ln(2) ~= 693.14718 ms
      final accelMap = TempoMap.fromEvents([
        TempoEvent(tick: 0, bpm: 60.0, curve: TempoCurveType.linear),
        TempoEvent(tick: 960, bpm: 120.0),
      ]);
      expect(ticksToMs(960, accelMap), closeTo(693.14718056, 1e-4));

      // KeyMap
      final keyMap = KeyMap.fromChanges([
        KeyChange(tick: 0, fifths: 0, mode: KeyMode.major),
        KeyChange(tick: 3840, fifths: -2, mode: KeyMode.major),
        KeyChange(tick: 7680, fifths: 3, mode: KeyMode.minor),
      ]);
      expect(keyMap.keyAtTick(0).fifths, equals(0));
      expect(keyMap.keyAtTick(4000).fifths, equals(-2));
      expect(keyMap.keyAtTick(7680).mode, equals(KeyMode.minor));

      // Anacrusis: 1 quarter pickup in 4/4
      final pickup = Anacrusis.fromDuration(
        MusicalDuration(base: NoteDurationBase.quarter),
        TimeSignature.commonTime44,
      );
      expect(pickup.durationTicks, equals(960));
      expect(pickup.missingStartTicks, equals(2880));
      expect(pickup.measureStartTick(0), equals(0));
      expect(pickup.measureStartTick(1), equals(960));
      expect(pickup.measureStartTick(2), equals(4800));
    });

    test(
      'Metronome, playback, transcription, and MIDI use ticksToMs as single source of truth',
      () {
        const bpm = 100;
        final tempoMap = TempoMap.constant(bpm.toDouble());
        final expectedQuarterMs = ticksToMs(ppq, tempoMap);
        final expectedSubTick16Ms = ticksToMs(
          legacyTickToPpq960Factor,
          tempoMap,
        );

        // 1. Metronome (live + offline + master clock)
        expect(
          MetronomeService.computeSubTickIntervalMicros(bpm, 4),
          closeTo(expectedSubTick16Ms * 1000.0, 1e-6),
        );
        final clock = StudioMasterClockService(initialBpm: bpm.toDouble());
        addTearDown(clock.dispose);
        expect(clock.beatIntervalMs, closeTo(expectedQuarterMs, 1e-6));

        final metroTrack = const OfflineMetronomeTrackGenerator().generateTrack(
          bpm: bpm,
          numerator: 4,
          denominator: 4,
          bars: 1,
        );
        expect(
          metroTrack.durationSeconds,
          closeTo(ticksToMs(4 * ppq, tempoMap) / 1000.0, 1e-6),
        );

        // 2. Playback coordinator + Offline WAV renderer + Stem synthesizer
        final voicePool = PolyphonicVoicePool(maxPolyphony: 4);
        final coordinator = ScorePlaybackCoordinator(
          voicePool: voicePool,
          initialBpm: bpm.toDouble(),
        );
        addTearDown(coordinator.dispose);
        expect(
          coordinator.tickIntervalUs,
          equals((expectedSubTick16Ms * 1000.0).round()),
        );

        final v2Score = score_tree.HierarchicalScore(
          title: 'PPQ 960 Triplet Test',
          schemaVersion: 2,
          ticksPerQuarter: ppq,
          baseBpm: bpm,
          tempoMap: tempoMap,
          measures: [
            score_tree.MeasureEntity(
              index: 0,
              ticksPerQuarter: ppq,
              timeSignature: const score_tree.TimeSignature(4, 4),
              notes: [
                score_tree.HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 320,
                  noteName: 'Do4',
                ),
                score_tree.HierarchicalNote.note(
                  startTick: 320,
                  durationTicks: 320,
                  noteName: 'Mi4',
                ),
                score_tree.HierarchicalNote.note(
                  startTick: 640,
                  durationTicks: 320,
                  noteName: 'Sol4',
                ),
                score_tree.HierarchicalNote.rest(
                  startTick: 960,
                  durationTicks: 2880,
                ),
              ],
            ),
          ],
        );

        final events = OfflineScoreWavRenderer.extractScoreEvents(
          score: v2Score,
          bpm: bpm,
        );
        expect(events.length, equals(3));
        expect(
          events[1].startSeconds,
          closeTo(ticksToMs(320, tempoMap) / 1000.0, 1e-6),
        );
        expect(
          events[2].startSeconds,
          closeTo(ticksToMs(640, tempoMap) / 1000.0, 1e-6),
        );

        final synthDur = const StemAudioSynthesizer()
            .calculateScoreDurationSeconds(score: v2Score, bpm: bpm);
        expect(synthDur, closeTo(ticksToMs(3840, tempoMap) / 1000.0, 1e-6));

        // 3. Transcription quantizer & ms/tick mapping
        expect(
          LiveTranscriptionEngine.msPerLegacyTick(bpm),
          closeTo(expectedSubTick16Ms, 1e-6),
        );
        expect(
          RhythmicQuantizer.quantizeDuration960(325),
          equals(320), // triplet eighth
        );
        expect(
          RhythmicQuantizer.quantizeDuration960(118),
          equals(120), // 32nd note
        );
        expect(
          RhythmicQuantizer.quantizeDuration960(1675),
          equals(1680), // double-dotted quarter
        );

        // 4. MIDI exporter & DSL duration consistency
        final midiBytes = const CanonicalMidiExporter().exportScore(
          score: v2Score,
          bpm: bpm,
        );
        // v2 score exports at PPQ 960 (0x03C0)
        expect(midiBytes[12], equals(0x03));
        expect(midiBytes[13], equals(0xC0));

        expect(
          TunnerDslInterpreter.calculateDurationMs('1/4', bpm.toDouble()),
          closeTo(expectedQuarterMs, 1e-6),
        );
        expect(
          TunnerDslInterpreter.calculateDurationMs('1/16', bpm.toDouble()),
          closeTo(expectedSubTick16Ms, 1e-6),
        );
      },
    );

    test(
      'HierarchicalScoreMigrator and .tunner file migrator preserve durations, set schemaVersion=2, and create reversible .bak',
      () async {
        // Legacy v1 score in 1/16 grid (4 ticks = 1 quarter, 16 ticks = 4/4 bar)
        final legacyScore = score_tree.HierarchicalScore(
          title: 'Legacy Study',
          baseBpm: 120,
          measures: [
            score_tree.MeasureEntity(
              index: 0,
              timeSignature: score_tree.TimeSignature.commonTime44,
              notes: [
                score_tree.HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                ),
                score_tree.HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 2,
                  noteName: 'Re4',
                ),
                score_tree.HierarchicalNote.note(
                  startTick: 6,
                  durationTicks: 2,
                  noteName: 'Mi4',
                ),
                score_tree.HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 8,
                  noteName: 'Sol4',
                ),
              ],
            ),
          ],
        );
        expect(legacyScore.schemaVersion, equals(1));
        expect(legacyScore.ticksPerQuarter, equals(4));

        final migratedScore = const HierarchicalScoreMigrator().migrateToPpq960(
          legacyScore,
        );
        expect(migratedScore.schemaVersion, equals(2));
        expect(migratedScore.ticksPerQuarter, equals(960));
        expect(migratedScore.isValidScore, isTrue);
        expect(migratedScore.measures[0].notes[0].durationTicks, equals(960));
        expect(migratedScore.measures[0].notes[1].startTick, equals(960));
        expect(migratedScore.measures[0].notes[1].durationTicks, equals(480));
        expect(migratedScore.measures[0].notes[3].startTick, equals(1920));
        expect(migratedScore.measures[0].notes[3].durationTicks, equals(1920));
        expect(
          ticksToMs(
            migratedScore.measures[0].notes[0].durationTicks,
            migratedScore.effectiveTempoMap,
          ),
          closeTo(500.0, 1e-6),
        );

        final rolledBack = const HierarchicalScoreMigrator().rollbackToLegacy16(
          migratedScore,
        );
        expect(rolledBack.schemaVersion, equals(1));
        expect(rolledBack.ticksPerQuarter, equals(4));
        expect(
          rolledBack.measures[0].notes,
          equals(legacyScore.measures[0].notes),
        );

        // File-level migration with .bak on ZIP .tunner and TUNP .tunner
        final tempDir = await Directory.systemTemp.createTemp('tunner_mig_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        // 1) ZIP .tunner
        final zipCodec = const TunnerPackageCodecService();
        final zipPkg = TunnerProjectPackageEntity(
          manifest: TunnerProjectManifestEntity(
            id: 'zip_mig_1',
            title: 'Legacy Zip Project',
            schemaVersion: 1,
            createdAt: DateTime.utc(2026, 1, 1),
            modifiedAt: DateTime.utc(2026, 1, 1),
            bpm: 120.0,
          ),
          scoreJson: legacyScore.toMap(),
        );
        final zipFile = File('${tempDir.path}/legacy_zip.tunner');
        final originalZipBytes = zipCodec.encodePackage(zipPkg);
        await zipFile.writeAsBytes(originalZipBytes, flush: true);

        final zipMigrator = TunnerPackageFileMigrator();
        final zipResult = await zipMigrator.migrateFile(zipFile.path);
        expect(zipResult.migrated, isTrue);
        expect(zipResult.fromSchemaVersion, equals(1));
        expect(zipResult.toSchemaVersion, equals(2));

        final bakZipFile = File('${zipFile.path}.bak');
        expect(await bakZipFile.exists(), isTrue);
        expect(await bakZipFile.readAsBytes(), equals(originalZipBytes));

        final decodedZip = zipCodec.decodePackage(await zipFile.readAsBytes());
        expect(decodedZip.manifest.schemaVersion, equals(2));
        final restoredScore = score_tree.HierarchicalScore.fromMap(
          decodedZip.scoreJson!,
        );
        expect(restoredScore.schemaVersion, equals(2));
        expect(restoredScore.ticksPerQuarter, equals(960));
        expect(restoredScore.measures[0].notes[0].durationTicks, equals(960));

        // Idempotence when already at schemaVersion = 2
        final secondPass = await zipMigrator.migrateFile(zipFile.path);
        expect(secondPass.migrated, isFalse);
        expect(secondPass.fromSchemaVersion, equals(2));
        expect(secondPass.toSchemaVersion, equals(2));

        // Reversible restore from .bak
        await zipMigrator.restoreFromBackup(zipFile.path);
        expect(await zipFile.readAsBytes(), equals(originalZipBytes));

        // 2) TUNP binary .tunner
        final tunpCodec = TunnerBinaryProjectCodec();
        final tunpPkg = TunnerProjectPackage(
          schemaVersion: 1,
          projectId: 'tunp_mig_1',
          projectName: 'Legacy TUNP Project',
          masterBpm: 120.0,
          tools: [
            TunnerToolPreset.fromModule(
              RackModuleEntity.standard(RackModuleType.scoreNotation, 0),
            ),
          ],
          songPackages: [
            SongPackage(
              id: 'song_1',
              title: 'Legacy Study',
              composer: 'Test',
              genre: MusicGenre.classical,
              difficulty: SongDifficulty.beginner,
              defaultBpm: 120,
              score: legacyScore,
              tracks: const [],
            ),
          ],
          createdAtMicros: 1000,
          updatedAtMicros: 1000,
        );
        final tunpFile = File('${tempDir.path}/legacy_tunp.tunner');
        final originalTunpBytes = tunpCodec.encodeProject(tunpPkg);
        await tunpFile.writeAsBytes(originalTunpBytes, flush: true);

        final tunpMigrator = TunnerProjectFileMigrator();
        final tunpResult = await tunpMigrator.migrateFile(tunpFile.path);
        expect(tunpResult.migrated, isTrue);
        expect(tunpResult.toSchemaVersion, equals(2));
        expect(await File('${tunpFile.path}.bak').exists(), isTrue);

        final decodedTunp = tunpCodec.decodeProject(
          await tunpFile.readAsBytes(),
        );
        expect(decodedTunp.schemaVersion, equals(2));
        expect(decodedTunp.songPackages[0].score.schemaVersion, equals(2));
        expect(
          decodedTunp.songPackages[0].score.measures[0].notes[0].durationTicks,
          equals(960),
        );

        await tunpMigrator.restoreFromBackup(tunpFile.path);
        expect(await tunpFile.readAsBytes(), equals(originalTunpBytes));
        // Sanity check JSON validity of score map
        expect(
          jsonDecode(jsonEncode(decodedZip.scoreJson)),
          isA<Map<String, dynamic>>(),
        );
        expect(Uint8List(0).length, equals(0));
      },
    );
  });
}
