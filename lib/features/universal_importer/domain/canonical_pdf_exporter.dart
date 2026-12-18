import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'canonical_pdf_document_writer.dart';

/// Serializador canónico en Pure Dart de partituras al estándar internacional PDF (ISO 32000-1).
/// 100% Offline, sin dependencias nativas o externas propietarias.
/// Compila cualquier [HierarchicalScore] en un documento PDF vectorial imprimible estructurado
/// en sistemas de pentagramas de 5 líneas, claves, métricas, figuras rítmicas, plicas direccionales
/// y silencios, con soporte de paginación A4 dinámica.
class CanonicalPdfExporter {
  // Constantes de dimensiones estándar A4 (puntos tipográficos PostScript: 72 pt = 1 pulgada)
  static const double pageWidth = 595.28;
  static const double pageHeight = 841.89;
  static const double marginLeft = 45.0;
  static const double marginRight = 45.0;
  static const double marginTop = 50.0;
  static const double marginBottom = 50.0;

  // Parámetros de notación musical
  static const double staffSpace = 8.0;
  static const double staffHeight = staffSpace * 4.0; // 32.0 pt (5 líneas)
  static const double systemGap = 65.0;
  static const int measuresPerSystem = 4;

  const CanonicalPdfExporter();

  /// Exporta un [SongPackage] a un array de bytes binarios que representa un documento PDF válido.
  Uint8List exportToPdf(
    SongPackage package, {
    CanonicalPdfLayoutConfig layout = const CanonicalPdfLayoutConfig(),
  }) {
    return exportScore(
      score: package.score,
      title: package.title,
      composer: package.composer,
      layout: layout,
    );
  }

  /// Exporta un [HierarchicalScore] a formato PDF vectorial.
  Uint8List exportScore({
    required HierarchicalScore score,
    String title = 'Partitura Tunner',
    String composer = 'Tunner Music Studio',
    CanonicalPdfLayoutConfig layout = const CanonicalPdfLayoutConfig(),
  }) {
    final measures = score.measures;
    final totalMeasures = measures.isNotEmpty ? measures.length : 1;
    final totalSystems =
        (totalMeasures + layout.measuresPerSystem - 1) ~/
        layout.measuresPerSystem;
    final pagePlans = layout.planPages(totalSystems);
    final totalPages = pagePlans.length;
    final pageContents = <String>[];

    for (int p = 0; p < totalPages; p++) {
      final pageBuffer = StringBuffer();
      final isFirstPage = (p == 0);

      if (isFirstPage) {
        CanonicalPdfDocumentWriter.renderFirstPageHeader(
          pageBuffer,
          layout: layout,
          title: title,
          composer: composer,
          bpm: score.baseBpm,
        );
      } else {
        CanonicalPdfDocumentWriter.renderContinuationHeader(
          pageBuffer,
          layout: layout,
          title: title,
          pageNumber: p + 1,
          totalPages: totalPages,
        );
      }

      final plan = pagePlans[p];
      double systemTopY = isFirstPage
          ? (layout.pageHeight - layout.marginTop - 85.0)
          : (layout.pageHeight -
                layout.marginTop -
                (layout.showRunningHeaders ? 34.0 : 12.0));

      for (int s = plan.startSystem; s < plan.endSystem; s++) {
        final startMeasureIdx = s * layout.measuresPerSystem;
        final endMeasureIdx =
            (startMeasureIdx + layout.measuresPerSystem < totalMeasures)
            ? startMeasureIdx + layout.measuresPerSystem
            : totalMeasures;

        final systemMeasures = measures.isNotEmpty
            ? measures.sublist(startMeasureIdx, endMeasureIdx)
            : <MeasureEntity>[];

        _renderStaffSystem(
          pageBuffer,
          systemIndex: s,
          systemTopY: systemTopY,
          measures: systemMeasures,
          isFirstSystem: (s == 0),
          isLastSystem: (s == totalSystems - 1),
        );

        systemTopY -= layout.systemStep;
      }

      CanonicalPdfDocumentWriter.renderPageFooter(
        pageBuffer,
        layout: layout,
        pageNumber: p + 1,
        totalPages: totalPages,
      );

      pageContents.add(pageBuffer.toString());
    }

    return CanonicalPdfDocumentWriter.buildPdfDocument(
      pageContents,
      layout: layout,
      title: title,
      composer: composer,
    );
  }

  /// Dibuja un sistema completo de pentagramas de 5 líneas con clave, métrica y notas.
  void _renderStaffSystem(
    StringBuffer buf, {
    required int systemIndex,
    required double systemTopY,
    required List<MeasureEntity> measures,
    required bool isFirstSystem,
    required bool isLastSystem,
  }) {
    final systemWidth = pageWidth - marginLeft - marginRight;
    final staffBottomY = systemTopY - staffHeight;

    // 1. Trazar las 5 líneas paralelas del pentagrama
    buf.writeln('0.6 w'); // Grosor estándar de línea de pentagrama
    buf.writeln('0 0 0 RG'); // Color negro para trazos
    buf.writeln('0 0 0 rg'); // Color negro para rellenos

    for (int i = 0; i < 5; i++) {
      final y = staffBottomY + (i * staffSpace);
      buf.writeln('$marginLeft $y m ${marginLeft + systemWidth} $y l S');
    }

    // 2. Barra de inicio vertical del sistema
    buf.writeln('1.2 w');
    buf.writeln('$marginLeft $staffBottomY m $marginLeft $systemTopY l S');

    // 3. Clave estilizada SMuFL (Treble, Bass, Alto o Tenor)
    final explicitClef = measures.isNotEmpty
        ? measures.first.clef
        : ClefType.treble;
    final inferBass =
        explicitClef == ClefType.treble &&
        measures.isNotEmpty &&
        measures.any(
          (m) => m.notes.any(
            (n) =>
                !n.isRest &&
                (n.noteName.contains('2') || n.noteName.contains('1')),
          ),
        );
    final activeClef = inferBass ? ClefType.bass : explicitClef;
    switch (activeClef) {
      case ClefType.bass:
        CanonicalPdfDocumentWriter.renderBassClef(
          buf,
          x: marginLeft + 8.0,
          bottomY: staffBottomY,
          staffSpace: staffSpace,
        );
      case ClefType.alto:
        CanonicalPdfDocumentWriter.renderCClef(
          buf,
          x: marginLeft + 8.0,
          anchorY: staffBottomY + (staffSpace * 2.0),
          staffSpace: staffSpace,
        );
      case ClefType.tenor:
        CanonicalPdfDocumentWriter.renderCClef(
          buf,
          x: marginLeft + 8.0,
          anchorY: staffBottomY + (staffSpace * 3.0),
          staffSpace: staffSpace,
        );
      default:
        CanonicalPdfDocumentWriter.renderTrebleClef(
          buf,
          x: marginLeft + 8.0,
          bottomY: staffBottomY,
          staffSpace: staffSpace,
        );
    }

    double currentX = marginLeft + 35.0;

    // 3.5. Armadura de clave (keySignatureFifths) en cada sistema
    final keyFifths = measures.isNotEmpty
        ? measures.first.keySignatureFifths.clamp(-7, 7)
        : 0;
    if (keyFifths != 0) {
      currentX = _renderKeySignature(
        buf,
        fifths: keyFifths,
        startX: currentX,
        bottomY: staffBottomY,
        clef: activeClef,
      );
    }

    // 4. Métrica de Compás real en el primer sistema
    if (isFirstSystem) {
      final ts = measures.isNotEmpty
          ? measures.first.timeSignature
          : TimeSignature.commonTime44;
      _renderTimeSignature(
        buf,
        x: currentX,
        bottomY: staffBottomY,
        timeSignature: ts,
      );
      currentX += 28.0;
    }

    final remainingWidth = (marginLeft + systemWidth) - currentX;
    final measureCount = measures.isNotEmpty
        ? measures.length
        : measuresPerSystem;
    final measureWidth = remainingWidth / measureCount;

    // 5. Renderizar compases del sistema
    for (int m = 0; m < measureCount; m++) {
      final measureX = currentX + (m * measureWidth);
      final measureEndX = measureX + measureWidth;

      final measureData = (m < measures.length) ? measures[m] : null;
      final notes = measureData?.notes ?? const <HierarchicalNote>[];
      final totalTicks = measureData?.timeSignature.totalTicks ?? 16;

      if (notes.isEmpty) {
        // Silencio de redonda por defecto en compás vacío
        CanonicalPdfDocumentWriter.renderRest(
          buf,
          ticks: 16,
          x: measureX + (measureWidth / 2),
          bottomY: staffBottomY,
          staffSpace: staffSpace,
        );
      } else {
        _renderMeasureNotes(
          buf,
          notes: notes,
          totalTicks: totalTicks,
          measureStartX: measureX + 8.0,
          measureWidth: measureWidth - 16.0,
          bottomY: staffBottomY,
          clef: activeClef,
          keySignatureFifths: measureData?.keySignatureFifths ?? keyFifths,
        );
      }

      // Barra divisoria del compás
      final isFinalBar = isLastSystem && (m == measureCount - 1);
      if (isFinalBar) {
        // Doble barra final (fina + gruesa)
        buf.writeln('0.8 w');
        buf.writeln(
          '${measureEndX - 4.0} $staffBottomY m ${measureEndX - 4.0} $systemTopY l S',
        );
        buf.writeln('3.0 w');
        buf.writeln(
          '$measureEndX $staffBottomY m $measureEndX $systemTopY l S',
        );
      } else {
        // Barra simple de compás
        buf.writeln('0.8 w');
        buf.writeln(
          '$measureEndX $staffBottomY m $measureEndX $systemTopY l S',
        );
      }
    }
  }

  /// Renderiza un glifo vectorial estilizado SMuFL para la Clave de Sol sobre la segunda línea (Sol4).
  /// Dibuja una alteracion musical (#, b o n) antes de la cabeza de nota en PDF.
  void _renderAccidental(
    StringBuffer buf, {
    required String accidental,
    required double x,
    required double y,
  }) {
    buf.writeln('0.9 w');
    if (accidental == '#' || accidental == '♯') {
      buf.writeln('${x - 2.0} ${y - 8.0} m ${x - 2.0} ${y + 8.0} l S');
      buf.writeln('${x + 2.0} ${y - 8.0} m ${x + 2.0} ${y + 8.0} l S');
      buf.writeln('1.6 w');
      buf.writeln('${x - 4.0} ${y - 3.5} m ${x + 4.0} ${y - 1.0} l S');
      buf.writeln('${x - 4.0} ${y + 1.0} m ${x + 4.0} ${y + 3.5} l S');
    } else if (accidental == 'b' || accidental == '♭' || accidental == 'B') {
      buf.writeln('${x - 2.0} ${y - 4.0} m ${x - 2.0} ${y + 10.0} l S');
      buf.writeln(
        '${x - 2.0} ${y - 4.0} m ${x + 2.5} ${y - 3.0} ${x + 2.5} ${y + 3.0} ${x - 2.0} ${y + 2.0} c f',
      );
    } else if (accidental == 'n' || accidental == '♮' || accidental == 'N') {
      buf.writeln('${x - 2.0} ${y - 8.0} m ${x - 2.0} ${y + 5.0} l S');
      buf.writeln('${x + 2.0} ${y - 5.0} m ${x + 2.0} ${y + 8.0} l S');
      buf.writeln('1.4 w');
      buf.writeln('${x - 2.0} ${y + 4.0} m ${x + 2.0} ${y + 5.0} l S');
      buf.writeln('${x - 2.0} ${y - 4.0} m ${x + 2.0} ${y - 3.0} l S');
    }
  }

  /// Extrae el símbolo de alteración tonal si está presente en el nombre de la nota.
  String? _extractAccidental(String rawName) {
    if (rawName.contains('#') || rawName.contains('♯')) return '#';
    if (rawName.contains('♭')) return 'b';
    if (rawName.contains('♮')) return 'n';
    final upper = rawName.toUpperCase().trim();
    if (upper.startsWith('DO') ||
        upper.startsWith('RE') ||
        upper.startsWith('MI') ||
        upper.startsWith('FA') ||
        upper.startsWith('SOL') ||
        upper.startsWith('LA') ||
        upper.startsWith('SI')) {
      if (upper.contains('#')) return '#';
      if (upper.contains('B')) return 'b';
      if (upper.contains('N')) return 'n';
    } else if (upper.length >= 2) {
      final second = upper[1];
      if (second == '#' || second == '♯') return '#';
      if (second == 'B' || second == '♭') return 'b';
      if (second == 'N' || second == '♮') return 'n';
    }
    return null;
  }

  /// Renderiza la indicación métrica real en el pentagrama.
  void _renderTimeSignature(
    StringBuffer buf, {
    required double x,
    required double bottomY,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    buf.writeln('BT');
    buf.writeln('/F1 14 Tf');
    // Numerador en la mitad superior
    buf.writeln('1 0 0 1 $x ${bottomY + (staffSpace * 2.2)} Tm');
    buf.writeln('(${timeSignature.numerator}) Tj');
    // Denominador en la mitad inferior
    buf.writeln('1 0 0 1 $x ${bottomY + (staffSpace * 0.4)} Tm');
    buf.writeln('(${timeSignature.denominator}) Tj');
    buf.writeln('ET');
  }

  /// Renderiza la armadura de clave (sostenidos o bemoles) según [fifths] (-7..+7)
  /// y la clave activa, retornando la coordenada X avanzada tras la armadura.
  double _renderKeySignature(
    StringBuffer buf, {
    required int fifths,
    required double startX,
    required double bottomY,
    required ClefType clef,
  }) {
    if (fifths == 0) return startX;

    // Pasos diatónicos desde la Línea 1 del pentagrama:
    // Clave de Sol (Mi4 = 0): F#5=8, C#5=5, G#5=9, D#5=6, A#4=3, E#5=7, B#4=4
    //                         Bb4=4, Eb5=7, Ab4=3, Db5=6, Gb4=2, Cb5=5, Fb4=1
    // Clave de Fa (Sol2 = 0): F#3=6, C#3=3, G#3=7, D#3=4, A#2=1, E#3=5, B#2=2
    //                         Bb2=2, Eb3=5, Ab2=1, Db3=4, Gb2=0, Cb3=3, Fb2=-1
    // Clave de Do 3a (Fa3 = 0): F#4=7, C#4=4, G#4=8, D#4=5, A#3=2, E#4=6, B#3=3
    //                           Bb3=3, Eb4=6, Ab3=2, Db4=5, Gb3=1, Cb4=4, Fb3=0
    // Clave de Do 4a (Re3 = 0): F#3=2, C#4=6, G#3=3, D#4=7, A#3=4, E#4=8, B#3=5
    //                           Bb3=5, Eb4=8, Ab3=4, Db4=7, Gb3=3, Cb4=6, Fb3=2
    const trebleSharps = <int>[8, 5, 9, 6, 3, 7, 4];
    const trebleFlats = <int>[4, 7, 3, 6, 2, 5, 1];
    const bassSharps = <int>[6, 3, 7, 4, 1, 5, 2];
    const bassFlats = <int>[2, 5, 1, 4, 0, 3, -1];
    const altoSharps = <int>[7, 4, 8, 5, 2, 6, 3];
    const altoFlats = <int>[3, 6, 2, 5, 1, 4, 0];
    const tenorSharps = <int>[2, 6, 3, 7, 4, 8, 5];
    const tenorFlats = <int>[5, 8, 4, 7, 3, 6, 2];

    final isSharp = fifths > 0;
    final count = fifths.abs().clamp(0, 7);
    final List<int> positions = switch (clef) {
      ClefType.bass => isSharp ? bassSharps : bassFlats,
      ClefType.alto => isSharp ? altoSharps : altoFlats,
      ClefType.tenor => isSharp ? tenorSharps : tenorFlats,
      _ => isSharp ? trebleSharps : trebleFlats,
    };
    final accidentalSymbol = isSharp ? '#' : 'b';

    const double stepX = 9.0;
    double cursorX = startX;
    for (int i = 0; i < count; i++) {
      final y = bottomY + (positions[i] * (staffSpace / 2.0));
      _renderAccidental(buf, accidental: accidentalSymbol, x: cursorX, y: y);
      cursorX += stepX;
    }

    return cursorX + 4.0;
  }

  /// Renderiza un puntillo de aumentación junto a una nota o silencio con duración con puntillo.
  void _renderAugmentationDot(
    StringBuffer buf, {
    required double x,
    required double y,
  }) {
    CanonicalPdfDocumentWriter.writeFilledRectPath(
      buf,
      x - 1.3,
      y - 1.3,
      2.6,
      2.6,
    );
  }

  /// Renderiza las notas y silencios de un compás posicionándolos proporcionalmente según `startTick`,
  /// de modo que las notas simultáneas de un acorde se apilan verticalmente en la misma coordenada X.
  void _renderMeasureNotes(
    StringBuffer buf, {
    required List<HierarchicalNote> notes,
    required int totalTicks,
    required double measureStartX,
    required double measureWidth,
    required double bottomY,
    ClefType clef = ClefType.treble,
    int keySignatureFifths = 0,
  }) {
    final safeTotalTicks = totalTicks > 0 ? totalTicks : 16;
    final usableWidth = measureWidth > 12.0
        ? measureWidth - 12.0
        : measureWidth;

    final keyAlterByStep = _keyAlterationsByStep(keySignatureFifths);
    final activeAlterByStep = Map<PitchStep, int>.from(keyAlterByStep);

    for (final note in notes) {
      final tickRatio = (note.startTick / safeTotalTicks).clamp(0.0, 0.95);
      final noteX = measureStartX + 4.0 + (tickRatio * usableWidth);

      if (note.isRest || note.noteName.isEmpty) {
        CanonicalPdfDocumentWriter.renderRest(
          buf,
          ticks: note.durationTicks,
          x: noteX,
          bottomY: bottomY,
          staffSpace: staffSpace,
        );
        if (note.isDotted) {
          _renderAugmentationDot(
            buf,
            x: noteX + 8.0,
            y: bottomY + (staffSpace * 2.5),
          );
        }
        continue;
      }

      final diatonicOffset = _diatonicStepsFromLine1(note.noteName, clef: clef);
      final noteCenterY = bottomY + (diatonicOffset * (staffSpace / 2.0));

      // 1. Alteracion musical tonal (#, b, n) solo si difiere de la armadura/compas activo
      final parsedPitch = PitchConverter.tryParse(
        note.noteName,
        defaultOctave: _defaultOctaveForClef(clef),
      );
      String? accidentalToDraw;
      if (parsedPitch != null) {
        final expectedAlter = activeAlterByStep[parsedPitch.step] ?? 0;
        if (parsedPitch.alter != expectedAlter) {
          accidentalToDraw = switch (parsedPitch.alter) {
            1 => '#',
            -1 => 'b',
            0 => 'n',
            _ => _extractAccidental(note.noteName),
          };
          activeAlterByStep[parsedPitch.step] = parsedPitch.alter;
        }
      } else {
        accidentalToDraw = _extractAccidental(note.noteName);
      }

      if (accidentalToDraw != null) {
        _renderAccidental(
          buf,
          accidental: accidentalToDraw,
          x: noteX - 11.0,
          y: noteCenterY,
        );
      }

      // 2. Líneas adicionales (Ledger lines)
      _renderLedgerLines(
        buf,
        diatonicOffset: diatonicOffset,
        noteX: noteX,
        bottomY: bottomY,
      );

      // 3. Cabeza de la nota (Notehead)
      final isHollow =
          (note.durationTicks >= 8); // Blanca (8 ticks) o Redonda (16 ticks)
      _renderNotehead(buf, x: noteX, y: noteCenterY, isHollow: isHollow);

      // 3.5. Puntillo de aumentación (ticks 3, 6, 12, 24)
      if (note.isDotted) {
        // Si la nota cae sobre una línea (diatonicOffset par), elevar el puntillo al espacio superior
        final dotY = diatonicOffset.isEven
            ? noteCenterY + (staffSpace / 4.0)
            : noteCenterY;
        _renderAugmentationDot(buf, x: noteX + 8.5, y: dotY);
      }

      // 4. Plica (Stem) y Banderas (Flags)
      if (note.durationTicks < 16) {
        // Redonda no lleva plica
        final isStemUp =
            (diatonicOffset < 4); // Notas por debajo de la línea 3 (Si4)
        _renderStemAndFlags(
          buf,
          noteX: noteX,
          noteCenterY: noteCenterY,
          isStemUp: isStemUp,
          durationTicks: note.durationTicks,
        );
      }
    }
  }

  /// Dibuja la cabeza de nota mediante primitivas vectoriales (óvalo inclinado).
  void _renderNotehead(
    StringBuffer buf, {
    required double x,
    required double y,
    required bool isHollow,
  }) {
    final rx = 4.8;
    final ry = 3.4;

    // Primitiva vectorial compatible con visores estándar e interoperable con OMR
    if (isHollow) {
      // Blanca / Redonda (Hueca)
      buf.writeln('1.2 w');
      buf.writeln('${x - rx} $y m');
      buf.writeln('${x - rx} ${y + ry} ${x + rx} ${y + ry} ${x + rx} $y c');
      buf.writeln('${x + rx} ${y - ry} ${x - rx} ${y - ry} ${x - rx} $y c s');
    } else {
      // Negra / Corchea / Semicorchea (Rellena)
      buf.writeln('${x - rx} $y m');
      buf.writeln('${x - rx} ${y + ry} ${x + rx} ${y + ry} ${x + rx} $y c');
      buf.writeln('${x + rx} ${y - ry} ${x - rx} ${y - ry} ${x - rx} $y c f');
    }
  }

  /// Dibuja la plica vertical y banderas para figuras de menor duración.
  void _renderStemAndFlags(
    StringBuffer buf, {
    required double noteX,
    required double noteCenterY,
    required bool isStemUp,
    required int durationTicks,
  }) {
    const stemLength = 28.0;
    buf.writeln('0.9 w');

    if (isStemUp) {
      final stemX = noteX + 4.5;
      final stemTopY = noteCenterY + stemLength;
      buf.writeln('$stemX $noteCenterY m $stemX $stemTopY l S');

      // Bandera para corchea (2 ticks) o semicorchea (1 tick)
      if (durationTicks <= 2) {
        buf.writeln('0.8 w');
        buf.writeln(
          '$stemX $stemTopY m ${stemX + 7.0} ${stemTopY - 8.0} l ${stemX + 1.0} ${stemTopY - 14.0} l S',
        );
      }
      if (durationTicks <= 1) {
        buf.writeln(
          '$stemX ${stemTopY - 5.0} m ${stemX + 7.0} ${stemTopY - 13.0} l ${stemX + 1.0} ${stemTopY - 19.0} l S',
        );
      }
    } else {
      final stemX = noteX - 4.5;
      final stemBottomY = noteCenterY - stemLength;
      buf.writeln('$stemX $noteCenterY m $stemX $stemBottomY l S');

      if (durationTicks <= 2) {
        buf.writeln('0.8 w');
        buf.writeln(
          '$stemX $stemBottomY m ${stemX + 7.0} ${stemBottomY + 8.0} l ${stemX + 1.0} ${stemBottomY + 14.0} l S',
        );
      }
      if (durationTicks <= 1) {
        buf.writeln(
          '$stemX ${stemBottomY + 5.0} m ${stemX + 7.0} ${stemBottomY + 13.0} l ${stemX + 1.0} ${stemBottomY + 19.0} l S',
        );
      }
    }
  }

  /// Traza líneas adicionales para notas que exceden los límites superior o inferior del pentagrama.
  void _renderLedgerLines(
    StringBuffer buf, {
    required int diatonicOffset,
    required double noteX,
    required double bottomY,
  }) {
    buf.writeln('0.8 w');
    // Líneas inferiores (Do4 / C4 diatonicOffset = -2, La3 diatonicOffset = -4)
    if (diatonicOffset <= -2) {
      for (int step = -2; step >= diatonicOffset; step -= 2) {
        final lineY = bottomY + (step * (staffSpace / 2.0));
        buf.writeln('${noteX - 8.0} $lineY m ${noteX + 8.0} $lineY l S');
      }
    }
    // Líneas superiores (La5 / A5 diatonicOffset = 10, Do6 diatonicOffset = 12)
    if (diatonicOffset >= 10) {
      for (int step = 10; step <= diatonicOffset; step += 2) {
        final lineY = bottomY + (step * (staffSpace / 2.0));
        buf.writeln('${noteX - 8.0} $lineY m ${noteX + 8.0} $lineY l S');
      }
    }
  }

  /// Dibuja silencios vectoriales proporcionales.
  int _defaultOctaveForClef(ClefType clef) => switch (clef) {
    ClefType.bass => 2,
    ClefType.alto || ClefType.tenor => 3,
    _ => 4,
  };

  Map<PitchStep, int> _keyAlterationsByStep(int fifths) {
    final clamped = fifths.clamp(-7, 7);
    final result = <PitchStep, int>{for (final s in PitchStep.values) s: 0};
    if (clamped > 0) {
      const sharpOrder = [
        PitchStep.f,
        PitchStep.c,
        PitchStep.g,
        PitchStep.d,
        PitchStep.a,
        PitchStep.e,
        PitchStep.b,
      ];
      for (int i = 0; i < clamped; i++) {
        result[sharpOrder[i]] = 1;
      }
    } else if (clamped < 0) {
      const flatOrder = [
        PitchStep.b,
        PitchStep.e,
        PitchStep.a,
        PitchStep.d,
        PitchStep.g,
        PitchStep.c,
        PitchStep.f,
      ];
      for (int i = 0; i < -clamped; i++) {
        result[flatOrder[i]] = -1;
      }
    }
    return result;
  }

  /// Calcula el número de pasos diatónicos de semiespacio respecto a la Línea 1 del pentagrama:
  /// - Clave de Sol (`treble`): referencia Mi4 (`E4`, paso absoluto `30`).
  /// - Clave de Fa (`bass`): referencia Sol2 (`G2`, paso absoluto `18`).
  /// - Clave de Do 3a (`alto`): referencia Fa3 (`F3`, paso absoluto `24`).
  /// - Clave de Do 4a (`tenor`): referencia Re3 (`D3`, paso absoluto `22`).
  int _diatonicStepsFromLine1(
    String rawName, {
    ClefType clef = ClefType.treble,
  }) {
    if (rawName.trim().isEmpty) return 0;
    final parsed = PitchConverter.tryParse(
      rawName,
      defaultOctave: _defaultOctaveForClef(clef),
    );
    final int refAbsStep = switch (clef) {
      ClefType.bass => 18,
      ClefType.tenor => 22,
      ClefType.alto => 24,
      _ => 30,
    };
    if (parsed == null) return 0;
    return parsed.diatonicStep - refAbsStep;
  }
}
