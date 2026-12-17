import 'dart:math' as math;

import 'package:tunner/core/music_domain/score_tree.dart';
import '../../../core/domain/theory/theory.dart' as theory;
import '../domain/abc_percussion_helper.dart';
import '../domain/abc_transposition_helper.dart';

/// Especificacion interna de armadura y modo resuelta desde una cabecera `K:` o `[K:...]`.
typedef AbcKeySpec = ({
  int fifths,
  theory.KeyMode mode,
  Map<String, String> accidentals,
  int? transposeSemitones,
  bool isPercussion,
});

/// Metadatos crudos de una voz `V:` declarada en cabecera o cuerpo ABC.
class AbcRawVoiceDecl {
  AbcRawVoiceDecl({
    required this.rawId,
    this.rawClef,
    this.explicitStaff,
    this.transposeSemitones,
  });

  final String rawId;
  String? rawClef;
  int? explicitStaff;
  int? transposeSemitones;
}

/// Asignacion resuelta de `(staff, voice)`, clave y transposicion opcional para un flujo ABC.
typedef AbcResolvedVoice = ({
  String rawId,
  int staff,
  int voice,
  theory.ClefType? clef,
  int? transposeSemitones,
});

/// Resultado del parseo de una voz individual en resolucion `PPQ = 960`.
typedef AbcVoiceParseOutput = ({
  AbcResolvedVoice spec,
  List<MeasureEntity> measures960,
  bool usesPpq960,
  List<theory.KeyChange> keyChanges,
});

/// Utilidades de resolucion de armaduras (`K:`) y voces polifonicas (`V:`) para [AbcScoreParser].
abstract final class AbcVoiceAndKeyHelper {
  static final RegExp _inlineVoiceRegex = RegExp(r'\[V:([^\]]+)\]');
  static final RegExp _staffVoiceIdRegex = RegExp(
    r'^S(\d+)V(\d+)$',
    caseSensitive: false,
  );
  static final RegExp _clefAttrRegex = RegExp(
    r'(?:^|\s)clef=([A-Za-z0-9_+-]+)',
    caseSensitive: false,
  );
  static final RegExp _staffAttrRegex = RegExp(
    r'(?:^|\s)staff=(\d+)',
    caseSensitive: false,
  );
  static final RegExp _transposeAttrRegex = RegExp(
    r'(?:^|\s)transpose=([+-]?\d+)',
    caseSensitive: false,
  );

  /// Extrae el identificador de voz y atributos opcionales (`clef=`, `staff=`, `transpose=`) de un campo `V:`.
  static AbcRawVoiceDecl parseVoiceDescriptor(String rawDescriptor) {
    final trimmed = rawDescriptor.trim();
    if (trimmed.isEmpty) {
      return AbcRawVoiceDecl(rawId: '1');
    }
    final firstTokenMatch = RegExp(r'^(\S+)').firstMatch(trimmed);
    final rawId = firstTokenMatch?.group(1) ?? '1';
    final clefMatch = _clefAttrRegex.firstMatch(trimmed);
    final staffMatch = _staffAttrRegex.firstMatch(trimmed);
    final transposeMatch = _transposeAttrRegex.firstMatch(trimmed);
    final explicitStaff = staffMatch != null
        ? int.tryParse(staffMatch.group(1)!)
        : null;
    final transposeSemitones = transposeMatch != null
        ? int.tryParse(transposeMatch.group(1)!)
        : null;
    return AbcRawVoiceDecl(
      rawId: rawId,
      rawClef: clefMatch?.group(1)?.toLowerCase(),
      explicitStaff: explicitStaff,
      transposeSemitones: transposeSemitones,
    );
  }

  /// Divide el cuerpo musical en segmentos agrupados por `rawId` de voz.
  /// Retorna `null` si no existen etiquetas `[V:...]` en [rawMusic].
  static ({
    List<String> orderedVoiceIds,
    Map<String, String> musicByVoiceId,
    Map<String, AbcRawVoiceDecl> declarations,
  })?
  splitMusicByVoice(
    String rawMusic, {
    required List<AbcRawVoiceDecl> headerDeclarations,
  }) {
    final matches = _inlineVoiceRegex.allMatches(rawMusic).toList();
    if (matches.isEmpty) {
      return null;
    }

    final declarations = <String, AbcRawVoiceDecl>{};
    final orderedVoiceIds = <String>[];

    void registerDecl(AbcRawVoiceDecl decl) {
      final existing = declarations[decl.rawId];
      if (existing == null) {
        declarations[decl.rawId] = decl;
        orderedVoiceIds.add(decl.rawId);
      } else {
        existing.rawClef ??= decl.rawClef;
        existing.explicitStaff ??= decl.explicitStaff;
        existing.transposeSemitones ??= decl.transposeSemitones;
      }
    }

    for (final decl in headerDeclarations) {
      registerDecl(decl);
    }

    final buffers = <String, StringBuffer>{};
    void appendSegment(String voiceId, String segment) {
      if (segment.trim().isEmpty) return;
      buffers.putIfAbsent(voiceId, StringBuffer.new)
        ..write(segment)
        ..write(' ');
    }

    final prefix = rawMusic.substring(0, matches.first.start);
    if (_hasMusicalTokens(prefix)) {
      final initialVoiceId = orderedVoiceIds.isNotEmpty
          ? orderedVoiceIds.first
          : '1';
      registerDecl(AbcRawVoiceDecl(rawId: initialVoiceId));
      appendSegment(initialVoiceId, prefix);
    }

    for (int i = 0; i < matches.length; i++) {
      final match = matches[i];
      final decl = parseVoiceDescriptor(match.group(1)!);
      registerDecl(decl);
      final segmentStart = match.end;
      final segmentEnd = (i + 1 < matches.length)
          ? matches[i + 1].start
          : rawMusic.length;
      appendSegment(decl.rawId, rawMusic.substring(segmentStart, segmentEnd));
    }

    final activeIds = orderedVoiceIds
        .where((id) => (buffers[id]?.isNotEmpty ?? false))
        .toList();
    if (activeIds.isEmpty) {
      return null;
    }

    return (
      orderedVoiceIds: activeIds,
      musicByVoiceId: {
        for (final id in activeIds) id: buffers[id]!.toString().trim(),
      },
      declarations: declarations,
    );
  }

  static bool _hasMusicalTokens(String segment) {
    final stripped = segment
        .replaceAll(RegExp(r'\[[MLK]:[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'[\s|:\[\]]+'), '');
    return stripped.isNotEmpty;
  }

  /// Resuelve `staff`, `voice` y [theory.ClefType] para cada `rawId` activo.
  static Map<String, AbcResolvedVoice> resolveVoices({
    required List<String> orderedVoiceIds,
    required Map<String, AbcRawVoiceDecl> declarations,
  }) {
    final distinctNonExplicitClefs = <String>[];
    for (final id in orderedVoiceIds) {
      if (_staffVoiceIdRegex.hasMatch(id)) continue;
      final decl = declarations[id];
      if (decl?.explicitStaff != null) continue;
      final normalizedClef = _normalizeClefGroup(decl?.rawClef);
      if (!distinctNonExplicitClefs.contains(normalizedClef)) {
        distinctNonExplicitClefs.add(normalizedClef);
      }
    }

    final clefToStaff = <String, int>{};
    if (distinctNonExplicitClefs.length <= 1) {
      for (final c in distinctNonExplicitClefs) {
        clefToStaff[c] = 1;
      }
    } else {
      int nextStaff = 1;
      if (distinctNonExplicitClefs.contains('treble')) {
        clefToStaff['treble'] = nextStaff++;
      }
      if (distinctNonExplicitClefs.contains('bass')) {
        clefToStaff['bass'] = nextStaff++;
      }
      for (final c in distinctNonExplicitClefs) {
        clefToStaff.putIfAbsent(c, () => nextStaff++);
      }
    }

    final usedVoices = <int>{};
    int nextVoice = 1;
    final resolved = <String, AbcResolvedVoice>{};

    for (final id in orderedVoiceIds) {
      final decl = declarations[id];
      final svMatch = _staffVoiceIdRegex.firstMatch(id);
      final int staff;
      final int voice;

      if (svMatch != null) {
        staff = math.max(1, int.parse(svMatch.group(1)!));
        voice = math.max(1, int.parse(svMatch.group(2)!));
      } else {
        final clefGroup = _normalizeClefGroup(decl?.rawClef);
        staff = (decl?.explicitStaff ?? clefToStaff[clefGroup] ?? 1).clamp(
          1,
          16,
        );
        final parsedVoice = int.tryParse(id);
        if (parsedVoice != null &&
            parsedVoice >= 1 &&
            !usedVoices.contains(parsedVoice)) {
          voice = parsedVoice;
        } else {
          while (usedVoices.contains(nextVoice)) {
            nextVoice++;
          }
          voice = nextVoice++;
        }
      }
      usedVoices.add(voice);

      resolved[id] = (
        rawId: id,
        staff: staff,
        voice: voice,
        clef: _mapClefType(decl?.rawClef),
        transposeSemitones: decl?.transposeSemitones,
      );
    }

    return resolved;
  }

  /// Combina los compases parseados de multiples voces en compases simultaneos alineados por indice.
  static ({
    List<MeasureEntity> measures960,
    bool usesPpq960,
    int staffCount,
    theory.KeyMap keyMap,
  })
  mergeVoiceMeasures(
    List<AbcVoiceParseOutput> voiceOutputs, {
    required AbcKeySpec initialKeySpec,
  }) {
    final sortedOutputs = List<AbcVoiceParseOutput>.from(voiceOutputs)
      ..sort((a, b) {
        final staffCmp = a.spec.staff.compareTo(b.spec.staff);
        if (staffCmp != 0) return staffCmp;
        return a.spec.voice.compareTo(b.spec.voice);
      });

    int maxMeasures = 0;
    bool usesPpq960 = false;
    int staffCount = 1;
    final staffClefs = <int, theory.ClefType>{};
    final allKeyChanges = <theory.KeyChange>[];

    for (final output in sortedOutputs) {
      if (output.measures960.length > maxMeasures) {
        maxMeasures = output.measures960.length;
      }
      if (output.usesPpq960) {
        usesPpq960 = true;
      }
      if (output.spec.staff > staffCount) {
        staffCount = output.spec.staff;
      }
      if (output.spec.clef != null) {
        staffClefs.putIfAbsent(output.spec.staff, () => output.spec.clef!);
      }
      allKeyChanges.addAll(output.keyChanges);
    }

    final mergedMeasures = <MeasureEntity>[];
    for (int mIdx = 0; mIdx < maxMeasures; mIdx++) {
      MeasureEntity? template;
      final mergedNotes = <HierarchicalNote>[];

      for (final output in sortedOutputs) {
        if (mIdx >= output.measures960.length) continue;
        final voiceMeasure = output.measures960[mIdx];
        template ??= voiceMeasure;
        for (final note in voiceMeasure.notes) {
          mergedNotes.add(
            note.copyWith(voice: output.spec.voice, staff: output.spec.staff),
          );
        }
      }

      if (template != null) {
        mergedMeasures.add(
          MeasureEntity(
            index: mIdx,
            timeSignature: template.timeSignature,
            notes: mergedNotes,
            keySignatureFifths: template.keySignatureFifths,
            ticksPerQuarter: theory.ppq,
            staffClefs: staffClefs,
          ),
        );
      }
    }

    final dedupedKeyChanges = <theory.KeyChange>[];
    final seenKeys = <(int, int, theory.KeyMode)>{};
    allKeyChanges.sort((a, b) => a.tick.compareTo(b.tick));
    for (final kc in allKeyChanges) {
      if (seenKeys.add((kc.tick, kc.fifths, kc.mode))) {
        dedupedKeyChanges.add(kc);
      }
    }

    final initialConcertFifths = mergedMeasures.isNotEmpty
        ? mergedMeasures.first.keySignatureFifths
        : AbcTranspositionHelper.concertFifthsFromWritten(
            initialKeySpec.fifths,
            initialKeySpec.transposeSemitones ?? 0,
          );
    final keyMap = theory.KeyMap.fromChanges(
      dedupedKeyChanges,
      defaultFifths: initialConcertFifths,
      defaultMode: initialKeySpec.mode,
    );

    return (
      measures960: mergedMeasures,
      usesPpq960: usesPpq960,
      staffCount: staffCount,
      keyMap: keyMap,
    );
  }

  static String _normalizeClefGroup(String? rawClef) {
    if (rawClef == null || rawClef.isEmpty) return 'treble';
    if (rawClef.startsWith('bass') || rawClef == 'f') return 'bass';
    if (rawClef.startsWith('alto')) return 'alto';
    if (rawClef.startsWith('tenor')) return 'tenor';
    if (rawClef.startsWith('perc')) return 'perc';
    return 'treble';
  }

  static theory.ClefType? _mapClefType(String? rawClef) {
    if (rawClef == null || rawClef.isEmpty) return null;
    if (rawClef.startsWith('treble') || rawClef == 'g') {
      return theory.ClefType.treble;
    }
    if (rawClef.startsWith('bass') || rawClef == 'f') {
      return theory.ClefType.bass;
    }
    if (rawClef.startsWith('alto')) return theory.ClefType.alto;
    if (rawClef.startsWith('tenor')) return theory.ClefType.tenor;
    if (rawClef.startsWith('perc')) return theory.ClefType.percussion;
    return null;
  }

  /// Resuelve las 15 armaduras estandar (-7 a +7 alteraciones) y el [theory.KeyMode]
  /// segun el circulo de quintas, soportando tonalidades mayores, menores, modos eclesiasticos
  /// y el parametro `transpose=<semitones>`.
  static AbcKeySpec parseAbcKeySpec(String keyRaw) {
    final trimmed = keyRaw.trim();
    final isPercussion = AbcPercussionHelper.hasPercussionClef(trimmed);
    final transposeMatch = _transposeAttrRegex.firstMatch(trimmed);
    final transposeSemitones = transposeMatch != null
        ? int.tryParse(transposeMatch.group(1)!)
        : null;
    final keyOnly = trimmed
        .replaceAll(_transposeAttrRegex, ' ')
        .replaceAll(_clefAttrRegex, ' ')
        .trim();

    if (isPercussion || keyOnly.isEmpty || keyOnly.toLowerCase() == 'none') {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
        transposeSemitones: transposeSemitones,
        isPercussion: isPercussion,
      );
    }

    final match = RegExp(
      r'^([A-Ga-g])([#b]?)\s*([A-Za-z]*)',
    ).firstMatch(keyOnly);
    if (match == null) {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
        transposeSemitones: transposeSemitones,
        isPercussion: isPercussion,
      );
    }

    final tonic =
        '${match.group(1)!.toUpperCase()}${match.group(2)!.toLowerCase()}';
    final modeRaw = (match.group(3) ?? '').toLowerCase();

    const majorFifths = <String, int>{
      'Cb': -7,
      'Gb': -6,
      'Db': -5,
      'Ab': -4,
      'Eb': -3,
      'Bb': -2,
      'F': -1,
      'C': 0,
      'G': 1,
      'D': 2,
      'A': 3,
      'E': 4,
      'B': 5,
      'F#': 6,
      'C#': 7,
      'G#': 8,
      'D#': 9,
      'A#': 10,
    };

    final baseFifths = majorFifths[tonic];
    if (baseFifths == null) {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
        transposeSemitones: transposeSemitones,
        isPercussion: isPercussion,
      );
    }

    final theory.KeyMode mode;
    if (modeRaw == 'm' ||
        modeRaw.startsWith('min') ||
        modeRaw.startsWith('aeo')) {
      mode = theory.KeyMode.minor;
    } else if (modeRaw.startsWith('dor')) {
      mode = theory.KeyMode.dorian;
    } else if (modeRaw.startsWith('phr')) {
      mode = theory.KeyMode.phrygian;
    } else if (modeRaw.startsWith('lyd')) {
      mode = theory.KeyMode.lydian;
    } else if (modeRaw.startsWith('mix')) {
      mode = theory.KeyMode.mixolydian;
    } else if (modeRaw.startsWith('loc')) {
      mode = theory.KeyMode.locrian;
    } else {
      mode = theory.KeyMode.major;
    }

    final fifths = (baseFifths + mode.fifthsOffset).clamp(-7, 7);
    final accidentals = <String, String>{};

    const sharpOrder = ['F', 'C', 'G', 'D', 'A', 'E', 'B'];
    const flatOrder = ['B', 'E', 'A', 'D', 'G', 'C', 'F'];

    if (fifths > 0) {
      for (int i = 0; i < fifths; i++) {
        accidentals[sharpOrder[i]] = '^';
      }
    } else if (fifths < 0) {
      for (int i = 0; i < -fifths; i++) {
        accidentals[flatOrder[i]] = '_';
      }
    }

    // Soportar alteraciones explicitas adicionales en la cabecera K: (ej. K:D =c)
    final tail = keyOnly.substring(match.end);
    for (final token in tail.split(RegExp(r'\s+'))) {
      final accMatch = RegExp(
        r'^(\^{1,2}|_{1,2}|=)([A-Ga-g])$',
      ).firstMatch(token);
      if (accMatch != null) {
        final sym = accMatch.group(1)!;
        final step = accMatch.group(2)!.toUpperCase();
        if (sym == '=') {
          accidentals.remove(step);
        } else {
          accidentals[step] = sym;
        }
      }
    }

    return (
      fifths: fifths,
      mode: mode,
      accidentals: accidentals,
      transposeSemitones: transposeSemitones,
      isPercussion: isPercussion,
    );
  }

  /// Resuelve el valor por defecto de `q` cuando se omite en una tupla `(p` en ABC.
  /// En compas compuesto (`6/8`, `9/8`, `12/8`) los grupos impares usan base ternaria `3`/`6`.
  static int defaultTupletNormalNotes(int p, TimeSignature ts) {
    final isCompound =
        ts.denominator == 8 && ts.numerator >= 6 && ts.numerator % 3 == 0;
    return switch (p) {
      2 => 3,
      3 => 2,
      4 => 3,
      5 => isCompound ? 3 : 4,
      6 => 4,
      7 => isCompound ? 6 : 4,
      8 => isCompound ? 6 : 4,
      9 => isCompound ? 6 : 8,
      _ => 2,
    };
  }

  static String resolveBarAccidental({
    required String step,
    required int octave,
    required String explicitAccidental,
    required Map<(String, int), String> barAccidentals,
    required Map<String, String> keyAccidentals,
  }) {
    if (explicitAccidental.isNotEmpty) {
      barAccidentals[(step, octave)] = explicitAccidental;
      return explicitAccidental;
    }
    final barAcc = barAccidentals[(step, octave)];
    if (barAcc != null) {
      return barAcc;
    }
    return keyAccidentals[step] ?? '';
  }

  static int resolveAbcOctave(String noteChar, String octaveMod) {
    // Octava base: mayuscula = 4, minuscula = 5; soporta rango completo 0..8
    int octave = (noteChar == noteChar.toLowerCase()) ? 5 : 4;
    for (int i = 0; i < octaveMod.length; i++) {
      if (octaveMod[i] == ',') {
        octave--;
      } else if (octaveMod[i] == "'") {
        octave++;
      }
    }
    return octave.clamp(0, 8);
  }

  static double parseDurationMultiplier(String durationMod) {
    if (durationMod.isEmpty) return 1.0;
    if (RegExp(r'^/+$').hasMatch(durationMod)) {
      return 1.0 / (1 << durationMod.length);
    }
    if (durationMod.contains('/')) {
      final parts = durationMod.split('/');
      final num = parts[0].isEmpty ? 1.0 : (double.tryParse(parts[0]) ?? 1.0);
      final den = parts[1].isEmpty ? 2.0 : (double.tryParse(parts[1]) ?? 2.0);
      final safeDen = (den == 0.0) ? 1.0 : den;
      return num / safeDen;
    }
    return double.tryParse(durationMod) ?? 1.0;
  }

  static TimeSignature parseAbcMeter(
    String meterRaw, {
    TimeSignature fallback = TimeSignature.commonTime44,
  }) {
    final meter = meterRaw.trim();
    if (meter.isEmpty || meter.toLowerCase() == 'none') return fallback;
    if (meter == 'C') return TimeSignature.commonTime44;
    if (meter == 'C|') return const TimeSignature(2, 2);

    if (meter.contains('/')) {
      final parts = meter.split('/');
      if (parts.length == 2) {
        final rawNum = parts[0].trim().replaceAll('(', '').replaceAll(')', '');
        final int num;
        if (rawNum.contains('+')) {
          final sum = rawNum
              .split('+')
              .map((p) => int.tryParse(p.trim()) ?? 0)
              .fold<int>(0, (acc, v) => acc + v);
          num = sum > 0 ? sum : fallback.numerator;
        } else {
          final parsed = int.tryParse(rawNum) ?? 0;
          num = parsed > 0 ? parsed : fallback.numerator;
        }

        final denMatch = RegExp(r'\d+').firstMatch(parts[1].trim());
        final rawDen = denMatch != null
            ? (int.tryParse(denMatch.group(0)!) ?? 4)
            : 4;
        final den = (rawDen > 0 && (16 ~/ rawDen) > 0 && (16 % rawDen) == 0)
            ? rawDen
            : 4;

        if (num == 4 && den == 4) return TimeSignature.commonTime44;
        if (num == 3 && den == 4) return TimeSignature.waltzTime34;
        if (num == 2 && den == 4) return TimeSignature.marchTime24;
        if (num == 6 && den == 8) return TimeSignature.compoundTime68;
        if (num == 9 && den == 8) return TimeSignature.compoundTime98;
        if (num == 12 && den == 8) return TimeSignature.compoundTime128;
        if (num == 5 && den == 4) return TimeSignature.complexTime54;
        return TimeSignature(num, den);
      }
    }
    return fallback;
  }

  static double parseUnitLengthTicks960(
    String lenRaw, {
    double fallback = 960.0,
  }) {
    final lenStr = lenRaw.trim();
    if (!lenStr.contains('/')) return fallback;
    final parts = lenStr.split('/');
    if (parts.length != 2) return fallback;
    final num = double.tryParse(parts[0].trim()) ?? 1.0;
    final den = double.tryParse(parts[1].trim()) ?? 4.0;
    if (num <= 0 || den <= 0) return fallback;
    // En PPQ 960, la redonda (1/1) equivale a 4 * 960 = 3840 ticks.
    return (4.0 * theory.ppq * (num / den)).clamp(15.0, 8.0 * theory.ppq);
  }

  static String formatSolfege(String stepUpper, String accidental, int octave) {
    const letterToSolfege = {
      'C': 'Do',
      'D': 'Re',
      'E': 'Mi',
      'F': 'Fa',
      'G': 'Sol',
      'A': 'La',
      'B': 'Si',
    };

    final baseSolfege = letterToSolfege[stepUpper] ?? 'Do';

    String accSymbol = '';
    if (accidental == '^') accSymbol = '#';
    if (accidental == '^^') accSymbol = '##';
    if (accidental == '_') accSymbol = 'b';
    if (accidental == '__') accSymbol = 'bb';

    return '$baseSolfege$accSymbol$octave';
  }

  /// Resuelve el nombre de nota en solfeo canonico (aplicando alteracion de compas,
  /// armadura y transposicion cromatica opcional) para una nota ABC.
  static String resolveAbcNoteName({
    required String noteChar,
    required String octaveMod,
    required String explicitAccidental,
    required Map<(String, int), String> barAccidentals,
    required Map<String, String> keyAccidentals,
    int transposeSemitones = 0,
    int concertFifths = 0,
  }) {
    final step = noteChar.toUpperCase();
    final octave = resolveAbcOctave(noteChar, octaveMod);
    final accidental = resolveBarAccidental(
      step: step,
      octave: octave,
      explicitAccidental: explicitAccidental,
      barAccidentals: barAccidentals,
      keyAccidentals: keyAccidentals,
    );
    if (transposeSemitones == 0) {
      return formatSolfege(step, accidental, octave);
    }
    return AbcTranspositionHelper.formatTransposedSolfege(
      step,
      accidental,
      octave,
      transposeSemitones: transposeSemitones,
      concertFifths: concertFifths,
    );
  }
}
