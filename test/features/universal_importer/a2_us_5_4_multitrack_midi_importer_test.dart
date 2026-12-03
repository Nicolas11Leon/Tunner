import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/universal_importer/data/midi_score_parser.dart';

void main() {
  group('A2-US-5.4 Multitrack MIDI Importer Tests', () {
    const parser = MidiScoreParser();

    List<int> encodeVlq(int value) {
      if (value <= 0) return [0];
      final reversed = <int>[value & 0x7F];
      var remaining = value >> 7;
      while (remaining > 0) {
        reversed.add((remaining & 0x7F) | 0x80);
        remaining >>= 7;
      }
      return reversed.reversed.toList();
    }

    Uint8List buildSmf({
      required int format,
      required int ppq,
      required List<List<({int tick, List<int> data})>> tracks,
    }) {
      final out = BytesBuilder(copy: false);
      out.add([0x4D, 0x54, 0x68, 0x64]); // MThd
      out.add([0x00, 0x00, 0x00, 0x06]); // length 6
      out.add([(format >> 8) & 0xFF, format & 0xFF]);
      out.add([(tracks.length >> 8) & 0xFF, tracks.length & 0xFF]);
      out.add([(ppq >> 8) & 0xFF, ppq & 0xFF]);

      for (final trackEvents in tracks) {
        final sorted = List<({int tick, List<int> data})>.from(trackEvents)
          ..sort((a, b) => a.tick.compareTo(b.tick));
        final tb = BytesBuilder(copy: false);
        var prevTick = 0;
        for (final ev in sorted) {
          final delta = ev.tick - prevTick;
          tb.add(encodeVlq(delta));
          tb.add(ev.data);
          prevTick = ev.tick;
        }
        tb.add([0x00, 0xFF, 0x2F, 0x00]); // End of Track
        final trackBytes = tb.toBytes();
        out.add([0x4D, 0x54, 0x72, 0x6B]); // MTrk
        out.add([
          (trackBytes.length >> 24) & 0xFF,
          (trackBytes.length >> 16) & 0xFF,
          (trackBytes.length >> 8) & 0xFF,
          trackBytes.length & 0xFF,
        ]);
        out.add(trackBytes);
      }
      return out.toBytes();
    }

    ({int tick, List<int> data}) tempoMeta(int tick, double bpm) {
      final usPerQuarter = (60000000.0 / bpm).round();
      return (
        tick: tick,
        data: [
          0xFF,
          0x51,
          0x03,
          (usPerQuarter >> 16) & 0xFF,
          (usPerQuarter >> 8) & 0xFF,
          usPerQuarter & 0xFF,
        ],
      );
    }

    ({int tick, List<int> data}) timeSigMeta(int tick, int num, int denPower) {
      return (tick: tick, data: [0xFF, 0x58, 0x04, num, denPower, 24, 8]);
    }

    ({int tick, List<int> data}) keySigMeta(int tick, int fifths, int mode) {
      final sf = fifths < 0 ? (256 + fifths) & 0xFF : fifths & 0xFF;
      return (tick: tick, data: [0xFF, 0x59, 0x02, sf, mode & 0x01]);
    }

    ({int tick, List<int> data}) textMeta(int tick, int type, String text) {
      final encoded = utf8.encode(text);
      return (
        tick: tick,
        data: [0xFF, type, ...encodeVlq(encoded.length), ...encoded],
      );
    }

    ({int tick, List<int> data}) noteOn(
      int tick,
      int channel,
      int pitch,
      int velocity,
    ) {
      return (tick: tick, data: [0x90 | (channel & 0x0F), pitch, velocity]);
    }

    ({int tick, List<int> data}) noteOff(
      int tick,
      int channel,
      int pitch, {
      bool useNoteOnZero = false,
    }) {
      return (
        tick: tick,
        data: [(useNoteOnZero ? 0x90 : 0x80) | (channel & 0x0F), pitch, 0x00],
      );
    }

    ({int tick, List<int> data}) programChange(
      int tick,
      int channel,
      int program,
    ) {
      return (tick: tick, data: [0xC0 | (channel & 0x0F), program]);
    }

    test(
      'Preserva todos los eventos FF 51 03 en TempoMap sin sobrescribir el tempo inicial',
      () async {
        final midi = buildSmf(
          format: 1,
          ppq: 480,
          tracks: [
            [
              tempoMeta(0, 120),
              tempoMeta(1920, 60),
              tempoMeta(3840, 96),
              timeSigMeta(0, 4, 2),
            ],
            [
              noteOn(0, 0, 60, 90),
              noteOff(1920, 0, 60),
              noteOn(1920, 0, 64, 90),
              noteOff(3840, 0, 64),
              noteOn(3840, 0, 67, 90),
              noteOff(5760, 0, 67),
            ],
          ],
        );

        final result = await parser.parseScoreData(
          bytes: midi,
          fileName: 'tempo_map.mid',
        );

        final score = result.package.score;
        expect(score.baseBpm, equals(120));
        expect(result.package.defaultBpm, equals(120));
        expect(score.tempoMap, isNotNull);
        expect(score.tempoMap!.events.length, equals(3));

        expect(score.tempoMap!.events[0].tick, equals(0));
        expect(score.tempoMap!.events[0].bpm, closeTo(120.0, 0.05));

        // 1920 ticks a 480 PPQ = 3840 ticks a 960 PPQ (compas 2)
        expect(score.tempoMap!.events[1].tick, equals(3840));
        expect(score.tempoMap!.events[1].bpm, closeTo(60.0, 0.05));

        // 3840 ticks a 480 PPQ = 7680 ticks a 960 PPQ (compas 3)
        expect(score.tempoMap!.events[2].tick, equals(7680));
        expect(score.tempoMap!.events[2].bpm, closeTo(96.0, 0.05));

        // Validar integracion temporal: compas 1 (120 BPM) = 2000 ms, compas 2 (60 BPM) = 4000 ms
        expect(score.tempoMap!.ticksToMs(3840), closeTo(2000.0, 1.0));
        expect(score.tempoMap!.ticksToMs(7680), closeTo(6000.0, 1.0));
      },
    );

    test(
      'Empareja NoteOn/NoteOff en orden FIFO por (canal, pitch) sin colisiones entre pistas ni notas huerfanas',
      () async {
        final midi = buildSmf(
          format: 1,
          ppq: 480,
          tracks: [
            [tempoMeta(0, 120), timeSigMeta(0, 4, 2)],
            // Pista 1, canal 0: dos NoteOn solapados de C4 (60) + un NoteOff huerfano
            [
              noteOff(0, 0, 72), // huerfano: debe ignorarse
              noteOn(0, 0, 60, 80), // #1 C4 inicia en 0
              noteOn(240, 0, 60, 95), // #2 C4 inicia en 240 (solapado)
              noteOff(480, 0, 60), // cierra #1 -> duracion 480 (960 en PPQ 960)
              noteOff(
                960,
                0,
                60,
                useNoteOnZero: true,
              ), // cierra #2 -> duracion 720 (1440 en PPQ 960)
            ],
            // Pista 2, canal 1: mismo pitch C4 (60) simultaneo + NoteOn en canal 2 sin NoteOff antes de EOT
            [
              noteOn(0, 1, 60, 100),
              noteOff(960, 1, 60), // duracion 960 (1920 en PPQ 960)
              noteOn(
                960,
                2,
                64,
                70,
              ), // sin NoteOff explicitamente antes de EOT en 1440
              (
                tick: 1440,
                data: [0xB2, 0x07, 100],
              ), // avanza tiempo de pista hasta 1440
            ],
          ],
        );

        final result = await parser.parseScoreData(
          bytes: midi,
          fileName: 'fifo_channels.mid',
        );

        expect(result.midiParts.length, equals(3));

        final ch0Notes = result.midiParts[0].notes;
        expect(ch0Notes.length, equals(2));
        expect(ch0Notes[0].absStartTick960, equals(0));
        expect(ch0Notes[0].durationTicks960, equals(960));
        expect(ch0Notes[0].velocity, equals(80));
        expect(ch0Notes[1].absStartTick960, equals(480));
        expect(ch0Notes[1].durationTicks960, equals(1440));
        expect(ch0Notes[1].velocity, equals(95));

        final ch1Notes = result.midiParts[1].notes;
        expect(ch1Notes.length, equals(1));
        expect(ch1Notes[0].absStartTick960, equals(0));
        expect(ch1Notes[0].durationTicks960, equals(1920));
        expect(ch1Notes[0].channel, equals(1));

        // La nota sin NoteOff en canal 2 se cierra limpiamente al final de pista sin colgar ni perderse
        final ch2Notes = result.midiParts[2].notes;
        expect(ch2Notes.length, equals(1));
        expect(ch2Notes[0].absStartTick960, equals(1920));
        expect(ch2Notes[0].durationTicks960, equals(960));
        expect(result.hasWarnings, isTrue);
      },
    );

    test(
      'Genera una Part independiente por pista/canal y separa percusion (canal 9) con isPercussion y GmPercussionMap',
      () async {
        final midi = buildSmf(
          format: 1,
          ppq: 480,
          tracks: [
            [tempoMeta(0, 110), timeSigMeta(0, 4, 2)],
            [
              textMeta(0, 0x03, 'Piano Principal'),
              programChange(0, 0, 0),
              noteOn(0, 0, 60, 90),
              noteOff(480, 0, 60),
              noteOn(480, 0, 64, 90),
              noteOff(960, 0, 64),
            ],
            [
              textMeta(0, 0x03, 'Bajo Acustico'),
              programChange(0, 1, 32),
              noteOn(0, 1, 48, 85),
              noteOff(960, 1, 48),
            ],
            [
              textMeta(0, 0x03, 'Bateria GM'),
              noteOn(0, 9, 36, 110), // Bass Drum 1
              noteOff(240, 9, 36),
              noteOn(480, 9, 38, 105), // Acoustic Snare
              noteOff(720, 9, 38),
              noteOn(960, 9, 42, 80), // Closed Hi Hat
              noteOff(1200, 9, 42),
            ],
          ],
        );

        final result = await parser.parseScoreData(
          bytes: midi,
          fileName: 'band_multitrack.mid',
        );

        expect(result.fullSongScore, isNotNull);
        expect(result.fullSongScore!.parts.length, equals(3));
        expect(result.midiParts.length, equals(3));

        final pianoPart = result.midiParts[0];
        final bassPart = result.midiParts[1];
        final drumPart = result.midiParts[2];

        expect(pianoPart.isPercussion, isFalse);
        expect(pianoPart.channel, equals(0));
        expect(pianoPart.gmProgram, equals(0));
        expect(pianoPart.part.isPercussion, isFalse);

        expect(bassPart.isPercussion, isFalse);
        expect(bassPart.channel, equals(1));
        expect(bassPart.gmProgram, equals(32));
        expect(bassPart.part.isPercussion, isFalse);

        expect(drumPart.isPercussion, isTrue);
        expect(drumPart.channel, equals(9));
        expect(drumPart.part.isPercussion, isTrue);
        expect(
          drumPart.part.staves.first.clef,
          equals(theory.ClefType.percussion),
        );

        // Verificar GmPercussionMap sin convertir a alturas cromaticas
        expect(drumPart.notes.length, equals(3));
        expect(drumPart.notes.every((n) => n.isPercussion), isTrue);
        expect(drumPart.notes.every((n) => n.spelledPitch == null), isTrue);
        expect(
          drumPart.notes.map((n) => n.percussionInstrumentName).toList(),
          equals([
            theory.GmPercussionMap.getName(36),
            theory.GmPercussionMap.getName(38),
            theory.GmPercussionMap.getName(42),
          ]),
        );

        // Las notas de bateria no deben aparecer como notas cromaticas Do2/Re2/Fa#2 en el score melodico
        final melodicNotes = result.package.score.measures
            .expand((m) => m.notes)
            .where((n) => !n.isRest)
            .toList();
        expect(melodicNotes.any((n) => n.noteName == 'Do2'), isFalse);
        expect(melodicNotes.any((n) => n.noteName == 'Re2'), isFalse);
        expect(melodicNotes.any((n) => n.noteName == 'Fa#2'), isFalse);
        expect(result.totalNotes, equals(6));
      },
    );

    test(
      'Divide notas que cruzan barras de compas con ligaduras tieStart/tieStop sin truncar colas',
      () async {
        // Compas 4/4 (1920 ticks a 480 PPQ = 3840 ticks a 960 PPQ).
        // Nota 1: Fa4 (65) en tick 1440..2400 (cruza 1 barra: 1 negra en c1 + 1 negra en c2).
        // Nota 2: La4 (69) en tick 2880..6240 (cruza 2 barras: 2 negras en c2 + 4 negras en c3 + 1 negra en c4).
        final midi = buildSmf(
          format: 0,
          ppq: 480,
          tracks: [
            [
              tempoMeta(0, 100),
              timeSigMeta(0, 4, 2),
              noteOn(1440, 0, 65, 90),
              noteOff(2400, 0, 65),
              noteOn(2880, 0, 69, 90),
              noteOff(6240, 0, 69),
            ],
          ],
        );

        final result = await parser.parseScoreData(
          bytes: midi,
          fileName: 'barline_ties.mid',
        );

        final partNotes = result.midiParts.single.notes;
        // Fa4 dividida en 2 segmentos
        final faSegments = partNotes.where((n) => n.midiPitch == 65).toList();
        expect(faSegments.length, equals(2));
        expect(faSegments[0].measureIndex, equals(0));
        expect(faSegments[0].startTick960, equals(2880));
        expect(faSegments[0].durationTicks960, equals(960));
        expect(faSegments[0].tieStart, isTrue);
        expect(faSegments[0].tieStop, isFalse);

        expect(faSegments[1].measureIndex, equals(1));
        expect(faSegments[1].startTick960, equals(0));
        expect(faSegments[1].durationTicks960, equals(960));
        expect(faSegments[1].tieStart, isFalse);
        expect(faSegments[1].tieStop, isTrue);

        // La4 dividida en 3 segmentos (cadena tieStart -> tieStart+tieStop -> tieStop)
        final laSegments = partNotes.where((n) => n.midiPitch == 69).toList();
        expect(laSegments.length, equals(3));
        expect(laSegments[0].measureIndex, equals(1));
        expect(laSegments[0].startTick960, equals(1920));
        expect(laSegments[0].durationTicks960, equals(1920));
        expect(laSegments[0].tieStart, isTrue);
        expect(laSegments[0].tieStop, isFalse);

        expect(laSegments[1].measureIndex, equals(2));
        expect(laSegments[1].startTick960, equals(0));
        expect(laSegments[1].durationTicks960, equals(3840));
        expect(laSegments[1].tieStart, isTrue);
        expect(laSegments[1].tieStop, isTrue);

        expect(laSegments[2].measureIndex, equals(3));
        expect(laSegments[2].startTick960, equals(0));
        expect(laSegments[2].durationTicks960, equals(960));
        expect(laSegments[2].tieStart, isFalse);
        expect(laSegments[2].tieStop, isTrue);

        // Sin truncamiento de duracion total
        final totalLaTicks = laSegments.fold<int>(
          0,
          (acc, s) => acc + s.durationTicks960,
        );
        expect(totalLaTicks, equals(6720)); // (6240 - 2880) * 2

        // Verificar ligaduras tambien en HierarchicalScore y FullSongScore
        final m0Fa = result.package.score.measures[0].notes.firstWhere(
          (n) => !n.isRest,
        );
        expect(m0Fa.isTied, isTrue);
        final m1Fa = result.package.score.measures[1].notes.firstWhere(
          (n) => !n.isRest && n.startTick == 0,
        );
        expect(m1Fa.isTied, isFalse);
        expect(m1Fa.durationTicks, equals(4));

        final fullM2La = result.fullSongScore!.measures[2].voices[1]!
            .firstWhere((n) => n.pitch != null);
        expect(fullM2La.tie.start, isTrue);
        expect(fullM2La.tie.stop, isTrue);
      },
    );

    test(
      'Lee meta evento 0x59 (armadura) y deletrea contextualmente con Key y SpelledPitch',
      () async {
        // Compas 1: Mib Mayor (sf = -3, mi = 0) -> Eb4(63), Ab4(68), Bb4(70)
        // Compas 2: Fa# Mayor (sf = +6, mi = 0) -> E#4(65), F#4(66), C#5(73)
        final midi = buildSmf(
          format: 0,
          ppq: 480,
          tracks: [
            [
              tempoMeta(0, 100),
              timeSigMeta(0, 4, 2),
              keySigMeta(0, -3, 0),
              noteOn(0, 0, 63, 85),
              noteOff(480, 0, 63),
              noteOn(480, 0, 68, 85),
              noteOff(960, 0, 68),
              noteOn(960, 0, 70, 85),
              noteOff(1440, 0, 70),
              keySigMeta(1920, 6, 0),
              noteOn(1920, 0, 65, 85),
              noteOff(2400, 0, 65),
              noteOn(2400, 0, 66, 85),
              noteOff(2880, 0, 66),
              noteOn(2880, 0, 73, 85),
              noteOff(3360, 0, 73),
            ],
          ],
        );

        final result = await parser.parseScoreData(
          bytes: midi,
          fileName: 'key_signatures.mid',
        );

        final score = result.package.score;
        expect(score.keyMap, isNotNull);
        expect(score.measures[0].keySignatureFifths, equals(-3));
        expect(score.measures[1].keySignatureFifths, equals(6));

        final m0Names = score.measures[0].notes
            .where((n) => !n.isRest)
            .map((n) => n.noteName)
            .toList();
        expect(m0Names, equals(['Mib4', 'Lab4', 'Sib4']));

        final m1Names = score.measures[1].notes
            .where((n) => !n.isRest)
            .map((n) => n.noteName)
            .toList();
        expect(m1Names, equals(['Mi#4', 'Fa#4', 'Do#5']));

        final partNotes = result.midiParts.single.notes;
        expect(partNotes[0].spelledPitch?.spn, equals('Eb4'));
        expect(partNotes[1].spelledPitch?.spn, equals('Ab4'));
        expect(partNotes[2].spelledPitch?.spn, equals('Bb4'));
        expect(partNotes[3].spelledPitch?.spn, equals('E#4'));
        expect(partNotes[4].spelledPitch?.spn, equals('F#4'));
        expect(partNotes[5].spelledPitch?.spn, equals('C#5'));
      },
    );

    test(
      'Cuantiza tresillos sobre PPQ 960, decodifica UTF-8 sin mojibake y soporta octavas -1..9 (MIDI 0..127)',
      () async {
        // PPQ 960: tresillos de corchea ligeramente humanizados (~320 ticks cada uno)
        // + tresillos de negra (~640 ticks cada uno) + notas extremas MIDI 0 (C-1) y 127 (G9).
        const utf8TrackName = 'Flûte Traversière — Canción Ñandú';
        const utf8Lyric = 'Árbol corazón';
        final midi = buildSmf(
          format: 1,
          ppq: 960,
          tracks: [
            [tempoMeta(0, 120), timeSigMeta(0, 4, 2)],
            [
              textMeta(0, 0x03, utf8TrackName),
              textMeta(0, 0x05, utf8Lyric),
              // Compas 1: 3 tresillos de corcheas en tiempo 1 (0..320, 320..640, 640..960) con ligero jitter
              noteOn(0, 0, 0, 90), // C-1 (MIDI 0)
              noteOff(318, 0, 0),
              noteOn(322, 0, 60, 90), // C4
              noteOff(639, 0, 60),
              noteOn(641, 0, 127, 90), // G9 (MIDI 127)
              noteOff(960, 0, 127),
              // Tiempos 2..3 (ticks 960..2880): 3 tresillos de negra (640 ticks c/u)
              noteOn(960, 0, 64, 90),
              noteOff(1598, 0, 64),
              noteOn(1602, 0, 65, 90),
              noteOff(2239, 0, 65),
              noteOn(2241, 0, 67, 90),
              noteOff(2880, 0, 67),
              // Tiempo 4 (2880..3840): negra normal
              noteOn(2880, 0, 72, 90),
              noteOff(3840, 0, 72),
            ],
          ],
        );

        final result = await parser.parseScoreData(
          bytes: midi,
          fileName: 'triplets_utf8_extreme_range.mid',
        );

        // UTF-8 seguro sin mojibake
        expect(result.midiParts.single.name, equals(utf8TrackName));
        expect(result.package.tracks.first.title, equals(utf8TrackName));
        expect(result.midiParts.single.notes.first.lyric, equals(utf8Lyric));

        // Cuantizacion exacta de tresillos en PPQ 960
        final ppqScore = result.ppq960Score;
        expect(ppqScore, isNotNull);
        expect(ppqScore!.schemaVersion, equals(2));
        expect(ppqScore.ticksPerQuarter, equals(theory.ppq));

        final notes960 = ppqScore.measures.first.notes
            .where((n) => !n.isRest)
            .toList();
        expect(notes960.length, equals(7));
        expect(notes960[0].startTick, equals(0));
        expect(notes960[0].durationTicks, equals(320));
        expect(notes960[1].startTick, equals(320));
        expect(notes960[1].durationTicks, equals(320));
        expect(notes960[2].startTick, equals(640));
        expect(notes960[2].durationTicks, equals(320));

        expect(notes960[3].startTick, equals(960));
        expect(notes960[3].durationTicks, equals(640));
        expect(notes960[4].startTick, equals(1600));
        expect(notes960[4].durationTicks, equals(640));
        expect(notes960[5].startTick, equals(2240));
        expect(notes960[5].durationTicks, equals(640));

        expect(notes960[6].startTick, equals(2880));
        expect(notes960[6].durationTicks, equals(960));

        // TupletRatio.triplet en ExpressiveNote dentro de FullSongScore
        final expressive = result.fullSongScore!.measures.first.voices[1]!;
        expect(
          expressive[0].duration.tuplet,
          equals(theory.TupletRatio.triplet),
        );
        expect(
          expressive[3].duration.tuplet,
          equals(theory.TupletRatio.triplet),
        );

        // Rango completo de octavas -1..9 (MIDI 0 = Do-1 / C-1, MIDI 127 = Sol9 / G9)
        final importedNotes = result.midiParts.single.notes;
        expect(importedNotes[0].midiPitch, equals(0));
        expect(importedNotes[0].spelledPitch?.octave, equals(-1));
        expect(importedNotes[0].spelledPitch?.spn, equals('C-1'));
        expect(notes960[0].noteName, equals('Do-1'));

        expect(importedNotes[2].midiPitch, equals(127));
        expect(importedNotes[2].spelledPitch?.octave, equals(9));
        expect(importedNotes[2].spelledPitch?.spn, equals('G9'));
        expect(notes960[2].noteName, equals('Sol9'));

        expect(result.midiParts.single.part.range.minPitch.octave, equals(-1));
        expect(result.midiParts.single.part.range.maxPitch.octave, equals(9));
      },
    );
  });
}
