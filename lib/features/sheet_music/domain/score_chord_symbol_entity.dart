/// Editable chord symbol attached to a score timeline coordinate with
/// MusicXML `<harmony>` import/export support.
class ScoreChordSymbol {
  final String id;
  final int measureIndex;
  final int subTick;
  final String rootStep; // A..G
  final int rootAlter; // -1 flat, 0 natural, +1 sharp
  final String
  kind; // MusicXML kind: major, minor, dominant, major-seventh, minor-seventh, diminished, augmented, suspended-fourth
  final String? bassStep;
  final int bassAlter;

  const ScoreChordSymbol({
    required this.id,
    required this.measureIndex,
    required this.subTick,
    required this.rootStep,
    this.rootAlter = 0,
    this.kind = 'major',
    this.bassStep,
    this.bassAlter = 0,
  });

  String get displayText {
    final alterStr = rootAlter > 0 ? '#' : (rootAlter < 0 ? 'b' : '');
    final suffix = switch (kind) {
      'major' => '',
      'minor' => 'm',
      'dominant' => '7',
      'major-seventh' => 'maj7',
      'minor-seventh' => 'm7',
      'diminished' => 'dim',
      'augmented' => 'aug',
      'suspended-fourth' => 'sus4',
      _ => kind,
    };
    final bass = bassStep == null
        ? ''
        : '/$bassStep${bassAlter > 0 ? '#' : (bassAlter < 0 ? 'b' : '')}';
    return '$rootStep$alterStr$suffix$bass';
  }

  /// Parses an American chord symbol such as `C`, `F#m7`, `Bbmaj7/D`, `Gsus4`.
  static ScoreChordSymbol? tryParse(
    String raw, {
    String id = 'chord',
    int measureIndex = 0,
    int subTick = 0,
  }) {
    final trimmed = raw.trim();
    final match = RegExp(
      r'^([A-Ga-g])([#b]?)(maj7|m7|m|7|dim|aug|sus4)?(?:/([A-Ga-g])([#b]?))?$',
    ).firstMatch(trimmed);
    if (match == null) return null;

    final step = match.group(1)!.toUpperCase();
    final alterStr = match.group(2) ?? '';
    final alter = alterStr == '#' ? 1 : (alterStr == 'b' ? -1 : 0);
    final suffix = match.group(3) ?? '';
    final kind = switch (suffix) {
      '' => 'major',
      'm' => 'minor',
      '7' => 'dominant',
      'maj7' => 'major-seventh',
      'm7' => 'minor-seventh',
      'dim' => 'diminished',
      'aug' => 'augmented',
      'sus4' => 'suspended-fourth',
      _ => 'major',
    };
    final bassStep = match.group(4)?.toUpperCase();
    final bassAlterStr = match.group(5) ?? '';
    final bassAlter = bassAlterStr == '#' ? 1 : (bassAlterStr == 'b' ? -1 : 0);

    return ScoreChordSymbol(
      id: id,
      measureIndex: measureIndex,
      subTick: subTick,
      rootStep: step,
      rootAlter: alter,
      kind: kind,
      bassStep: bassStep,
      bassAlter: bassAlter,
    );
  }

  /// Serializes this chord symbol as a MusicXML `<harmony>` element.
  String toMusicXmlHarmony() {
    final buf = StringBuffer()
      ..writeln('<harmony>')
      ..writeln('  <root>')
      ..writeln('    <root-step>$rootStep</root-step>');
    if (rootAlter != 0) {
      buf.writeln('    <root-alter>$rootAlter</root-alter>');
    }
    buf
      ..writeln('  </root>')
      ..writeln('  <kind>$kind</kind>');
    if (bassStep != null) {
      buf
        ..writeln('  <bass>')
        ..writeln('    <bass-step>$bassStep</bass-step>');
      if (bassAlter != 0) {
        buf.writeln('    <bass-alter>$bassAlter</bass-alter>');
      }
      buf.writeln('  </bass>');
    }
    buf.write('</harmony>');
    return buf.toString();
  }

  /// Extracts all `<harmony>` elements from a MusicXML fragment.
  static List<ScoreChordSymbol> parseMusicXmlHarmonies(
    String xml, {
    int measureIndex = 0,
  }) {
    final results = <ScoreChordSymbol>[];
    final harmonyRegex = RegExp(
      r'<harmony\b[^>]*>(.*?)</harmony>',
      dotAll: true,
    );
    int idx = 0;
    for (final m in harmonyRegex.allMatches(xml)) {
      final body = m.group(1) ?? '';
      final stepMatch = RegExp(
        r'<root-step>\s*([A-Ga-g])\s*</root-step>',
      ).firstMatch(body);
      if (stepMatch == null) continue;
      final alterMatch = RegExp(
        r'<root-alter>\s*(-?\d+)\s*</root-alter>',
      ).firstMatch(body);
      final kindMatch = RegExp(
        r'<kind[^>]*>\s*([^<\s]+)\s*</kind>',
      ).firstMatch(body);
      final bassStepMatch = RegExp(
        r'<bass-step>\s*([A-Ga-g])\s*</bass-step>',
      ).firstMatch(body);
      final bassAlterMatch = RegExp(
        r'<bass-alter>\s*(-?\d+)\s*</bass-alter>',
      ).firstMatch(body);

      results.add(
        ScoreChordSymbol(
          id: 'h_${measureIndex}_${idx++}',
          measureIndex: measureIndex,
          subTick: 0,
          rootStep: stepMatch.group(1)!.toUpperCase(),
          rootAlter: int.tryParse(alterMatch?.group(1) ?? '0') ?? 0,
          kind: kindMatch?.group(1) ?? 'major',
          bassStep: bassStepMatch?.group(1)?.toUpperCase(),
          bassAlter: int.tryParse(bassAlterMatch?.group(1) ?? '0') ?? 0,
        ),
      );
    }
    return results;
  }
}
