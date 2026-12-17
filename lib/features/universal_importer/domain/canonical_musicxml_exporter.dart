import 'dart:convert';
import 'dart:math' as math;

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'canonical_pitch_notation_codec.dart';
import 'musicxml_4_0_notation_engine.dart';

part 'musicxml_score_lowering.dart';
part 'musicxml_score_serialization.dart';

/// Serializador canonico en Pure Dart de partituras a estandar W3C MusicXML 4.0.
/// Produce documentos XML estrictamente validos frente a `musicxml_4_0.xsd`:
/// - Orden canonico XSD 4.0 en `<score-partwise>`, `<part-list>`, `<score-part>`,
///   `<part>`, `<measure>`, `<attributes>`, `<direction>`, `<harmony>` y `<note>`.
/// - Ligaduras bidireccionales (`tie start`/`stop` y `<tied>` en `<notations>`),
///   particion metrica en cruces de compas y duraciones compuestas/irregulares.
/// - Maquina de estados de alteraciones por compas y `(staff, step, octave)`
///   con emision explicita de becuadros (`<accidental>natural</accidental>`).
/// - Soporte completo multiparte para [theory.FullSongScore] (`<clef>`,
///   `<score-instrument>`, `<midi-instrument>`, `<harmony>`, dinamicas y tuplas).
class CanonicalMusicXmlExporter {
  const CanonicalMusicXmlExporter();

  /// Exporta un [SongPackage] a una cadena formateada en MusicXML 4.0 valido contra XSD.
  String exportToMusicXml(SongPackage package) {
    if (package.sourceMusicXml != null &&
        package.sourceModelSnapshot == package.notationSnapshot) {
      return package.sourceMusicXml!;
    }
    if (package.instrumentParts.isNotEmpty) {
      return _exportPackageParts(package);
    }
    final firstTrack = package.tracks.isNotEmpty ? package.tracks.first : null;
    return exportScore(
      score: package.score,
      title: package.title,
      composer: package.composer,
      instrumentName: firstTrack?.title,
    );
  }

  String _exportPackageParts(SongPackage package) {
    final specs = <XmlPartSpec>[];
    final usedIds = <String>{};
    final snapshot = package.sourceModelSnapshot;
    final original = snapshot == null
        ? null
        : jsonDecode(snapshot) as List<dynamic>;
    final aggregateChanged =
        original != null &&
        jsonEncode(original[3]) != jsonEncode(package.score.toMap());
    int staffOffset = 0;
    for (int i = 0; i < package.instrumentParts.length; i++) {
      final part = package.instrumentParts[i];
      var score = part.score;
      if (aggregateChanged) {
        final count = math.max(1, score.staffCount);
        final measures = package.score.measures
            .map(
              (m) => m.copyWith(
                notes: m.notes
                    .where(
                      (n) =>
                          n.staff > staffOffset &&
                          n.staff <= staffOffset + count,
                    )
                    .map((n) => n.copyWith(staff: n.staff - staffOffset))
                    .toList(),
              ),
            )
            .toList();
        score = score.copyWith(measures: measures);
      }
      staffOffset += math.max(1, part.score.staffCount);
      // The model stores concert pitch; MusicXML writes the transposed pitch.
      if (part.transpositionSemitones != 0) {
        score = score.copyWith(
          measures: score.measures.map((m) {
            final writtenFifths =
                CanonicalPitchNotationCodec.transposeKeyFifths(
                  m.keySignatureFifths,
                  -part.transpositionSemitones,
                );
            return m.copyWith(
              keySignatureFifths: writtenFifths,
              notes: m.notes.map((n) {
                if (n.isRest) return n;
                final pitch = CanonicalPitchNotationCodec.parseOrDefault(
                  n.noteName,
                );
                final step = theory.PitchStep.values.firstWhere(
                  (s) => s.letter == pitch.step,
                );
                final written =
                    theory.SpelledPitch(
                      step,
                      pitch.alter,
                      pitch.octave,
                    ).transposeBySemitones(
                      -part.transpositionSemitones,
                      preferFlats: writtenFifths < 0,
                    );
                return n.copyWith(noteName: written.solfege);
              }).toList(),
            );
          }).toList(),
        );
      }
      final spec = const _MusicXmlLowerer()._lowerHierarchicalScore(
        score: score,
        title: part.instrumentName,
        instrumentName: part.instrumentName,
      );
      final id = MusicXml40NotationEngine.allocateXmlId(
        part.partId,
        fallbackIndex: i,
        usedIds: usedIds,
      );
      specs.add(
        XmlPartSpec(
          id: id,
          partName: part.partName ?? part.instrumentName,
          instrumentId: '$id-I1',
          instrumentName: part.instrumentName,
          midiChannel: part.midiChannel ?? i % 16 + 1,
          midiProgram: part.midiProgram ?? 1,
          midiBank: part.midiBank ?? 1,
          measureClefs: {
            for (final m in score.measures)
              m.index + 1: XmlClefSpec.fromClefType(m.clef),
          },
          divisions: spec.divisions,
          clefs: spec.clefs,
          measures: spec.measures,
          transposeDiatonic: part.transpositionSemitones == 0
              ? null
              : (part.transpositionDiatonic ??
                    CanonicalPitchNotationCodec.inferDiatonicTranspose(
                      part.transpositionSemitones,
                    )),
          transposeChromatic: part.transpositionSemitones == 0
              ? null
              : part.transpositionSemitones,
        ),
      );
    }
    return const _MusicXmlSerializer()._serializeDocument(
      title: package.title,
      composer: package.composer,
      parts: specs,
    );
  }

  /// Exporta un [HierarchicalScore] a formato MusicXML 4.0 valido contra XSD.
  String exportScore({
    required HierarchicalScore score,
    String title = 'Composicion Tunner',
    String composer = 'Tunner Music Studio',
    String? instrumentName,
  }) {
    final partSpec = const _MusicXmlLowerer()._lowerHierarchicalScore(
      score: score,
      title: title,
      instrumentName: instrumentName ?? title,
    );
    return const _MusicXmlSerializer()._serializeDocument(
      title: title,
      composer: composer,
      parts: [partSpec],
    );
  }

  /// Exporta un [theory.FullSongScore] completo con todas sus partes, claves,
  /// instrumentos MIDI, dinamicas y pista armonica `<harmony>` a MusicXML 4.0.
  String exportFullSongScore(
    theory.FullSongScore score, {
    Map<String, List<theory.TheoryMeasure>>? partMeasures,
    Map<String, theory.ChordTrack>? partChordTracks,
  }) {
    final partSpecs = const _MusicXmlLowerer()._lowerFullSongScore(
      score: score,
      partMeasures: partMeasures,
      partChordTracks: partChordTracks,
    );
    return const _MusicXmlSerializer()._serializeDocument(
      title: score.metadata.title,
      composer: score.metadata.composer,
      lyricist: score.metadata.lyricist,
      copyright: score.metadata.copyright,
      parts: partSpecs,
    );
  }

  // ---------------------------------------------------------------------------
  // Lowering: HierarchicalScore -> XmlPartSpec
  // ---------------------------------------------------------------------------
}
