import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'abc_percussion_helper.dart';
import 'abc_transposition_helper.dart';
import 'canonical_pitch_notation_codec.dart';

/// Grupo de notas/silencios/acordes agrupados en un mismo `startTick` dentro de un compas.
typedef _TickEventGroup = ({
  int startTick,
  List<HierarchicalNote> notes,
  List<HierarchicalNote> pitchedNotes,
  int? uniformDur960,
});

/// Serializador canonico en Pure Dart de partituras a estandar de texto plano ABC Notation.
/// Produce una representacion tipografica textual estructurada, legible y compatible con editores ABC:
/// - Preserva armaduras (`keySignatureFifths`) y modos desde [HierarchicalScore.keyMap].
/// - Emite becuadros (`=`) y alteraciones segun estado por `(step, octave)` dentro de cada compas.
/// - Soporta tanto rejilla legacy (`ticksPerQuarter = 4`) como `PPQ = 960` con tuplas `(3`, `(5`, `(p:q:r`.
class CanonicalAbcExporter {
  const CanonicalAbcExporter();

  /// Exporta un [SongPackage] a una cadena formateada en estandar ABC.
  String exportToAbc(SongPackage package) {
    final transpositionSemitones = package.instrumentParts.length == 1
        ? package.instrumentParts.first.transpositionSemitones
        : 0;
    final percussionStaves = AbcPercussionHelper.inferPercussionStaves(package);
    return exportScore(
      score: package.score,
      title: package.title,
      composer: package.composer,
      transpositionSemitones: transpositionSemitones,
      percussionStaves: percussionStaves,
    );
  }

  /// Exporta un [HierarchicalScore] a estandar ABC.
  /// Preserva armaduras (`keySignatureFifths`), ligaduras (`isTied`), tuplas y multiples voces/pentagramas.
  String exportScore({
    required HierarchicalScore score,
    String title = 'Composición Tunner',
    String composer = 'Tunner Music Studio',
    int transpositionSemitones = 0,
    Set<int>? percussionStaves,
  }) {
    final buffer = StringBuffer();
    final resolvedPercussion =
        percussionStaves ??
        AbcPercussionHelper.inferPercussionStavesFromScore(score);

    // 1. Cabeceras estandar ABC
    final ts = score.measures.isNotEmpty
        ? score.measures.first.timeSignature
        : TimeSignature.commonTime44;
    final initialKeyFifths = score.measures.isNotEmpty
        ? score.measures.first.keySignatureFifths.clamp(-7, 7)
        : 0;
    final initialWrittenFifths =
        AbcTranspositionHelper.writtenFifthsFromConcert(
          initialKeyFifths,
          transpositionSemitones,
        );
    final initialKeyChange = score.keyMap?.keyAtTick(0);
    final initialKeyMode =
        (initialKeyChange != null &&
            initialKeyChange.fifths == initialKeyFifths)
        ? initialKeyChange.mode
        : theory.KeyMode.major;

    final initialBpm =
        (score.tempoMap != null && score.tempoMap!.events.isNotEmpty)
        ? score.tempoMap!.quarterBpmAtTick(0).round().clamp(20, 300)
        : score.baseBpm;

    buffer.writeln('X: 1');
    buffer.writeln('T: $title');
    buffer.writeln('C: $composer');
    buffer.writeln('M: ${ts.numerator}/${ts.denominator}');
    buffer.writeln('L: 1/4');
    buffer.writeln('Q: 1/4=$initialBpm');

    // Detectar flujos unicos (staff, voice) presentes en toda la partitura
    final streamSet = <(int, int)>{};
    for (final m in score.measures) {
      for (final n in m.notes) {
        streamSet.add((n.staff, n.voice));
      }
    }
    final streams = streamSet.toList()
      ..sort((a, b) {
        final staffCmp = a.$1.compareTo(b.$1);
        if (staffCmp != 0) return staffCmp;
        return a.$2.compareTo(b.$2);
      });

    final isMultiVoice = streams.length > 1 || score.staffCount > 1;
    final singleStaffId = streams.length == 1 ? streams.first.$1 : 1;
    final singleVoiceIsPercussion =
        !isMultiVoice && resolvedPercussion.contains(singleStaffId);
    final keyHeader = AbcTranspositionHelper.formatAbcKey(
      initialWrittenFifths,
      initialKeyMode,
    );
    if (singleVoiceIsPercussion) {
      buffer.writeln('K: C clef=perc');
      buffer.writeln('%%MIDI channel 10');
    } else {
      buffer.writeln(
        transpositionSemitones != 0
            ? 'K: $keyHeader transpose=$transpositionSemitones'
            : 'K: $keyHeader',
      );
    }

    if (!isMultiVoice) {
      _writeVoiceMeasures(
        buffer,
        score: score,
        filterStaff: null,
        filterVoice: null,
        transpositionSemitones: transpositionSemitones,
      );
    } else {
      // Declarar cada voz con su clave (clef=perc, clef=treble, clef=bass)
      for (final stream in streams) {
        final staff = stream.$1;
        final voice = stream.$2;
        final clef = resolvedPercussion.contains(staff)
            ? 'perc'
            : (staff >= 2 ? 'bass' : 'treble');
        final voiceId = 'S${staff}V$voice';
        buffer.writeln(
          'V:$voiceId clef=$clef name="Staff $staff Voice $voice"',
        );
      }

      for (int idx = 0; idx < streams.length; idx++) {
        final stream = streams[idx];
        final staff = stream.$1;
        final voice = stream.$2;
        final voiceId = 'S${staff}V$voice';
        buffer.writeln('[V:$voiceId]');
        if (resolvedPercussion.contains(staff)) {
          buffer.writeln('%%MIDI channel 10');
        }
        _writeVoiceMeasures(
          buffer,
          score: score,
          filterStaff: staff,
          filterVoice: voice,
          transpositionSemitones: transpositionSemitones,
          emitTempoChanges: idx == 0,
        );
      }
    }

    return buffer.toString();
  }

  void _writeVoiceMeasures(
    StringBuffer buffer, {
    required HierarchicalScore score,
    required int? filterStaff,
    required int? filterVoice,
    int transpositionSemitones = 0,
    bool emitTempoChanges = true,
  }) {
    final measures = score.measures;
    final measureTokens = <String>[];
    final tempoEvents = emitTempoChanges
        ? (score.tempoMap?.events ?? const <theory.TempoEvent>[])
        : const <theory.TempoEvent>[];
    TimeSignature? previousTimeSignature;
    int? previousWrittenFifths;
    theory.KeyMode? previousKeyMode;
    String? lastEmittedDynamic;
    int absTick960 = 0;

    for (int mIdx = 0; mIdx < measures.length; mIdx++) {
      final measure = measures[mIdx];
      final barBuffer = StringBuffer();
      final measureStart960 = absTick960;
      final measureEnd960 = absTick960 + measure.timeSignature.totalTicks960;
      final concertFifths = measure.keySignatureFifths.clamp(-7, 7);
      final writtenFifths = AbcTranspositionHelper.writtenFifthsFromConcert(
        concertFifths,
        transpositionSemitones,
      );
      final mappedKey = score.keyMap?.keyAtTick(absTick960);
      final keyMode = (mappedKey != null && mappedKey.fifths == concertFifths)
          ? mappedKey.mode
          : theory.KeyMode.major;

      final measureTpq = measure.ticksPerQuarter > 0
          ? measure.ticksPerQuarter
          : (score.ticksPerQuarter > 0
                ? score.ticksPerQuarter
                : theory.legacyTicksPerQuarter);

      if (mIdx > 0 && measure.timeSignature != previousTimeSignature) {
        final mts = measure.timeSignature;
        barBuffer.write('[M:${mts.numerator}/${mts.denominator}] ');
      }
      if (mIdx > 0 &&
          (writtenFifths != previousWrittenFifths ||
              keyMode != previousKeyMode)) {
        barBuffer.write(
          '[K:${AbcTranspositionHelper.formatAbcKey(writtenFifths, keyMode)}] ',
        );
      }

      final midBarTempos = <({int localTick960, int bpm})>[];
      for (final ev in tempoEvents) {
        if (ev.tick <= 0) continue;
        if (ev.tick == measureStart960) {
          barBuffer.write('[Q:1/4=${ev.quarterBpm.round().clamp(20, 300)}] ');
        } else if (ev.tick > measureStart960 && ev.tick < measureEnd960) {
          midBarTempos.add((
            localTick960: ev.tick - measureStart960,
            bpm: ev.quarterBpm.round().clamp(20, 300),
          ));
        }
      }
      var midTempoCursor = 0;

      previousTimeSignature = measure.timeSignature;
      previousWrittenFifths = writtenFifths;
      previousKeyMode = keyMode;

      // Estado de alteraciones por (step, octave) en este compas, inicializado desde la armadura escrita.
      final keyAlterByStep = AbcTranspositionHelper.fifthsToAlterMap(
        writtenFifths,
      );
      final barAlterState = <(String step, int octave), int>{};

      final voiceNotes = (filterStaff == null && filterVoice == null)
          ? measure.notes
          : measure.notes
                .where((n) => n.staff == filterStaff && n.voice == filterVoice)
                .toList();

      if (voiceNotes.isEmpty) {
        barBuffer.write(
          'z${AbcTranspositionHelper.ticks960ToDuration(measure.timeSignature.totalTicks960)}',
        );
      } else {
        final groupedByTick = <int, List<HierarchicalNote>>{};
        for (final note in voiceNotes) {
          groupedByTick.putIfAbsent(note.startTick, () => []).add(note);
        }
        final sortedTicks = groupedByTick.keys.toList()..sort();

        final events = <_TickEventGroup>[];
        for (final tick in sortedTicks) {
          final group = groupedByTick[tick]!;
          final pitchedNotes = group.where((n) => !_isRestNote(n)).toList();
          int? uniformDur960;
          if (pitchedNotes.isEmpty) {
            uniformDur960 = _toTicks960(group.first.durationTicks, measureTpq);
          } else {
            final firstDur = pitchedNotes.first.durationTicks;
            if (pitchedNotes.every((n) => n.durationTicks == firstDur)) {
              uniformDur960 = _toTicks960(firstDur, measureTpq);
            }
          }
          events.add((
            startTick: tick,
            notes: group,
            pitchedNotes: pitchedNotes,
            uniformDur960: uniformDur960,
          ));
        }

        int i = 0;
        while (i < events.length) {
          final eventTick960 = _toTicks960(events[i].startTick, measureTpq);
          while (midTempoCursor < midBarTempos.length &&
              midBarTempos[midTempoCursor].localTick960 <= eventTick960) {
            barBuffer.write('[Q:1/4=${midBarTempos[midTempoCursor].bpm}] ');
            midTempoCursor++;
          }
          final tupletMatch = _matchTupletRun(
            events: events,
            startIndex: i,
            measureTpq: measureTpq,
            timeSignature: measure.timeSignature,
          );
          if (tupletMatch != null) {
            final p = tupletMatch.actualP;
            final q = tupletMatch.normalQ;
            final r = tupletMatch.count;
            final defaultQ = _defaultTupletNormalNotes(
              p,
              measure.timeSignature,
            );
            if (r == p && q == defaultQ) {
              barBuffer.write('($p');
            } else {
              barBuffer.write('($p:$q:$r');
            }

            for (int j = 0; j < r; j++) {
              final ev = events[i + j];
              final nominalTicks960 = (ev.uniformDur960! * p) ~/ q;
              lastEmittedDynamic = _writeTickEvent(
                barBuffer,
                event: ev,
                measureTpq: measureTpq,
                overrideUniformTicks960: nominalTicks960,
                keyAlterByStep: keyAlterByStep,
                barAlterState: barAlterState,
                transpositionSemitones: transpositionSemitones,
                writtenFifths: writtenFifths,
                lastEmittedDynamic: lastEmittedDynamic,
              );
              barBuffer.write(' ');
            }
            i += r;
            continue;
          }

          lastEmittedDynamic = _writeTickEvent(
            barBuffer,
            event: events[i],
            measureTpq: measureTpq,
            overrideUniformTicks960: null,
            keyAlterByStep: keyAlterByStep,
            barAlterState: barAlterState,
            transpositionSemitones: transpositionSemitones,
            writtenFifths: writtenFifths,
            lastEmittedDynamic: lastEmittedDynamic,
          );
          barBuffer.write(' ');
          i++;
        }
        while (midTempoCursor < midBarTempos.length) {
          barBuffer.write('[Q:1/4=${midBarTempos[midTempoCursor].bpm}] ');
          midTempoCursor++;
        }
      }

      final barStr = barBuffer.toString().trim();
      measureTokens.add(
        barStr.isNotEmpty
            ? barStr
            : 'z${AbcTranspositionHelper.ticks960ToDuration(measure.timeSignature.totalTicks960)}',
      );
      absTick960 += measure.timeSignature.totalTicks960;
    }

    if (measureTokens.isNotEmpty) {
      // Agrupar en lineas de hasta 4 compases por linea
      for (int i = 0; i < measureTokens.length; i += 4) {
        final end = (i + 4 < measureTokens.length)
            ? i + 4
            : measureTokens.length;
        final lineBars = measureTokens.sublist(i, end).join(' | ');
        buffer.write(lineBars);
        if (end == measureTokens.length) {
          buffer.writeln(' |]');
        } else {
          buffer.writeln(' |');
        }
      }
    } else {
      buffer.writeln('z4 |]');
    }
  }

  String? _writeTickEvent(
    StringBuffer barBuffer, {
    required _TickEventGroup event,
    required int measureTpq,
    required int? overrideUniformTicks960,
    required Map<String, int> keyAlterByStep,
    required Map<(String, int), int> barAlterState,
    int transpositionSemitones = 0,
    int writtenFifths = 0,
    String? lastEmittedDynamic,
  }) {
    final pitchedNotes = event.pitchedNotes;
    if (pitchedNotes.isNotEmpty) {
      final eventDynamic = pitchedNotes
          .map((n) => n.dynamicMarking?.trim().toLowerCase())
          .whereType<String>()
          .firstWhere((d) => d.isNotEmpty, orElse: () => '');
      if (eventDynamic.isNotEmpty && eventDynamic != lastEmittedDynamic) {
        barBuffer.write('!$eventDynamic! ');
        lastEmittedDynamic = eventDynamic;
      }
    }
    if (pitchedNotes.length > 1) {
      final firstDur960 =
          overrideUniformTicks960 ??
          _toTicks960(pitchedNotes.first.durationTicks, measureTpq);
      final sameDuration =
          overrideUniformTicks960 != null ||
          pitchedNotes.every(
            (n) => n.durationTicks == pitchedNotes.first.durationTicks,
          );
      final allTied = pitchedNotes.every((n) => n.isTied);
      barBuffer.write('[');
      if (sameDuration) {
        for (final pNote in pitchedNotes) {
          barBuffer.write(
            pNote.isPercussion
                ? AbcPercussionHelper.formatPercussionPitch(
                    pNote.midiPitch,
                    pNote.noteName,
                  )
                : _formatAbcPitchOnly(
                    pNote.noteName,
                    keyAlterByStep: keyAlterByStep,
                    barAlterState: barAlterState,
                    transpositionSemitones: transpositionSemitones,
                    writtenFifths: writtenFifths,
                  ),
          );
          if (!allTied && pNote.isTied) {
            barBuffer.write('-');
          }
        }
        barBuffer.write(']');
        barBuffer.write(AbcTranspositionHelper.ticks960ToDuration(firstDur960));
        if (allTied) {
          barBuffer.write('-');
        }
      } else {
        for (final pNote in pitchedNotes) {
          barBuffer.write(
            _formatAbcNote(
              pNote,
              measureTpq: measureTpq,
              overrideTicks960: null,
              keyAlterByStep: keyAlterByStep,
              barAlterState: barAlterState,
              transpositionSemitones: transpositionSemitones,
              writtenFifths: writtenFifths,
            ),
          );
        }
        barBuffer.write(']');
      }
    } else if (pitchedNotes.length == 1) {
      barBuffer.write(
        _formatAbcNote(
          pitchedNotes.first,
          measureTpq: measureTpq,
          overrideTicks960: overrideUniformTicks960,
          keyAlterByStep: keyAlterByStep,
          barAlterState: barAlterState,
          transpositionSemitones: transpositionSemitones,
          writtenFifths: writtenFifths,
        ),
      );
    } else {
      final restNote = event.notes.first;
      final dur960 =
          overrideUniformTicks960 ??
          _toTicks960(restNote.durationTicks, measureTpq);
      barBuffer.write('z${AbcTranspositionHelper.ticks960ToDuration(dur960)}');
    }
    return lastEmittedDynamic;
  }

  /// Detecta si una secuencia contigua de eventos requiere un grupo irregular `(p:q:r`.
  ({int actualP, int normalQ, int count})? _matchTupletRun({
    required List<_TickEventGroup> events,
    required int startIndex,
    required int measureTpq,
    required TimeSignature timeSignature,
  }) {
    final firstDur960 = events[startIndex].uniformDur960;
    if (firstDur960 == null || firstDur960 <= 0) return null;

    final ratio = _inferTupletRatio(firstDur960, timeSignature);
    if (ratio == null) return null;

    final p = ratio.actualP;
    final q = ratio.normalQ;

    int count = 0;
    int expectedStartTick = events[startIndex].startTick;
    for (int j = startIndex; j < events.length && count < p; j++) {
      if (events[j].startTick != expectedStartTick) break;
      final dur960 = events[j].uniformDur960;
      if (dur960 == null || dur960 <= 0) break;
      final nominal = dur960 * p;
      if (nominal % q != 0) break;
      final nominalTicks960 = nominal ~/ q;
      if (!_isPowerOfTwoDenominator(nominalTicks960)) break;
      final rawDuration = (measureTpq == theory.ppq)
          ? dur960
          : ((dur960 * measureTpq) ~/ theory.ppq);
      expectedStartTick += rawDuration;
      count++;
    }

    if (count <= 0) return null;
    return (actualP: p, normalQ: q, count: count);
  }

  ({int actualP, int normalQ})? _inferTupletRatio(
    int ticks960,
    TimeSignature ts,
  ) {
    final g = AbcTranspositionHelper.gcd(ticks960, theory.ppq);
    final den = theory.ppq ~/ g;
    if (_isPowerOfTwo(den)) return null;

    final isCompound =
        ts.denominator == 8 && ts.numerator >= 6 && ts.numerator % 3 == 0;

    if (den % 5 == 0) {
      if (isCompound && (ticks960 * 5) % 3 == 0) {
        final nom = (ticks960 * 5) ~/ 3;
        if (_isPowerOfTwoDenominator(nom)) {
          return (actualP: 5, normalQ: 3);
        }
      }
      if ((ticks960 * 5) % 4 == 0) {
        final nom = (ticks960 * 5) ~/ 4;
        if (_isPowerOfTwoDenominator(nom)) {
          return (actualP: 5, normalQ: 4);
        }
      }
      if ((ticks960 * 5) % 2 == 0) {
        final nom = (ticks960 * 5) ~/ 2;
        if (_isPowerOfTwoDenominator(nom)) {
          return (actualP: 5, normalQ: 2);
        }
      }
    }

    if (den % 3 == 0) {
      if ((ticks960 * 3) % 2 == 0) {
        final nom = (ticks960 * 3) ~/ 2;
        if (_isPowerOfTwoDenominator(nom)) {
          return (actualP: 3, normalQ: 2);
        }
      }
      if ((ticks960 * 6) % 4 == 0) {
        final nom = (ticks960 * 6) ~/ 4;
        if (_isPowerOfTwoDenominator(nom)) {
          return (actualP: 6, normalQ: 4);
        }
      }
    }

    if (den % 7 == 0 && (ticks960 * 7) % 4 == 0) {
      final nom = (ticks960 * 7) ~/ 4;
      if (_isPowerOfTwoDenominator(nom)) {
        return (actualP: 7, normalQ: 4);
      }
    }

    return null;
  }

  static bool _isPowerOfTwoDenominator(int ticks960) {
    if (ticks960 <= 0) return false;
    final g = AbcTranspositionHelper.gcd(ticks960, theory.ppq);
    final den = theory.ppq ~/ g;
    return _isPowerOfTwo(den);
  }

  static bool _isPowerOfTwo(int value) =>
      value > 0 && (value & (value - 1)) == 0;

  static int _defaultTupletNormalNotes(int p, TimeSignature ts) {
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

  static int _toTicks960(int durationTicks, int measureTpq) {
    if (measureTpq == theory.ppq) return durationTicks;
    final safeTpq = measureTpq > 0 ? measureTpq : theory.legacyTicksPerQuarter;
    return (durationTicks * theory.ppq) ~/ safeTpq;
  }

  static bool _isRestNote(HierarchicalNote note) {
    return note.isRest ||
        note.noteName == '--' ||
        note.noteName.toLowerCase() == 'rest' ||
        note.noteName.isEmpty;
  }

  String _formatAbcNote(
    HierarchicalNote note, {
    required int measureTpq,
    required int? overrideTicks960,
    required Map<String, int> keyAlterByStep,
    required Map<(String, int), int> barAlterState,
    int transpositionSemitones = 0,
    int writtenFifths = 0,
  }) {
    final dur960 =
        overrideTicks960 ?? _toTicks960(note.durationTicks, measureTpq);
    final durationStr = AbcTranspositionHelper.ticks960ToDuration(dur960);
    if (_isRestNote(note)) {
      return 'z$durationStr';
    }
    final tieSuffix = note.isTied ? '-' : '';
    final pitch = note.isPercussion
        ? AbcPercussionHelper.formatPercussionPitch(
            note.midiPitch,
            note.noteName,
          )
        : _formatAbcPitchOnly(
            note.noteName,
            keyAlterByStep: keyAlterByStep,
            barAlterState: barAlterState,
            transpositionSemitones: transpositionSemitones,
            writtenFifths: writtenFifths,
          );
    return '$pitch$durationStr$tieSuffix';
  }

  String _formatAbcPitchOnly(
    String noteName, {
    required Map<String, int> keyAlterByStep,
    required Map<(String, int), int> barAlterState,
    int transpositionSemitones = 0,
    int writtenFifths = 0,
  }) {
    final effectiveNoteName = transpositionSemitones == 0
        ? noteName
        : AbcTranspositionHelper.transposeNoteName(
            noteName: noteName,
            transposeSemitones: -transpositionSemitones,
            targetFifths: writtenFifths,
          );
    final parsed = CanonicalPitchNotationCodec.parseOrDefault(
      effectiveNoteName,
    );
    final buffer = StringBuffer();

    final effectiveAlter =
        barAlterState[(parsed.step, parsed.octave)] ??
        (keyAlterByStep[parsed.step] ?? 0);

    // 1. Emision contextual de alteraciones (incluyendo becuadro '=' cuando cancela armadura o accidental previo)
    if (parsed.alter != effectiveAlter) {
      if (parsed.alter == 2) {
        buffer.write('^^');
      } else if (parsed.alter == 1) {
        buffer.write('^');
      } else if (parsed.alter == 0) {
        buffer.write('=');
      } else if (parsed.alter == -1) {
        buffer.write('_');
      } else if (parsed.alter <= -2) {
        buffer.write('__');
      }
      barAlterState[(parsed.step, parsed.octave)] = parsed.alter;
    }

    // 2. Letra y Octava en rango completo 0..8 (C,,,, hasta c''')
    final step = parsed.step;
    if (parsed.octave >= 5) {
      buffer.write(step.toLowerCase());
      for (int i = 5; i < parsed.octave; i++) {
        buffer.write("'");
      }
    } else {
      buffer.write(step.toUpperCase());
      for (int i = 4; i > parsed.octave; i--) {
        buffer.write(',');
      }
    }

    return buffer.toString();
  }
}
