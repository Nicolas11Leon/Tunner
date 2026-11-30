// Prueba headless de ida y vuelta entre MusicXML, el modelo de dominio y MIDI.
//
// Cadena verificada:
//   MusicXML (texto) -> MusicXmlScoreParser -> SongPackage/HierarchicalScore
//   -> CanonicalMidiExporter -> bytes SMF
//   -> CanonicalMusicXmlExporter -> MusicXML (reparseado para cerrar el ciclo).
//
// No usa widgets ni micrófono; se ejecuta con:
//   flutter test integration_test/musicxml_midi_roundtrip_integration_test.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tunner/features/universal_importer/data/musicxml_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';
import 'package:tunner/features/universal_importer/domain/canonical_musicxml_exporter.dart';

const String _canonicalMusicXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Roundtrip C Mayor</work-title></work>
  <identification><creator type="composer">Tunner QA</creator></identification>
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <time><beats>4</beats><beat-type>4</beat-type></time>
      </attributes>
      <sound tempo="120"/>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration></note>
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>4</duration></note>
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration></note>
      <note><pitch><step>F</step><octave>4</octave></pitch><duration>4</duration></note>
    </measure>
  </part>
</score-partwise>''';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const parser = MusicXmlScoreParser();
  const midiExporter = CanonicalMidiExporter();
  const xmlExporter = CanonicalMusicXmlExporter();

  test(
    'MusicXML -> modelo -> MIDI (y MusicXML) preserva metadatos y notas',
    () async {
      final bytes = Uint8List.fromList(utf8.encode(_canonicalMusicXml));

      // 1) MusicXML -> modelo de dominio.
      final parsed = await parser.parseScoreData(
        bytes: bytes,
        fileName: 'roundtrip.musicxml',
      );
      expect(parsed.format, 'MusicXML');
      expect(parsed.package.title, 'Roundtrip C Mayor');
      expect(parsed.package.defaultBpm, 120);
      expect(parsed.totalMeasures, 1);
      expect(parsed.totalNotes, 4);

      final score = parsed.package.score;
      final noteNames = score.measures.single.notes
          .map((note) => note.noteName)
          .toList();
      expect(noteNames, ['Do4', 'Re4', 'Mi4', 'Fa4']);

      // 2) modelo -> MIDI.
      final midiBytes = midiExporter.exportToMidi(parsed.package);
      expect(String.fromCharCodes(midiBytes.sublist(0, 4)), 'MThd');
      // Formato 0 (un único flujo staff=1 / voice=1).
      expect(midiBytes[8], 0x00);
      expect(midiBytes[9], 0x00);
      expect(String.fromCharCodes(midiBytes.sublist(14, 18)), 'MTrk');
      // NoteOn (0x90) y NoteOff (0x80) presentes en canal 0.
      expect(midiBytes.contains(0x90), isTrue);
      expect(midiBytes.contains(0x80), isTrue);

      // Cada nota afinada del modelo debe mapear a un pitch MIDI válido (C4..F4).
      final modelPitches = score.measures.single.notes
          .where((note) => !note.isRest)
          .map(
            (note) => CanonicalMidiExporter.noteNameToMidiPitch(note.noteName),
          )
          .toList();
      expect(modelPitches, [60, 62, 64, 65]);

      // 3) modelo -> MusicXML (vuelta) y reparseo para cerrar el ciclo.
      final reExportedXml = xmlExporter.exportToMusicXml(parsed.package);
      expect(reExportedXml, contains('<score-partwise'));
      expect(
        reExportedXml,
        contains('<work-title>Roundtrip C Mayor</work-title>'),
      );

      final reparsed = await parser.parseScoreData(
        bytes: Uint8List.fromList(utf8.encode(reExportedXml)),
        fileName: 're_exported.musicxml',
      );
      expect(reparsed.package.title, 'Roundtrip C Mayor');
      expect(reparsed.totalNotes, 4);
      final reparsedNames = reparsed.package.score.measures.single.notes
          .map((note) => note.noteName)
          .toList();
      expect(reparsedNames, ['Do4', 'Re4', 'Mi4', 'Fa4']);
    },
  );
}
