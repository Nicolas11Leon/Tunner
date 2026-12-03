import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/practice_recorder/domain/multitrack_session_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/transcription/domain/audio_to_score_transcription_engine.dart';
import 'package:tunner/features/transcription/domain/live_transcription_engine.dart';
import 'package:tunner/features/transcription/domain/unified_transcription_pipeline.dart';

Uint8List _synthesizeSineWav({
  required List<({double freqHz, double durationSec})> tones,
  int sampleRate = 44100,
}) {
  final counts = tones
      .map((t) => (t.durationSec * sampleRate).round())
      .toList();
  final totalSamples = counts.fold<int>(0, (a, b) => a + b);
  final dataSize = totalSamples * 2;
  final bytes = ByteData(44 + dataSize);

  void writeAscii(int offset, String s) {
    for (int i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);

  int offset = 0;
  double phase = 0.0;
  for (int idx = 0; idx < tones.length; idx++) {
    final tone = tones[idx];
    final count = counts[idx];
    final phaseInc = 2.0 * math.pi * tone.freqHz / sampleRate;
    for (int i = 0; i < count; i++) {
      final sample = tone.freqHz > 0 ? math.sin(phase) * 0.75 : 0.0;
      phase += phaseInc;
      bytes.setInt16(
        44 + (offset + i) * 2,
        (sample * 32767.0).round().clamp(-32768, 32767),
        Endian.little,
      );
    }
    offset += count;
  }

  return bytes.buffer.asUint8List();
}

SongPackage _emptyPackage({
  int bpm = 120,
  int ticksPerQuarter = theory.legacyTicksPerQuarter,
}) {
  return SongPackage(
    id: 'test_a2_us_7_2',
    title: 'A2-US-7.2 Test',
    composer: 'Test',
    genre: MusicGenre.classical,
    difficulty: SongDifficulty.intermediate,
    defaultBpm: bpm,
    tracks: const [],
    score: HierarchicalScore(
      title: 'A2-US-7.2 Test',
      baseBpm: bpm,
      schemaVersion: ticksPerQuarter == theory.ppq
          ? HierarchicalScore.currentSchemaVersion
          : HierarchicalScore.legacySchemaVersion,
      ticksPerQuarter: ticksPerQuarter,
      measures: [
        MeasureEntity(
          index: 0,
          timeSignature: TimeSignature.commonTime44,
          ticksPerQuarter: ticksPerQuarter,
          notes: const [],
        ),
      ],
    ),
  );
}

void main() {
  group('A2-US-7.2: Absolute Onset Quantization over PPQ 960 with Triplets', () {
    test(
      '1. Eliminates accumulated rhythmic drift across 16 notes on PPQ 960',
      () {
        // 16 notes of 220ms each at 120 BPM (total real time = 3520 ms).
        // At 120 BPM (500ms = 960 ticks), 3520ms = 6758.4 ticks.
        // Note-by-note quantization rounds each 220ms to 250ms (480 ticks),
        // drifting to 16 * 480 = 7680 ticks (4000ms -> +480ms error!).
        // Absolute onset quantization keeps total end tick near 6720..6840.
        const pipeline = UnifiedTranscriptionPipeline();
        final pitchTrack = <TimedPitchSample>[];
        const freqs = [261.63, 293.66]; // Do4, Re4 alternating
        const names = ['Do4', 'Re4'];

        for (int n = 0; n < 16; n++) {
          final startMs = n * 220;
          final freq = freqs[n % 2];
          final name = names[n % 2];
          for (int t = 0; t < 220; t += 20) {
            pitchTrack.add(
              TimedPitchSample(
                timeMs: startMs + t,
                frequencyHz: freq,
                centsDeviation: 0.0,
                targetNoteName: name,
              ),
            );
          }
        }

        final result = pipeline.transcribePitchTrack(
          pitchTrack: pitchTrack,
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
        );

        expect(result.score.ticksPerQuarter, equals(theory.ppq));
        expect(
          result.score.schemaVersion,
          equals(HierarchicalScore.currentSchemaVersion),
        );
        expect(result.score.isValidScore, isTrue);

        int lastPitchedEndGlobalTick = 0;
        for (int mIdx = 0; mIdx < result.score.measures.length; mIdx++) {
          final m = result.score.measures[mIdx];
          final mOffset = mIdx * m.expectedTotalTicks;
          for (final note in m.notes) {
            if (!note.isRest) {
              lastPitchedEndGlobalTick = mOffset + note.endTick;
            }
          }
        }

        // Exact end tick for 3520ms at 120 BPM is 6758.4 ticks.
        // Must be within 120 ticks (1/32nd note) — NOT drifted to 7680!
        expect((lastPitchedEndGlobalTick - 6758).abs(), lessThanOrEqualTo(120));
      },
    );

    test(
      '2a. Long notes > 16 sixteenths (6 beats = 5760 ticks) are NOT capped and emit ties across barlines',
      () {
        // 3000ms sustained La4 at 120 BPM = 6 beats = 5760 ticks PPQ 960 (24 sixteenths).
        final wavBytes = _synthesizeSineWav(
          tones: [(freqHz: 440.0, durationSec: 3.0)],
        );
        const engine = AudioToScoreTranscriptionEngine(minClarity: 0.60);

        final score = engine.transcribeAudioFile(
          audioBytes: wavBytes,
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
        );

        expect(score.ticksPerQuarter, equals(theory.ppq));
        expect(score.measures.length, greaterThanOrEqualTo(2));
        expect(score.isValidScore, isTrue);

        final pitchedNotes = score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .toList();

        final totalPitchedTicks = pitchedNotes.fold<int>(
          0,
          (sum, n) => sum + n.durationTicks,
        );
        // Must be ~5760 ticks (6 beats), definitely > 3840 (16 sixteenths).
        expect(totalPitchedTicks, greaterThan(3840));
        expect((totalPitchedTicks - 5760).abs(), lessThanOrEqualTo(240));

        // Verify cross-barline tie flags
        final m0LastPitched = score.measures[0].notes.lastWhere(
          (n) => !n.isRest,
        );
        final m1FirstPitched = score.measures[1].notes.firstWhere(
          (n) => !n.isRest,
        );
        expect(m0LastPitched.isTiedToNext, isTrue);
        expect(m1FirstPitched.tiedFromPrevious, isTrue);
      },
    );

    test(
      '2b. Within-measure non-canonical duration (1200 ticks = 960 + 240) decomposes into tied notes',
      () {
        final decomposed = RhythmicQuantizer.decomposeDuration960(
          1200,
          allowTriplets: false,
        );
        expect(decomposed, equals([960, 240]));

        // 625ms at 120 BPM = 1200 ticks PPQ 960
        const pipeline = UnifiedTranscriptionPipeline();
        final pitchTrack = List.generate(
          32,
          (i) => TimedPitchSample(
            timeMs: i * 20, // 0..620ms (+20ms last = ~640ms -> 1200 ticks)
            frequencyHz: 440.0,
            centsDeviation: 0.0,
            targetNoteName: 'La4',
          ),
        );

        final result = pipeline.transcribePitchTrack(
          pitchTrack: pitchTrack,
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
        );

        final pitched = result.score.measures.first.notes
            .where((n) => !n.isRest)
            .toList();
        expect(pitched.length, equals(2));
        expect(pitched[0].durationTicks, equals(960));
        expect(pitched[0].isTiedToNext, isTrue);
        expect(pitched[0].tiedFromPrevious, isFalse);
        expect(pitched[1].durationTicks, equals(240));
        expect(pitched[1].isTiedToNext, isFalse);
        expect(pitched[1].tiedFromPrevious, isTrue);
      },
    );

    test(
      '3. Optional triplet support on PPQ 960 grid (320 eighth-triplet and 160 sixteenth-triplet)',
      () {
        // Direct quantizer checks
        expect(
          RhythmicQuantizer.quantizeAbsoluteTick960(320, allowTriplets: true),
          equals(320),
        );
        expect(
          RhythmicQuantizer.quantizeAbsoluteTick960(160, allowTriplets: true),
          equals(160),
        );
        expect(
          RhythmicQuantizer.quantizeAbsoluteTick960(320, allowTriplets: false),
          isNot(equals(320)),
        );
        expect(
          RhythmicQuantizer.quantizeAbsoluteTick960(160, allowTriplets: false),
          isNot(equals(160)),
        );

        // End-to-end pipeline with 3 eighth-note triplets in 1 beat (500ms at 120 BPM)
        // Each triplet = 166.67ms -> 320 ticks
        const tripletPipeline = UnifiedTranscriptionPipeline(
          allowTriplets: true,
        );
        final pitchTrack = <TimedPitchSample>[];
        const freqs = [261.63, 293.66, 329.63]; // Do4, Re4, Mi4
        const names = ['Do4', 'Re4', 'Mi4'];
        for (int k = 0; k < 3; k++) {
          final start = (k * 167);
          for (int t = 0; t < 160; t += 20) {
            pitchTrack.add(
              TimedPitchSample(
                timeMs: start + t,
                frequencyHz: freqs[k],
                centsDeviation: 0.0,
                targetNoteName: names[k],
              ),
            );
          }
        }

        final result = tripletPipeline.transcribePitchTrack(
          pitchTrack: pitchTrack,
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
        );

        final pitched = result.score.measures.first.notes
            .where((n) => !n.isRest)
            .toList();
        expect(pitched.length, equals(3));
        expect(pitched[0].durationTicks, equals(320));
        expect(pitched[1].durationTicks, equals(320));
        expect(pitched[2].durationTicks, equals(320));
      },
    );

    test(
      '4. LiveTranscriptionEngine assigns dt to PREVIOUS state in timestamp mode',
      () {
        final engine = LiveTranscriptionEngine(minFramesForOnset: 2);
        engine.start(
          initialPackage: _emptyPackage(
            bpm: 120,
            ticksPerQuarter: theory.legacyTicksPerQuarter,
          ),
        );

        // At 120 BPM, 1 legacy tick = 125ms.
        // Do4 held from t=0 to t=1000ms (8 ticks = half note)
        // Re4 held from t=1000ms to t=1500ms (4 ticks = quarter note)
        engine.processPitchFrame(
          frequencyHz: 261.63,
          clarity: 0.95,
          noteName: 'Do4',
          timestampMs: 0.0,
        );
        engine.processPitchFrame(
          frequencyHz: 261.63,
          clarity: 0.95,
          noteName: 'Do4',
          timestampMs: 250.0,
        );
        // Transition at t=1000ms: the 750ms dt belongs to Do4 (total 1000ms = 8 ticks), NOT Re4!
        engine.processPitchFrame(
          frequencyHz: 293.66,
          clarity: 0.95,
          noteName: 'Re4',
          timestampMs: 1000.0,
        );
        engine.processPitchFrame(
          frequencyHz: 293.66,
          clarity: 0.95,
          noteName: 'Re4',
          timestampMs: 1250.0,
        );
        // Silence at t=1500ms: the 250ms dt belongs to Re4 (total 500ms = 4 ticks), NOT silence!
        engine.processPitchFrame(
          frequencyHz: 0.0,
          clarity: 0.0,
          noteName: '--',
          timestampMs: 1500.0,
        );

        final pkg = engine.stop()!;
        final notes = pkg.score.measures.first.notes
            .where((n) => !n.isRest)
            .toList();

        expect(notes.length, equals(2));
        expect(notes[0].noteName, equals('Do4'));
        expect(notes[0].durationTicks, equals(8));
        expect(notes[1].noteName, equals('Re4'));
        expect(notes[1].durationTicks, equals(4));
      },
    );
  });
}
