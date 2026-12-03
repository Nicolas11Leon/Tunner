import 'dart:math' as math;

import '../domain/theory/theory.dart';

/// Especificacion ritmica de grabado musical derivada de una duracion en ticks.
///
/// Soporta rejilla legacy (`1/16`, 4 ticks por negra) y rejilla canonica `PPQ = 960`,
/// cubriendo de redonda a semifusa con 0, 1 o 2 puntillos de aumentacion.
class EngravingRhythmicFigure {
  final NoteDurationBase base;
  final int dots;
  final int flagCount;
  final int beamCount;

  const EngravingRhythmicFigure({
    required this.base,
    this.dots = 0,
    this.flagCount = 0,
    this.beamCount = 0,
  });

  bool get isWhole => base == NoteDurationBase.whole;
  bool get isHalf => base == NoteDurationBase.half;
  bool get hasStem => base != NoteDurationBase.whole;
  bool get isBeamable => beamCount > 0;

  String get noteheadGlyphName {
    if (isWhole) return 'noteheadWhole';
    if (isHalf) return 'noteheadHalf';
    return 'noteheadBlack';
  }

  String get restGlyphName {
    return switch (base) {
      NoteDurationBase.whole => 'restWhole',
      NoteDurationBase.half => 'restHalf',
      NoteDurationBase.quarter => 'restQuarter',
      NoteDurationBase.eighth => 'rest8th',
      NoteDurationBase.sixteenth => 'rest16th',
      NoteDurationBase.thirtySecond => 'rest32nd',
      NoteDurationBase.sixtyFourth ||
      NoteDurationBase.oneHundredTwentyEighth => 'rest64th',
    };
  }

  static const List<NoteDurationBase> _orderedBases = <NoteDurationBase>[
    NoteDurationBase.whole,
    NoteDurationBase.half,
    NoteDurationBase.quarter,
    NoteDurationBase.eighth,
    NoteDurationBase.sixteenth,
    NoteDurationBase.thirtySecond,
    NoteDurationBase.sixtyFourth,
    NoteDurationBase.oneHundredTwentyEighth,
  ];

  static final Map<int, EngravingRhythmicFigure> _exactPpq960Table =
      _buildExactPpq960Table();

  static Map<int, EngravingRhythmicFigure> _buildExactPpq960Table() {
    final map = <int, EngravingRhythmicFigure>{};
    for (final base in _orderedBases) {
      final flags = _flagsForBase(base);
      for (int dots = 0; dots <= MusicalDuration.maxDots; dots++) {
        // La garrapatea (1/128) con doble puntillo no es entero en PPQ 960; se omite si no es exacto.
        if (base == NoteDurationBase.oneHundredTwentyEighth && dots == 2) {
          continue;
        }
        final dur = MusicalDuration(base: base, dots: dots);
        map[dur.ticks] = EngravingRhythmicFigure(
          base: base,
          dots: dots,
          flagCount: flags,
          beamCount: flags,
        );
      }
    }

    // Tuplas estandar en PPQ 960 (tresillos y quintillos)
    const tupletEntries = <(int ticks, NoteDurationBase base)>[
      (1280, NoteDurationBase.half),
      (640, NoteDurationBase.quarter),
      (320, NoteDurationBase.eighth),
      (160, NoteDurationBase.sixteenth),
      (80, NoteDurationBase.thirtySecond),
      (768, NoteDurationBase.quarter),
      (384, NoteDurationBase.eighth),
      (192, NoteDurationBase.sixteenth),
      (96, NoteDurationBase.thirtySecond),
    ];
    for (final entry in tupletEntries) {
      final flags = _flagsForBase(entry.$2);
      map.putIfAbsent(
        entry.$1,
        () => EngravingRhythmicFigure(
          base: entry.$2,
          dots: 0,
          flagCount: flags,
          beamCount: flags,
        ),
      );
    }
    return Map.unmodifiable(map);
  }

  static int _flagsForBase(NoteDurationBase base) {
    return switch (base) {
      NoteDurationBase.eighth => 1,
      NoteDurationBase.sixteenth => 2,
      NoteDurationBase.thirtySecond => 3,
      NoteDurationBase.sixtyFourth => 4,
      NoteDurationBase.oneHundredTwentyEighth => 4,
      _ => 0,
    };
  }

  /// Resuelve la figura ritmica, puntillos y numero de barras/banderillas para [durationTicks]
  /// expresado respecto a [ticksPerQuarter] (`4` en rejilla legacy `1/16`, `960` en `PPQ = 960`).
  static EngravingRhythmicFigure fromDurationTicks(
    int durationTicks, {
    int ticksPerQuarter = legacyTicksPerQuarter,
  }) {
    final safeTpq = ticksPerQuarter > 0
        ? ticksPerQuarter
        : legacyTicksPerQuarter;
    final safeTicks = math.max(1, durationTicks);
    final ppq960Ticks = safeTpq == ppq
        ? safeTicks
        : ((safeTicks * ppq) / safeTpq).round();

    final exact = _exactPpq960Table[ppq960Ticks];
    if (exact != null) return exact;

    for (final base in _orderedBases) {
      if (ppq960Ticks >= base.baseTicks) {
        final flags = _flagsForBase(base);
        return EngravingRhythmicFigure(
          base: base,
          dots: 0,
          flagCount: flags,
          beamCount: flags,
        );
      }
    }

    return const EngravingRhythmicFigure(
      base: NoteDurationBase.sixtyFourth,
      dots: 0,
      flagCount: 4,
      beamCount: 4,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EngravingRhythmicFigure &&
          runtimeType == other.runtimeType &&
          base == other.base &&
          dots == other.dots &&
          flagCount == other.flagCount &&
          beamCount == other.beamCount;

  @override
  int get hashCode => Object.hash(base, dots, flagCount, beamCount);
}

/// Contexto metrico para calcular limites de pulsos y agrupacion de barras (`beaming`).
class EngravingTimeContext {
  const EngravingTimeContext._();

  /// Retorna la lista de ventanas `[startTick, endTick)` de cada pulso principal
  /// segun [timeSignature] escaladas a [ticksPerQuarter].
  ///
  /// Ejemplos en `ticksPerQuarter = 4`:
  /// - `4/4` -> `[(0, 4), (4, 8), (8, 12), (12, 16)]`
  /// - `6/8` -> `[(0, 6), (6, 12)]` (2 grupos de 3 corcheas)
  /// - `3+2+2/8` -> `[(0, 6), (6, 10), (10, 14)]`
  static List<(int startTick, int endTick)> beatWindows({
    required TimeSignature timeSignature,
    int ticksPerQuarter = legacyTicksPerQuarter,
  }) {
    final safeTpq = ticksPerQuarter > 0
        ? ticksPerQuarter
        : legacyTicksPerQuarter;
    final durations960 = timeSignature.beatDurationsInTicks;
    final windows = <(int, int)>[];
    int cursor = 0;

    for (final d960 in durations960) {
      final scaled = safeTpq == ppq
          ? d960
          : math.max(1, (d960 * safeTpq) ~/ ppq);
      windows.add((cursor, cursor + scaled));
      cursor += scaled;
    }

    return windows;
  }

  /// Devuelve el indice del pulso al que pertenece [tick] dentro de [windows].
  static int beatIndexForTick(
    int tick,
    List<(int startTick, int endTick)> windows,
  ) {
    if (windows.isEmpty) return 0;
    for (int i = 0; i < windows.length; i++) {
      final w = windows[i];
      if (tick >= w.$1 && tick < w.$2) return i;
    }
    return windows.length - 1;
  }
}

/// Evento normalizado de entrada para el motor puro de grabado.
class EngravingNoteInput {
  final int index;
  final int startTick;
  final int durationTicks;
  final String noteName;
  final bool isRest;
  final bool isTied;
  final int voice;
  final int staff;
  final SpelledPitch? parsedPitch;
  final int stepFromLine1;
  final EngravingRhythmicFigure figure;

  const EngravingNoteInput({
    required this.index,
    required this.startTick,
    required this.durationTicks,
    required this.noteName,
    required this.isRest,
    required this.isTied,
    required this.voice,
    required this.staff,
    required this.parsedPitch,
    required this.stepFromLine1,
    required this.figure,
  });

  int get endTick => startTick + durationTicks;
}

/// Columna ritmica (nota unica o acorde) dentro de un flujo `(staff, voice)`.
class EngravingChordColumn {
  final int staff;
  final int voice;
  final int startTick;
  final int durationTicks;
  final int endTick;
  final EngravingRhythmicFigure figure;

  /// Indices originales ordenados de menor a mayor altura (`stepFromLine1` ascendente).
  final List<int> noteIndices;
  final int minStep;
  final int maxStep;
  final bool stemIsUp;
  final Map<int, double> noteheadDxSpaces;
  final double crossVoiceDxSpaces;

  const EngravingChordColumn({
    required this.staff,
    required this.voice,
    required this.startTick,
    required this.durationTicks,
    required this.endTick,
    required this.figure,
    required this.noteIndices,
    required this.minStep,
    required this.maxStep,
    required this.stemIsUp,
    required this.noteheadDxSpaces,
    this.crossVoiceDxSpaces = 0.0,
  });
}

/// Segmento horizontal/inclinado de barra primaria, secundaria o parcial (`hook`).
class BeamSegmentPlan {
  final int level;
  final int startColumnIndex;
  final int endColumnIndex;
  final bool isFractionalHook;
  final bool hookPointsRight;

  const BeamSegmentPlan({
    required this.level,
    required this.startColumnIndex,
    required this.endColumnIndex,
    this.isFractionalHook = false,
    this.hookPointsRight = true,
  });
}

/// Grupo de notas/columnas enlazadas bajo una misma barra metrica.
class BeamGroupPlan {
  final int staff;
  final int voice;
  final bool stemIsUp;
  final List<EngravingChordColumn> columns;
  final List<BeamSegmentPlan> segments;

  const BeamGroupPlan({
    required this.staff,
    required this.voice,
    required this.stemIsUp,
    required this.columns,
    required this.segments,
  });
}

/// Conexiones de ligaduras de prolongacion resueltas intra-compas e inter-compas.
class TieConnectionPlan {
  final int sourceNoteIndex;
  final int? targetNoteIndex;
  final int staff;
  final int voice;
  final bool stemIsUp;
  final bool isCrossMeasureOutgoing;
  final bool isCrossMeasureIncoming;

  const TieConnectionPlan({
    required this.sourceNoteIndex,
    this.targetNoteIndex,
    required this.staff,
    required this.voice,
    required this.stemIsUp,
    this.isCrossMeasureOutgoing = false,
    this.isCrossMeasureIncoming = false,
  });
}

/// Planificador puro de voces, acordes, desplazamiento de segundos, barras y ligaduras.
class EngravingRulesPlanner {
  const EngravingRulesPlanner._();

  static const int staffMiddleStep = 4;

  /// Construye columnas de acordes por `(staff, voice, startTick)` resolviendo direccion de plica
  /// por voz (voz 1 arriba, voz 2 abajo en polifonia) y desplazamiento de segundas en `staffSpace`.
  static List<EngravingChordColumn> planChordColumns({
    required List<EngravingNoteInput> items,
    required double noteheadWidthSpaces,
    required double stemThicknessSpaces,
  }) {
    final pitched = items.where((e) => !e.isRest).toList();
    if (pitched.isEmpty) return const [];

    // Detectar si cada pentagrama tiene multiples voces activas
    final voicesPerStaff = <int, Set<int>>{};
    for (final item in pitched) {
      voicesPerStaff.putIfAbsent(item.staff, () => <int>{}).add(item.voice);
    }

    // Agrupar por (staff, voice, startTick)
    final grouped = <(int, int, int), List<EngravingNoteInput>>{};
    for (final item in pitched) {
      final key = (item.staff, item.voice, item.startTick);
      grouped.putIfAbsent(key, () => <EngravingNoteInput>[]).add(item);
    }

    final rawColumns = <EngravingChordColumn>[];
    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        final sCmp = a.$1.compareTo(b.$1);
        if (sCmp != 0) return sCmp;
        final vCmp = a.$2.compareTo(b.$2);
        if (vCmp != 0) return vCmp;
        return a.$3.compareTo(b.$3);
      });

    for (final key in sortedKeys) {
      final chordNotes = List<EngravingNoteInput>.from(grouped[key]!)
        ..sort((a, b) {
          final stepCmp = a.stepFromLine1.compareTo(b.stepFromLine1);
          if (stepCmp != 0) return stepCmp;
          return a.index.compareTo(b.index);
        });

      final staff = key.$1;
      final voice = key.$2;
      final isPolyphonicStaff = (voicesPerStaff[staff]?.length ?? 1) > 1;
      final minStep = chordNotes.first.stepFromLine1;
      final maxStep = chordNotes.last.stepFromLine1;

      final bool stemIsUp;
      if (isPolyphonicStaff) {
        stemIsUp = voice.isOdd;
      } else {
        final distAbove = maxStep - staffMiddleStep;
        final distBelow = staffMiddleStep - minStep;
        stemIsUp = distBelow > distAbove;
      }

      // Desplazamiento de intervalos de segunda (o unisonos en el mismo acorde)
      final dxMap = <int, double>{};
      final displacementMagnitude = math.max(
        0.5,
        noteheadWidthSpaces - stemThicknessSpaces,
      );

      if (chordNotes.length == 1) {
        dxMap[chordNotes.first.index] = 0.0;
      } else if (stemIsUp) {
        // Plica arriba: recorrer de abajo hacia arriba; segundas van a la derecha de la plica
        int? lastMainColumnStep;
        for (final n in chordNotes) {
          if (lastMainColumnStep == null ||
              (n.stepFromLine1 - lastMainColumnStep) > 1) {
            dxMap[n.index] = 0.0;
            lastMainColumnStep = n.stepFromLine1;
          } else {
            dxMap[n.index] = displacementMagnitude;
          }
        }
      } else {
        // Plica abajo: recorrer de arriba hacia abajo; segundas van a la izquierda de la plica
        int? lastMainColumnStep;
        for (int i = chordNotes.length - 1; i >= 0; i--) {
          final n = chordNotes[i];
          if (lastMainColumnStep == null ||
              (lastMainColumnStep - n.stepFromLine1) > 1) {
            dxMap[n.index] = 0.0;
            lastMainColumnStep = n.stepFromLine1;
          } else {
            dxMap[n.index] = -displacementMagnitude;
          }
        }
      }

      // Si hay varias duraciones en la misma columna, tomar la de mayor numero de barras/banderillas
      EngravingNoteInput representative = chordNotes.first;
      for (final n in chordNotes) {
        if (n.durationTicks < representative.durationTicks) {
          representative = n;
        }
      }

      rawColumns.add(
        EngravingChordColumn(
          staff: staff,
          voice: voice,
          startTick: key.$3,
          durationTicks: representative.durationTicks,
          endTick: representative.endTick,
          figure: representative.figure,
          noteIndices: [for (final n in chordNotes) n.index],
          minStep: minStep,
          maxStep: maxStep,
          stemIsUp: stemIsUp,
          noteheadDxSpaces: dxMap,
        ),
      );
    }

    // Resolver colisiones entre voces simultaneas (ej. voz 1 y voz 2 en el mismo tick y pentagrama)
    final result = List<EngravingChordColumn>.from(rawColumns);
    final byStaffTick = <(int, int), List<int>>{};
    for (int i = 0; i < result.length; i++) {
      byStaffTick
          .putIfAbsent((result[i].staff, result[i].startTick), () => <int>[])
          .add(i);
    }

    for (final indices in byStaffTick.values) {
      if (indices.length < 2) continue;
      final v1Indices = indices.where((i) => result[i].voice == 1).toList();
      final v2Indices = indices.where((i) => result[i].voice >= 2).toList();
      if (v1Indices.isEmpty || v2Indices.isEmpty) continue;

      final v1 = result[v1Indices.first];
      for (final v2Idx in v2Indices) {
        final v2 = result[v2Idx];
        // Si voz 2 invade o queda a <= 1 semiespacio de voz 1, desplazar voz 2 a la derecha
        final overlaps =
            v2.maxStep >= v1.minStep - 1 && v2.minStep <= v1.maxStep + 1;
        if (overlaps) {
          result[v2Idx] = EngravingChordColumn(
            staff: v2.staff,
            voice: v2.voice,
            startTick: v2.startTick,
            durationTicks: v2.durationTicks,
            endTick: v2.endTick,
            figure: v2.figure,
            noteIndices: v2.noteIndices,
            minStep: v2.minStep,
            maxStep: v2.maxStep,
            stemIsUp: v2.stemIsUp,
            noteheadDxSpaces: v2.noteheadDxSpaces,
            crossVoiceDxSpaces: noteheadWidthSpaces + 0.12,
          );
        }
      }
    }

    return result;
  }

  /// Agrupa columnas beamables por `(staff, voice)` dentro de cada ventana de pulso metrico.
  static List<BeamGroupPlan> planBeamGroups({
    required List<EngravingChordColumn> columns,
    required TimeSignature timeSignature,
    int ticksPerQuarter = legacyTicksPerQuarter,
  }) {
    if (columns.isEmpty) return const [];

    final beatWindows = EngravingTimeContext.beatWindows(
      timeSignature: timeSignature,
      ticksPerQuarter: ticksPerQuarter,
    );

    final voicesPerStaff = <int, Set<int>>{};
    for (final c in columns) {
      voicesPerStaff.putIfAbsent(c.staff, () => <int>{}).add(c.voice);
    }

    final byStream = <(int, int), List<EngravingChordColumn>>{};
    for (final c in columns) {
      byStream
          .putIfAbsent((c.staff, c.voice), () => <EngravingChordColumn>[])
          .add(c);
    }

    final groups = <BeamGroupPlan>[];
    final sortedStreams = byStream.keys.toList()
      ..sort((a, b) {
        final sCmp = a.$1.compareTo(b.$1);
        if (sCmp != 0) return sCmp;
        return a.$2.compareTo(b.$2);
      });

    for (final streamKey in sortedStreams) {
      final streamCols = List<EngravingChordColumn>.from(byStream[streamKey]!)
        ..sort((a, b) => a.startTick.compareTo(b.startTick));
      final isPolyphonicStaff = (voicesPerStaff[streamKey.$1]?.length ?? 1) > 1;

      var current = <EngravingChordColumn>[];
      int? currentBeat;

      void flushCurrent() {
        if (current.length >= 2) {
          final bool stemIsUp;
          if (isPolyphonicStaff) {
            stemIsUp = streamKey.$2.isOdd;
          } else {
            double avgCenter = 0.0;
            for (final c in current) {
              avgCenter += (c.minStep + c.maxStep) / 2.0;
            }
            avgCenter /= current.length;
            stemIsUp = avgCenter < staffMiddleStep;
          }

          final normalizedCols = [
            for (final c in current)
              EngravingChordColumn(
                staff: c.staff,
                voice: c.voice,
                startTick: c.startTick,
                durationTicks: c.durationTicks,
                endTick: c.endTick,
                figure: c.figure,
                noteIndices: c.noteIndices,
                minStep: c.minStep,
                maxStep: c.maxStep,
                stemIsUp: stemIsUp,
                noteheadDxSpaces: c.noteheadDxSpaces,
                crossVoiceDxSpaces: c.crossVoiceDxSpaces,
              ),
          ];

          groups.add(
            BeamGroupPlan(
              staff: streamKey.$1,
              voice: streamKey.$2,
              stemIsUp: stemIsUp,
              columns: normalizedCols,
              segments: _buildBeamSegments(normalizedCols),
            ),
          );
        }
        current = <EngravingChordColumn>[];
        currentBeat = null;
      }

      for (final col in streamCols) {
        if (!col.figure.isBeamable) {
          flushCurrent();
          continue;
        }
        final colBeat = EngravingTimeContext.beatIndexForTick(
          col.startTick,
          beatWindows,
        );
        if (current.isEmpty) {
          current.add(col);
          currentBeat = colBeat;
        } else {
          final prev = current.last;
          if (colBeat == currentBeat && col.startTick == prev.endTick) {
            current.add(col);
          } else {
            flushCurrent();
            current.add(col);
            currentBeat = colBeat;
          }
        }
      }
      flushCurrent();
    }

    return groups;
  }

  static List<BeamSegmentPlan> _buildBeamSegments(
    List<EngravingChordColumn> cols,
  ) {
    final segments = <BeamSegmentPlan>[
      BeamSegmentPlan(
        level: 1,
        startColumnIndex: 0,
        endColumnIndex: cols.length - 1,
      ),
    ];

    int maxLevel = 1;
    for (final c in cols) {
      if (c.figure.beamCount > maxLevel) {
        maxLevel = c.figure.beamCount;
      }
    }

    for (int level = 2; level <= maxLevel; level++) {
      int i = 0;
      while (i < cols.length) {
        if (cols[i].figure.beamCount < level) {
          i++;
          continue;
        }
        int runStart = i;
        while (i + 1 < cols.length && cols[i + 1].figure.beamCount >= level) {
          i++;
        }
        int runEnd = i;
        if (runEnd > runStart) {
          segments.add(
            BeamSegmentPlan(
              level: level,
              startColumnIndex: runStart,
              endColumnIndex: runEnd,
            ),
          );
        } else {
          // Sub-barra fraccionada parcial: apunta hacia el interior del grupo
          final bool pointsRight = runStart == 0;
          segments.add(
            BeamSegmentPlan(
              level: level,
              startColumnIndex: runStart,
              endColumnIndex: runStart,
              isFractionalHook: true,
              hookPointsRight: pointsRight,
            ),
          );
        }
        i++;
      }
    }

    return segments;
  }

  /// Resuelve ligaduras intra-compas e inter-compas para todas las notas del compas actual.
  static ({
    List<TieConnectionPlan> connections,
    Set<int> tieReceiverNoteIndices,
  })
  resolveTies({
    required List<EngravingNoteInput> currentItems,
    required Map<int, bool> stemUpByNoteIndex,
    List<EngravingNoteInput> previousItems = const [],
    List<EngravingNoteInput> nextItems = const [],
  }) {
    final connections = <TieConnectionPlan>[];
    final receiverIndices = <int>{};

    bool samePitch(EngravingNoteInput a, EngravingNoteInput b) {
      if (a.isRest || b.isRest) return false;
      final pa = a.parsedPitch;
      final pb = b.parsedPitch;
      if (pa != null && pb != null) {
        return pa.step == pb.step &&
            pa.alter == pb.alter &&
            pa.octave == pb.octave;
      }
      return a.noteName.trim().toLowerCase() == b.noteName.trim().toLowerCase();
    }

    // 1. Ligaduras entrantes desde el compas anterior (inter-compas)
    if (previousItems.isNotEmpty) {
      for (final prev in previousItems) {
        if (!prev.isTied || prev.isRest) continue;
        // Verificar si esa nota ya tenia continuacion dentro del compas anterior
        final hasInternalMatchInPrev = previousItems.any(
          (candidate) =>
              candidate.index != prev.index &&
              candidate.staff == prev.staff &&
              candidate.voice == prev.voice &&
              candidate.startTick >= prev.endTick &&
              samePitch(prev, candidate),
        );
        if (hasInternalMatchInPrev) continue;

        // Buscar primera nota del mismo (staff, voice) al inicio del compas actual
        final candidates =
            currentItems
                .where(
                  (c) =>
                      !c.isRest &&
                      c.staff == prev.staff &&
                      c.voice == prev.voice &&
                      samePitch(prev, c),
                )
                .toList()
              ..sort((a, b) => a.startTick.compareTo(b.startTick));

        if (candidates.isNotEmpty) {
          final target = candidates.first;
          // Debe ser el primer evento de esa voz en el compas receptor
          final earliestVoiceTick = currentItems
              .where((c) => c.staff == prev.staff && c.voice == prev.voice)
              .map((c) => c.startTick)
              .fold<int?>(
                null,
                (minT, t) => minT == null ? t : math.min(minT, t),
              );
          if (earliestVoiceTick == target.startTick) {
            receiverIndices.add(target.index);
            connections.add(
              TieConnectionPlan(
                sourceNoteIndex: target.index,
                targetNoteIndex: target.index,
                staff: target.staff,
                voice: target.voice,
                stemIsUp: stemUpByNoteIndex[target.index] ?? true,
                isCrossMeasureIncoming: true,
              ),
            );
          }
        }
      }
    }

    // 2. Ligaduras originadas en el compas actual (intra-compas o saliente inter-compas)
    for (final source in currentItems) {
      if (!source.isTied || source.isRest) continue;

      final sameStreamFollowing =
          currentItems
              .where(
                (c) =>
                    c.index != source.index &&
                    c.staff == source.staff &&
                    c.voice == source.voice &&
                    c.startTick >= source.endTick,
              )
              .toList()
            ..sort((a, b) => a.startTick.compareTo(b.startTick));

      EngravingNoteInput? internalTarget;
      if (sameStreamFollowing.isNotEmpty) {
        final nextTick = sameStreamFollowing.first.startTick;
        for (final candidate in sameStreamFollowing) {
          if (candidate.startTick != nextTick) break;
          if (samePitch(source, candidate)) {
            internalTarget = candidate;
            break;
          }
        }
      }

      final stemUp = stemUpByNoteIndex[source.index] ?? true;

      if (internalTarget != null) {
        receiverIndices.add(internalTarget.index);
        connections.add(
          TieConnectionPlan(
            sourceNoteIndex: source.index,
            targetNoteIndex: internalTarget.index,
            staff: source.staff,
            voice: source.voice,
            stemIsUp: stemUp,
          ),
        );
      } else if (sameStreamFollowing.isEmpty) {
        // Es el ultimo evento de esa voz en el compas: verificar o emitir ligadura saliente inter-compas
        final matchesNextMeasure =
            nextItems.isEmpty ||
            nextItems.any(
              (n) =>
                  !n.isRest &&
                  n.staff == source.staff &&
                  n.voice == source.voice &&
                  samePitch(source, n),
            );
        if (matchesNextMeasure) {
          connections.add(
            TieConnectionPlan(
              sourceNoteIndex: source.index,
              targetNoteIndex: null,
              staff: source.staff,
              voice: source.voice,
              stemIsUp: stemUp,
              isCrossMeasureOutgoing: true,
            ),
          );
        }
      }
    }

    return (connections: connections, tieReceiverNoteIndices: receiverIndices);
  }
}
