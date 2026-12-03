import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/notation/engraving_rules.dart';
import 'package:tunner/core/notation/measure_accidental_resolver.dart';
import 'package:tunner/core/notation/smufl_glyph_codepoints.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/sheet_music/presentation/smufl/bravura_font_loader.dart';
import 'package:tunner/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-5.7: Motor de Grabado Musical', () {
    setUp(() {
      RealSheetMusicPainter.resetStaticCacheForTesting();
      SmuflMetadataRegistry.resetToFallback();
    });

    group('1. Alteraciones conscientes de la armadura y estado por compas', () {
      test(
        'MeasureAccidentalResolver suprime alteraciones de la armadura, emite becuadros y suprime redundantes por octava y compas',
        () {
          // Armadura: Re mayor (2 sostenidos: F#, C#)
          const keyFifths = 2;
          final resolved = MeasureAccidentalResolver.resolveMeasureAccidentals(
            keySignatureFifths: keyFifths,
            notes: const [
              // F#4: coincide con armadura -> suprimido
              MeasureAccidentalInput(
                id: 0,
                startTick: 0,
                staff: 1,
                voice: 1,
                step: 'F',
                alter: 1,
                octave: 4,
              ),
              // F4 natural: cancela F# de armadura -> becuadro ('n')
              MeasureAccidentalInput(
                id: 1,
                startTick: 2,
                staff: 1,
                voice: 1,
                step: 'F',
                alter: 0,
                octave: 4,
              ),
              // Segundo F4 natural en el mismo compas -> suprimido
              MeasureAccidentalInput(
                id: 2,
                startTick: 4,
                staff: 1,
                voice: 1,
                step: 'F',
                alter: 0,
                octave: 4,
              ),
              // F#4 posterior en el mismo compas -> debe re-emitir sostenido ('#')
              MeasureAccidentalInput(
                id: 3,
                startTick: 6,
                staff: 1,
                voice: 1,
                step: 'F',
                alter: 1,
                octave: 4,
              ),
              // Otro F#4 tras re-emitir -> suprimido
              MeasureAccidentalInput(
                id: 4,
                startTick: 8,
                staff: 1,
                voice: 1,
                step: 'F',
                alter: 1,
                octave: 4,
              ),
              // F#5 (octava distinta) sigue la armadura -> suprimido
              MeasureAccidentalInput(
                id: 5,
                startTick: 10,
                staff: 1,
                voice: 1,
                step: 'F',
                alter: 1,
                octave: 5,
              ),
              // C4 natural en Re mayor -> becuadro ('n')
              MeasureAccidentalInput(
                id: 6,
                startTick: 12,
                staff: 1,
                voice: 1,
                step: 'C',
                alter: 0,
                octave: 4,
              ),
              // C#4 receptor de ligadura no re-emite alteracion
              MeasureAccidentalInput(
                id: 7,
                startTick: 14,
                staff: 1,
                voice: 1,
                step: 'C',
                alter: 1,
                octave: 4,
                isTieReceiver: true,
              ),
            ],
          );

          expect(resolved[0], isNull);
          expect(resolved[1], equals('n'));
          expect(resolved[2], isNull);
          expect(resolved[3], equals('#'));
          expect(resolved[4], isNull);
          expect(resolved[5], isNull);
          expect(resolved[6], equals('n'));
          expect(resolved[7], isNull);
        },
      );

      test(
        'RealSheetMusicPainter usa MeasureAccidentalResolver y emite/suprime glifos SMuFL segun armadura y compas',
        () async {
          final metadata = await BravuraFontLoader.ensureLoaded(loadFont: true);
          final renderedGlyphs = <SmuflRenderedGlyphRecord>[];
          final engine = SmuflGlyphPathEngine(
            metadata: metadata,
            onGlyphRendered: renderedGlyphs.add,
          );

          // Armadura de 3 bemoles (Eb mayor: Bb, Eb, Ab)
          final painter = RealSheetMusicPainter(
            currentSubTick: -1,
            keySignatureFifths: -3,
            notes: const [
              // Bb4 pertenece a la armadura -> suprimido
              HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'Bb4'),
              // B4 natural -> emite becuadro
              HierarchicalNote(startTick: 4, durationTicks: 4, noteName: 'Bn4'),
              // B4 natural repetido -> suprimido
              HierarchicalNote(startTick: 8, durationTicks: 4, noteName: 'B4'),
              // Eb4 pertenece a la armadura -> suprimido
              HierarchicalNote(
                startTick: 12,
                durationTicks: 4,
                noteName: 'Eb4',
              ),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
            smuflEngine: engine,
          );

          final layout = painter.computeEngravingLayout(const Size(640, 240));
          expect(layout.notes[0].displayedAccidental, isNull);
          expect(layout.notes[1].displayedAccidental, equals('n'));
          expect(layout.notes[2].displayedAccidental, isNull);
          expect(layout.notes[3].displayedAccidental, isNull);

          final recorder = ui.PictureRecorder();
          painter.paint(Canvas(recorder), const Size(640, 240));
          recorder.endRecording().dispose();

          final naturals = renderedGlyphs
              .where(
                (g) => g.codepoint == SmuflGlyphCodepoints.accidentalNatural,
              )
              .toList();
          expect(naturals, hasLength(1));

          // Solo los 3 bemoles de la armadura deben haberse dibujado (ninguno redundante en notas)
          final flats = renderedGlyphs
              .where((g) => g.codepoint == SmuflGlyphCodepoints.accidentalFlat)
              .toList();
          expect(flats, hasLength(3));
        },
      );
    });

    group('2. Tabla completa de figuras y puntillos', () {
      test(
        'EngravingRhythmicFigure resuelve redondas, blancas, negras, corcheas, semicorcheas, fusas, semifusas, puntillo simple y doble puntillo en legacy 1/16 y PPQ 960',
        () {
          // Legacy 1/16 (ticksPerQuarter = 4)
          final whole = EngravingRhythmicFigure.fromDurationTicks(16);
          expect(whole.base, equals(theory.NoteDurationBase.whole));
          expect(whole.dots, equals(0));
          expect(whole.hasStem, isFalse);
          expect(whole.noteheadGlyphName, equals('noteheadWhole'));

          final dottedHalf = EngravingRhythmicFigure.fromDurationTicks(12);
          expect(dottedHalf.base, equals(theory.NoteDurationBase.half));
          expect(dottedHalf.dots, equals(1));
          expect(dottedHalf.noteheadGlyphName, equals('noteheadHalf'));

          final doubleDottedHalf = EngravingRhythmicFigure.fromDurationTicks(
            14,
          );
          expect(doubleDottedHalf.base, equals(theory.NoteDurationBase.half));
          expect(doubleDottedHalf.dots, equals(2));

          final doubleDottedQuarter = EngravingRhythmicFigure.fromDurationTicks(
            7,
          );
          expect(
            doubleDottedQuarter.base,
            equals(theory.NoteDurationBase.quarter),
          );
          expect(doubleDottedQuarter.dots, equals(2));
          expect(doubleDottedQuarter.flagCount, equals(0));

          final dottedEighth = EngravingRhythmicFigure.fromDurationTicks(3);
          expect(dottedEighth.base, equals(theory.NoteDurationBase.eighth));
          expect(dottedEighth.dots, equals(1));
          expect(dottedEighth.flagCount, equals(1));
          expect(dottedEighth.beamCount, equals(1));

          final sixteenth = EngravingRhythmicFigure.fromDurationTicks(1);
          expect(sixteenth.base, equals(theory.NoteDurationBase.sixteenth));
          expect(sixteenth.dots, equals(0));
          expect(sixteenth.flagCount, equals(2));
          expect(sixteenth.beamCount, equals(2));

          // PPQ 960
          final ppqDoubleDottedWhole =
              EngravingRhythmicFigure.fromDurationTicks(
                6720,
                ticksPerQuarter: 960,
              );
          expect(
            ppqDoubleDottedWhole.base,
            equals(theory.NoteDurationBase.whole),
          );
          expect(ppqDoubleDottedWhole.dots, equals(2));

          final ppqDottedEighth = EngravingRhythmicFigure.fromDurationTicks(
            720,
            ticksPerQuarter: 960,
          );
          expect(ppqDottedEighth.base, equals(theory.NoteDurationBase.eighth));
          expect(ppqDottedEighth.dots, equals(1));
          expect(ppqDottedEighth.flagCount, equals(1));
          expect(ppqDottedEighth.beamCount, equals(1));

          final ppqDoubleDottedEighth =
              EngravingRhythmicFigure.fromDurationTicks(
                840,
                ticksPerQuarter: 960,
              );
          expect(
            ppqDoubleDottedEighth.base,
            equals(theory.NoteDurationBase.eighth),
          );
          expect(ppqDoubleDottedEighth.dots, equals(2));
          expect(ppqDoubleDottedEighth.flagCount, equals(1));

          final ppq32nd = EngravingRhythmicFigure.fromDurationTicks(
            120,
            ticksPerQuarter: 960,
          );
          expect(ppq32nd.base, equals(theory.NoteDurationBase.thirtySecond));
          expect(ppq32nd.flagCount, equals(3));
          expect(ppq32nd.beamCount, equals(3));

          final ppq64th = EngravingRhythmicFigure.fromDurationTicks(
            60,
            ticksPerQuarter: 960,
          );
          expect(ppq64th.base, equals(theory.NoteDurationBase.sixtyFourth));
          expect(ppq64th.flagCount, equals(4));
          expect(ppq64th.beamCount, equals(4));
        },
      );

      test(
        'RealSheetMusicPainter renderiza corchea con puntillo con banderilla SMuFL y doble puntillo con dos puntos separados',
        () async {
          final metadata = await BravuraFontLoader.ensureLoaded(loadFont: true);
          final renderedGlyphs = <SmuflRenderedGlyphRecord>[];
          final engine = SmuflGlyphPathEngine(
            metadata: metadata,
            onGlyphRendered: renderedGlyphs.add,
          );

          final painter = RealSheetMusicPainter(
            currentSubTick: -1,
            timeSignature: TimeSignature.commonTime44,
            notes: const [
              // Negra doble puntillo (7 ticks): 2 puntillos
              HierarchicalNote(startTick: 0, durationTicks: 7, noteName: 'C4'),
              // Silencio de semicorchea (1 tick)
              HierarchicalNote(
                startTick: 7,
                durationTicks: 1,
                noteName: '',
                isRest: true,
              ),
              // Corchea con puntillo aislada (3 ticks): 1 puntillo + 1 banderilla
              HierarchicalNote(startTick: 8, durationTicks: 3, noteName: 'E4'),
              // Silencio de semicorchea (1 tick)
              HierarchicalNote(
                startTick: 11,
                durationTicks: 1,
                noteName: '',
                isRest: true,
              ),
              // Negra (4 ticks)
              HierarchicalNote(startTick: 12, durationTicks: 4, noteName: 'G4'),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
            smuflEngine: engine,
          );

          final layout = painter.computeEngravingLayout(const Size(680, 240));
          expect(layout.notes[0].dotCenters, hasLength(2));
          expect(
            layout.notes[0].dotCenters[1].dx,
            greaterThan(layout.notes[0].dotCenters[0].dx),
          );
          expect(layout.notes[2].dotCenters, hasLength(1));

          final recorder = ui.PictureRecorder();
          painter.paint(Canvas(recorder), const Size(680, 240));
          recorder.endRecording().dispose();

          final dotGlyphs = renderedGlyphs
              .where((g) => g.codepoint == SmuflGlyphCodepoints.augmentationDot)
              .toList();
          // 2 puntillos en negra doble puntillo + 1 puntillo en corchea con puntillo = 3
          expect(dotGlyphs, hasLength(3));

          final flag8thUpGlyphs = renderedGlyphs
              .where((g) => g.codepoint == SmuflGlyphCodepoints.flag8thUp)
              .toList();
          expect(flag8thUpGlyphs, hasLength(1));
        },
      );
    });

    group('3. Agrupacion de barras (beaming) y plicas exactas', () {
      test(
        'En 6/8 agrupa 6 corcheas en 2 grupos de 3, y en 4/4 y 3/4 agrupa por pulso',
        () {
          // 6/8: 6 corcheas -> 2 grupos de 3
          final painter68 = RealSheetMusicPainter(
            currentSubTick: -1,
            timeSignature: TimeSignature.compoundTime68,
            notes: const [
              HierarchicalNote(startTick: 0, durationTicks: 2, noteName: 'C4'),
              HierarchicalNote(startTick: 2, durationTicks: 2, noteName: 'G4'),
              HierarchicalNote(startTick: 4, durationTicks: 2, noteName: 'E4'),
              HierarchicalNote(startTick: 6, durationTicks: 2, noteName: 'D4'),
              HierarchicalNote(startTick: 8, durationTicks: 2, noteName: 'A4'),
              HierarchicalNote(startTick: 10, durationTicks: 2, noteName: 'F4'),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );

          final layout68 = painter68.computeEngravingLayout(
            const Size(700, 240),
          );
          expect(layout68.beamGroups, hasLength(2));
          expect(layout68.beamGroups[0].stems, hasLength(3));
          expect(layout68.beamGroups[1].stems, hasLength(3));

          // Cada plica del grupo debe terminar exactamente sobre la recta de su barra
          for (final group in layout68.beamGroups) {
            for (final stem in group.stems) {
              final expectedTipY = group.beamYAtX(stem.stemX);
              expect(stem.endY, closeTo(expectedTipY, 1e-4));
            }
          }

          // 4/4: 8 corcheas -> 4 grupos de 2
          final painter44 = RealSheetMusicPainter(
            currentSubTick: -1,
            timeSignature: TimeSignature.commonTime44,
            notes: List.generate(
              8,
              (i) => HierarchicalNote(
                startTick: i * 2,
                durationTicks: 2,
                noteName: i.isEven ? 'C4' : 'F4',
              ),
            ),
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );
          final layout44 = painter44.computeEngravingLayout(
            const Size(700, 240),
          );
          expect(layout44.beamGroups, hasLength(4));
          for (final g in layout44.beamGroups) {
            expect(g.stems, hasLength(2));
          }

          // 3/4: 6 corcheas -> 3 grupos de 2
          final painter34 = RealSheetMusicPainter(
            currentSubTick: -1,
            timeSignature: TimeSignature.waltzTime34,
            notes: List.generate(
              6,
              (i) => HierarchicalNote(
                startTick: i * 2,
                durationTicks: 2,
                noteName: 'E4',
              ),
            ),
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );
          final layout34 = painter34.computeEngravingLayout(
            const Size(700, 240),
          );
          expect(layout34.beamGroups, hasLength(3));
          for (final g in layout34.beamGroups) {
            expect(g.stems, hasLength(2));
          }
        },
      );

      test(
        'Barra inclinada con contorno ascendente mantiene todas las plicas tocando exactamente la barra y soporta corchea con puntillo + semicorchea',
        () {
          final painter = RealSheetMusicPainter(
            currentSubTick: -1,
            timeSignature: TimeSignature.commonTime44,
            notes: const [
              // Grupo 1: corchea puntillo + semicorchea en pulso 1
              HierarchicalNote(startTick: 0, durationTicks: 3, noteName: 'C4'),
              HierarchicalNote(startTick: 3, durationTicks: 1, noteName: 'D4'),
              // Grupo 2: 4 semicorcheas ascendentes en pulso 2
              HierarchicalNote(startTick: 4, durationTicks: 1, noteName: 'C4'),
              HierarchicalNote(startTick: 5, durationTicks: 1, noteName: 'D4'),
              HierarchicalNote(startTick: 6, durationTicks: 1, noteName: 'E4'),
              HierarchicalNote(startTick: 7, durationTicks: 1, noteName: 'G4'),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );

          final layout = painter.computeEngravingLayout(const Size(720, 240));
          expect(layout.beamGroups, hasLength(2));

          // Grupo 1: barra primaria + barra parcial fraccionada para la semicorchea
          final dottedGroup = layout.beamGroups[0];
          expect(dottedGroup.stems, hasLength(2));
          expect(
            dottedGroup.segments.any(
              (s) => s.level == 1 && !s.isFractionalHook,
            ),
            isTrue,
          );
          expect(
            dottedGroup.segments.any((s) => s.level == 2 && s.isFractionalHook),
            isTrue,
          );

          // Grupo 2: barra inclinada ascendente (slope < 0 en Canvas Y-down)
          final ascendingGroup = layout.beamGroups[1];
          expect(ascendingGroup.stems, hasLength(4));
          expect(ascendingGroup.slope, lessThan(0.0));
          expect(
            ascendingGroup.segments.any(
              (s) => s.level == 2 && !s.isFractionalHook,
            ),
            isTrue,
          );

          for (final stem in ascendingGroup.stems) {
            expect(
              stem.endY,
              closeTo(ascendingGroup.beamYAtX(stem.stemX), 1e-4),
            );
            expect(
              (stem.startY - stem.endY).abs(),
              greaterThanOrEqualTo(2.4 * layout.staffSpacing),
            );
          }
        },
      );
    });

    group('4. Ligaduras de prolongacion (intra-compas e inter-compas)', () {
      test(
        'Conecta a la siguiente nota de igual altura en la misma voz e ignora voces o alturas distintas',
        () {
          final painter = RealSheetMusicPainter(
            currentSubTick: -1,
            timeSignature: TimeSignature.commonTime44,
            notes: const [
              // Voz 1: C4 ligado a C4 en tick 4 (con E4 y otra voz en medio)
              HierarchicalNote(
                startTick: 0,
                durationTicks: 4,
                noteName: 'C4',
                isTied: true,
                voice: 1,
              ),
              HierarchicalNote(
                startTick: 0,
                durationTicks: 4,
                noteName: 'E4',
                isTied: false,
                voice: 1,
              ),
              // Voz 2 en el mismo tick con C4: NO debe recibir la ligadura de voz 1
              HierarchicalNote(
                startTick: 0,
                durationTicks: 8,
                noteName: 'C4',
                isTied: false,
                voice: 2,
              ),
              HierarchicalNote(
                startTick: 4,
                durationTicks: 4,
                noteName: 'C4',
                isTied: false,
                voice: 1,
              ),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );

          final layout = painter.computeEngravingLayout(const Size(680, 240));
          expect(layout.ties, hasLength(1));
          final tie = layout.ties.first;
          expect(tie.sourceNoteIndex, equals(0));
          expect(tie.targetNoteIndex, equals(3));
          expect(tie.voice, equals(1));
          expect(tie.isCrossMeasureOutgoing, isFalse);
          expect(tie.isCrossMeasureIncoming, isFalse);
          expect(layout.notes[3].isTieReceiver, isTrue);
        },
      );

      test(
        'Ligadura inter-compas dibuja arco saliente al borde del compas y arco entrante con supresion de alteracion en el compas siguiente',
        () {
          const prevMeasureNotes = [
            HierarchicalNote(startTick: 0, durationTicks: 12, noteName: 'C4'),
            HierarchicalNote(
              startTick: 12,
              durationTicks: 4,
              noteName: 'F#4',
              isTied: true,
            ),
          ];
          const nextMeasureNotes = [
            HierarchicalNote(startTick: 0, durationTicks: 8, noteName: 'F#4'),
            HierarchicalNote(startTick: 8, durationTicks: 8, noteName: 'G4'),
          ];

          final outgoingPainter = RealSheetMusicPainter(
            currentSubTick: -1,
            notes: prevMeasureNotes,
            nextMeasureNotes: nextMeasureNotes,
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );
          final outgoingLayout = outgoingPainter.computeEngravingLayout(
            const Size(640, 240),
          );
          expect(outgoingLayout.ties, hasLength(1));
          expect(outgoingLayout.ties.first.isCrossMeasureOutgoing, isTrue);
          expect(
            outgoingLayout.ties.first.end.dx,
            lessThanOrEqualTo(outgoingLayout.barX),
          );

          final incomingPainter = RealSheetMusicPainter(
            currentSubTick: -1,
            measureIndex: 1,
            totalMeasures: 2,
            notes: nextMeasureNotes,
            previousMeasureNotes: prevMeasureNotes,
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );
          final incomingLayout = incomingPainter.computeEngravingLayout(
            const Size(640, 240),
          );
          expect(incomingLayout.ties, hasLength(1));
          expect(incomingLayout.ties.first.isCrossMeasureIncoming, isTrue);
          expect(incomingLayout.notes[0].isTieReceiver, isTrue);
          // La nota receptora inter-compas no re-emite el sostenido
          expect(incomingLayout.notes[0].displayedAccidental, isNull);
        },
      );
    });

    group('5. Voces, unificacion de plica por acorde y desplazamiento de segundos', () {
      test(
        'Voz 1 orienta plicas hacia arriba y Voz 2 hacia abajo independientemente de la altura',
        () {
          final painter = RealSheetMusicPainter(
            currentSubTick: -1,
            notes: const [
              // Nota aguda en voz 1 (G5) -> en monofonia bajaria, en polifonia DEBE subir
              HierarchicalNote(
                startTick: 0,
                durationTicks: 8,
                noteName: 'G5',
                voice: 1,
              ),
              // Nota grave en voz 2 (C4) -> en monofonia subiria, en polifonia DEBE bajar
              HierarchicalNote(
                startTick: 0,
                durationTicks: 8,
                noteName: 'C4',
                voice: 2,
              ),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );

          final layout = painter.computeEngravingLayout(const Size(640, 240));
          expect(layout.notes[0].stemIsUp, isTrue);
          expect(layout.notes[1].stemIsUp, isFalse);
          expect(layout.stems, hasLength(2));
          expect(layout.stems.firstWhere((s) => s.voice == 1).isUp, isTrue);
          expect(layout.stems.firstWhere((s) => s.voice == 2).isUp, isFalse);
        },
      );

      test(
        'Unifica una sola plica para acorde completo y desplaza cabezas en intervalos de segunda',
        () {
          // Acorde C4 - D4 - E4 (segundas consecutivas) con plica arriba
          final painterUp = RealSheetMusicPainter(
            currentSubTick: -1,
            notes: const [
              HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'C4'),
              HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'D4'),
              HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'E4'),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );

          final layoutUp = painterUp.computeEngravingLayout(
            const Size(640, 240),
          );
          expect(layoutUp.stems, hasLength(1));
          expect(layoutUp.stems.first.isUp, isTrue);
          // C4 en columna principal, D4 desplazada a la derecha, E4 en columna principal
          expect(layoutUp.notes[0].noteheadDx, closeTo(0.0, 1e-4));
          expect(layoutUp.notes[1].noteheadDx, greaterThan(0.0));
          expect(layoutUp.notes[2].noteheadDx, closeTo(0.0, 1e-4));

          // Acorde A4 - B4 - C5 con plica abajo
          final painterDown = RealSheetMusicPainter(
            currentSubTick: -1,
            notes: const [
              HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'A4'),
              HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'B4'),
              HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'C5'),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );

          final layoutDown = painterDown.computeEngravingLayout(
            const Size(640, 240),
          );
          expect(layoutDown.stems, hasLength(1));
          expect(layoutDown.stems.first.isUp, isFalse);
          // C5 en columna principal, B4 desplazada a la izquierda, A4 en columna principal
          expect(layoutDown.notes[2].noteheadDx, closeTo(0.0, 1e-4));
          expect(layoutDown.notes[1].noteheadDx, lessThan(0.0));
          expect(layoutDown.notes[0].noteheadDx, closeTo(0.0, 1e-4));
        },
      );

      testWidgets(
        'Widget test determinista sobre RealSheetMusicPainter con voces, barras, alteraciones, puntillos y ligaduras',
        (WidgetTester tester) async {
          await tester.runAsync(
            () => BravuraFontLoader.ensureLoaded(loadFont: true),
          );
          final paintKey = GlobalKey();

          final painter = RealSheetMusicPainter(
            currentSubTick: 2,
            timeSignature: TimeSignature.compoundTime68,
            keySignatureFifths: 1, // Sol mayor (F#)
            clef: InstrumentClef.treble,
            notes: const [
              HierarchicalNote(
                startTick: 0,
                durationTicks: 2,
                noteName: 'F#4',
                voice: 1,
              ),
              HierarchicalNote(
                startTick: 2,
                durationTicks: 2,
                noteName: 'Fn4',
                voice: 1,
              ),
              HierarchicalNote(
                startTick: 4,
                durationTicks: 2,
                noteName: 'G4',
                voice: 1,
                isTied: true,
              ),
              HierarchicalNote(
                startTick: 6,
                durationTicks: 3,
                noteName: 'G4',
                voice: 1,
              ),
              HierarchicalNote(
                startTick: 9,
                durationTicks: 1,
                noteName: 'A4',
                voice: 1,
              ),
              HierarchicalNote(
                startTick: 10,
                durationTicks: 2,
                noteName: 'B4',
                voice: 1,
              ),
              HierarchicalNote(
                startTick: 0,
                durationTicks: 6,
                noteName: 'C4',
                voice: 2,
              ),
              HierarchicalNote(
                startTick: 6,
                durationTicks: 6,
                noteName: 'D4',
                voice: 2,
              ),
            ],
            history: const {},
            liveNote: '--',
            liveCents: 0.0,
            isCountingIn: false,
            countInBeat: 0,
          );

          const canvasSize = Size(720, 260);
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: canvasSize.width,
                    height: canvasSize.height,
                    child: CustomPaint(key: paintKey, painter: painter),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final customPaint = tester.widget<CustomPaint>(find.byKey(paintKey));
          final activePainter = customPaint.painter! as RealSheetMusicPainter;
          final layout = activePainter.computeEngravingLayout(canvasSize);

          expect(layout.beamGroups, hasLength(2));
          expect(layout.ties, hasLength(1));
          expect(layout.notes[0].displayedAccidental, isNull);
          expect(layout.notes[1].displayedAccidental, equals('n'));
          expect(layout.notes[6].stemIsUp, isFalse);

          // Capturar rasterizacion determinista sin excepciones y verificar pixeles no vacios
          final byteData = await tester.runAsync(() async {
            final recorder = ui.PictureRecorder();
            activePainter.paint(Canvas(recorder), canvasSize);
            final picture = recorder.endRecording();
            final image = await picture.toImage(
              canvasSize.width.toInt(),
              canvasSize.height.toInt(),
            );
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            image.dispose();
            picture.dispose();
            return data;
          });

          expect(byteData, isNotNull);
          final bytes = byteData!.buffer.asUint8List();
          int nonTransparentPixels = 0;
          for (int i = 3; i < bytes.length; i += 4) {
            if (bytes[i] > 0) nonTransparentPixels++;
          }
          expect(nonTransparentPixels, greaterThan(1500));
        },
      );
    });
  });
}
