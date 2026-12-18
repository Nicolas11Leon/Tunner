/// MusicXML syllabic role of a lyric syllable attached to a note.
enum LyricSyllabicType {
  single,
  begin,
  middle,
  end;

  static LyricSyllabicType parse(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'begin' => LyricSyllabicType.begin,
      'middle' => LyricSyllabicType.middle,
      'end' => LyricSyllabicType.end,
      _ => LyricSyllabicType.single,
    };
  }
}

/// Immutable lyric syllable aligned to a vocal score note.
class ScoreLyricSyllable {
  final int noteIndex;
  final int verseNumber;
  final String text;
  final LyricSyllabicType syllabic;
  final bool extend;

  const ScoreLyricSyllable({
    required this.noteIndex,
    this.verseNumber = 1,
    required this.text,
    this.syllabic = LyricSyllabicType.single,
    this.extend = false,
  });

  bool get needsTrailingHyphen =>
      syllabic == LyricSyllabicType.begin ||
      syllabic == LyricSyllabicType.middle;

  String toMusicXmlLyric() {
    final buf = StringBuffer()
      ..writeln('<lyric number="$verseNumber">')
      ..writeln('  <syllabic>${syllabic.name}</syllabic>')
      ..writeln('  <text>${_escapeXml(text)}</text>');
    if (extend) {
      buf.writeln('  <extend/>');
    }
    buf.write('</lyric>');
    return buf.toString();
  }

  static List<ScoreLyricSyllable> parseMusicXmlLyrics(
    String xml, {
    int noteIndex = 0,
  }) {
    final results = <ScoreLyricSyllable>[];
    final lyricRegex = RegExp(r'<lyric\b([^>]*)>(.*?)</lyric>', dotAll: true);
    for (final m in lyricRegex.allMatches(xml)) {
      final attrs = m.group(1) ?? '';
      final body = m.group(2) ?? '';
      final numMatch = RegExp(r'number="(\d+)"').firstMatch(attrs);
      final syllMatch = RegExp(
        r'<syllabic>\s*([^<\s]+)\s*</syllabic>',
      ).firstMatch(body);
      final textMatch = RegExp(r'<text[^>]*>(.*?)</text>').firstMatch(body);
      if (textMatch == null) continue;
      results.add(
        ScoreLyricSyllable(
          noteIndex: noteIndex,
          verseNumber: int.tryParse(numMatch?.group(1) ?? '1') ?? 1,
          text: textMatch.group(1) ?? '',
          syllabic: LyricSyllabicType.parse(syllMatch?.group(1)),
          extend: body.contains('<extend'),
        ),
      );
    }
    return results;
  }

  static String _escapeXml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}
