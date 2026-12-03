import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/notation/smufl_font_metadata.dart';
import 'package:tunner/core/notation/smufl_glyph_codepoints.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/sheet_music/presentation/smufl/bravura_font_loader.dart';
import 'package:tunner/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-5.6: Tipografia SMuFL con Bravura y Anclajes de Metadata', () {
    setUp(() {
      RealSheetMusicPainter.resetStaticCacheForTesting();
      SmuflMetadataRegistry.resetToFallback();
    });

    test(
      'Presencia de Bravura.otf (OFL 1.1) y bravura_metadata.json en assets/ y pubspec.yaml',
      () async {
        final fontFile = File('assets/fonts/Bravura.otf');
        final metadataFile = File('assets/fonts/bravura_metadata.json');
        final licenseFile = File('assets/fonts/OFL_Bravura.txt');

        expect(fontFile.existsSync(), isTrue);
        expect(fontFile.lengthSync(), greaterThan(100000));
        expect(metadataFile.existsSync(), isTrue);
        expect(metadataFile.lengthSync(), greaterThan(100000));
        expect(licenseFile.existsSync(), isTrue);
        expect(
          licenseFile.readAsStringSync(),
          contains('SIL OPEN FONT LICENSE'),
        );

        final pubspec = File('pubspec.yaml').readAsStringSync();
        expect(pubspec, contains('family: Bravura'));
        expect(pubspec, contains('assets/fonts/Bravura.otf'));
        expect(pubspec, contains('assets/fonts/bravura_metadata.json'));
        expect(pubspec, contains('assets/fonts/OFL_Bravura.txt'));

        final loadedFromBundle = await rootBundle.loadString(
          BravuraFontLoader.metadataAssetPath,
        );
        expect(loadedFromBundle, isNotEmpty);
      },
    );

    test(
      'BravuraFontLoader parsea bravura_metadata.json con anclajes, glyphBBoxes y engravingDefaults reales',
      () async {
        final metadata = await BravuraFontLoader.ensureLoaded(loadFont: true);

        expect(metadata.fontName, equals('Bravura'));
        expect(metadata.engravingDefaults.stemThickness, closeTo(0.12, 0.001));
        expect(
          metadata.engravingDefaults.staffLineThickness,
          closeTo(0.13, 0.001),
        );
        expect(metadata.engravingDefaults.beamThickness, closeTo(0.5, 0.001));
        expect(
          metadata.engravingDefaults.legerLineThickness,
          closeTo(0.16, 0.001),
        );
        expect(
          metadata.engravingDefaults.legerLineExtension,
          closeTo(0.4, 0.001),
        );

        final noteheadBlackAnchors = metadata.anchorsFor('noteheadBlack');
        expect(noteheadBlackAnchors, isNotNull);
        expect(noteheadBlackAnchors!.stemUpSE?.x, closeTo(1.18, 0.001));
        expect(noteheadBlackAnchors.stemUpSE?.y, closeTo(0.168, 0.001));
        expect(noteheadBlackAnchors.stemDownNW?.x, closeTo(0.0, 0.001));
        expect(noteheadBlackAnchors.stemDownNW?.y, closeTo(-0.168, 0.001));

        final flag8thUpAnchors = metadata.anchorsFor('flag8thUp');
        expect(flag8thUpAnchors?.stemUpNW?.x, closeTo(0.0, 0.001));
        expect(flag8thUpAnchors?.stemUpNW?.y, closeTo(-0.04, 0.001));

        final flag8thDownAnchors = metadata.anchorsFor('flag8thDown');
        expect(flag8thDownAnchors?.stemDownSW?.x, closeTo(0.0, 0.001));
        expect(flag8thDownAnchors?.stemDownSW?.y, closeTo(0.132, 0.001));

        final gClefBBox = metadata.bboxFor('gClef');
        expect(gClefBBox, isNotNull);
        expect(gClefBBox!.bBoxNE.x, closeTo(2.684, 0.001));
        expect(gClefBBox.bBoxNE.y, closeTo(4.392, 0.001));
        expect(gClefBBox.bBoxSW.y, closeTo(-2.632, 0.001));

        // El fallback sincrono coincide con la metadata oficial para los glifos base
        const fallback = SmuflFontMetadata.bravuraFallback;
        expect(
          fallback.anchorsFor('noteheadBlack')?.stemUpSE,
          equals(noteheadBlackAnchors.stemUpSE),
        );
        expect(
          fallback.anchorsFor('noteheadBlack')?.stemDownNW,
          equals(noteheadBlackAnchors.stemDownNW),
        );
        expect(fallback.bboxFor('gClef'), equals(gClefBBox));
      },
    );

    test(
      'SmuflGlyphPathEngine renderiza glifos SMuFL por codepoint con Bravura y sin paths dibujados a mano',
      () async {
        final metadata = await BravuraFontLoader.ensureLoaded(loadFont: true);
        final renderedGlyphs = <SmuflRenderedGlyphRecord>[];
        final engine = SmuflGlyphPathEngine(
          metadata: metadata,
          onGlyphRendered: renderedGlyphs.add,
        );

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        const sp = 12.0;
        const color = Color(0xFF111111);

        // Claves: Sol (U+E050), Fa (U+E062), Do (U+E05C)
        engine.drawGClef(
          canvas,
          anchorLine2: const Offset(30, 100),
          staffSpace: sp,
          color: color,
        );
        engine.drawFClef(
          canvas,
          anchorLine4: const Offset(70, 80),
          staffSpace: sp,
          color: color,
        );
        engine.drawCClef(
          canvas,
          anchorLine: const Offset(110, 90),
          staffSpace: sp,
          color: color,
        );

        // Cabezas de nota: negra (U+E0A4), blanca (U+E0A3), redonda (U+E0A2)
        engine.drawNotehead(
          canvas,
          center: const Offset(150, 90),
          staffSpace: sp,
          color: color,
        );
        engine.drawNotehead(
          canvas,
          center: const Offset(180, 90),
          staffSpace: sp,
          color: color,
          isHalf: true,
        );
        engine.drawNotehead(
          canvas,
          center: const Offset(210, 90),
          staffSpace: sp,
          color: color,
          isWhole: true,
        );

        // Puntillo (U+E1E7) y corchetes (U+E240..U+E243)
        engine.drawAugmentationDot(
          canvas,
          center: const Offset(225, 90),
          staffSpace: sp,
          color: color,
        );
        engine.drawFlag(
          canvas,
          stemTip: const Offset(157, 48),
          staffSpace: sp,
          isUp: true,
          flagCount: 1,
          color: color,
        );
        engine.drawFlag(
          canvas,
          stemTip: const Offset(157, 132),
          staffSpace: sp,
          isUp: false,
          flagCount: 1,
          color: color,
        );
        engine.drawFlag(
          canvas,
          stemTip: const Offset(187, 48),
          staffSpace: sp,
          isUp: true,
          flagCount: 2,
          color: color,
        );
        engine.drawFlag(
          canvas,
          stemTip: const Offset(187, 132),
          staffSpace: sp,
          isUp: false,
          flagCount: 2,
          color: color,
        );

        // Alteraciones (U+E260..U+E264)
        for (final acc in ['b', 'n', '#', '##', 'bb']) {
          engine.drawAccidental(
            canvas,
            center: const Offset(250, 90),
            staffSpace: sp,
            accidental: acc,
            color: color,
          );
        }

        // Silencios (U+E4E3..U+E4E7)
        for (final ticks in [16, 8, 4, 2, 1]) {
          engine.drawRest(
            canvas,
            centerLine3: const Offset(300, 90),
            staffSpace: sp,
            durationTicks: ticks,
            color: color,
          );
        }

        recorder.endRecording().dispose();

        final codepoints = renderedGlyphs.map((g) => g.codepoint).toSet();
        expect(
          codepoints,
          containsAll(<int>[
            SmuflGlyphCodepoints.gClef,
            SmuflGlyphCodepoints.fClef,
            SmuflGlyphCodepoints.cClef,
            SmuflGlyphCodepoints.noteheadBlack,
            SmuflGlyphCodepoints.noteheadHalf,
            SmuflGlyphCodepoints.noteheadWhole,
            SmuflGlyphCodepoints.augmentationDot,
            SmuflGlyphCodepoints.flag8thUp,
            SmuflGlyphCodepoints.flag8thDown,
            SmuflGlyphCodepoints.flag16thUp,
            SmuflGlyphCodepoints.flag16thDown,
            SmuflGlyphCodepoints.accidentalFlat,
            SmuflGlyphCodepoints.accidentalNatural,
            SmuflGlyphCodepoints.accidentalSharp,
            SmuflGlyphCodepoints.accidentalDoubleSharp,
            SmuflGlyphCodepoints.accidentalDoubleFlat,
            SmuflGlyphCodepoints.restWhole,
            SmuflGlyphCodepoints.restHalf,
            SmuflGlyphCodepoints.restQuarter,
            SmuflGlyphCodepoints.rest8th,
            SmuflGlyphCodepoints.rest16th,
          ]),
        );

        for (final record in renderedGlyphs) {
          expect(record.fontFamily, equals('Bravura'));
          expect(record.fontSize, closeTo(sp * 4.0, 0.001));
        }

        // Silencio de redonda (U+E4E3) se ancla en linea 4 (centerLine3.dy - sp)
        final wholeRestRecord = renderedGlyphs.firstWhere(
          (g) => g.codepoint == SmuflGlyphCodepoints.restWhole,
        );
        expect(wholeRestRecord.anchorOrigin.dy, closeTo(90.0 - sp, 0.001));

        // Verificar que SmuflGlyphPathEngine no usa trazados manuales
        final engineSource = File(
          'lib/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart',
        ).readAsStringSync();
        expect(engineSource, isNot(contains('cubicTo')));
        expect(engineSource, isNot(contains('drawOval')));
        expect(engineSource, isNot(contains('quadraticBezierTo')));
      },
    );

    test(
      'Anclajes de plica y tip derivan exactamente de stemUpSE, stemDownNW y glyphBBoxes',
      () async {
        final metadata = await BravuraFontLoader.ensureLoaded(loadFont: false);
        final engine = SmuflGlyphPathEngine(metadata: metadata);
        const sp = 14.0;

        final blackBBox = metadata.bboxFor('noteheadBlack')!;
        final blackAnchors = metadata.anchorsFor('noteheadBlack')!;

        final upAnchor = engine.getStemUpAnchor(sp);
        expect(
          upAnchor.dx,
          closeTo((blackAnchors.stemUpSE!.x - blackBBox.centerX) * sp, 0.001),
        );
        expect(upAnchor.dy, closeTo(-blackAnchors.stemUpSE!.y * sp, 0.001));

        final downAnchor = engine.getStemDownAnchor(sp);
        expect(
          downAnchor.dx,
          closeTo((blackAnchors.stemDownNW!.x - blackBBox.centerX) * sp, 0.001),
        );
        expect(downAnchor.dy, closeTo(-blackAnchors.stemDownNW!.y * sp, 0.001));

        const noteCenter = Offset(120.0, 80.0);
        final upTip = engine.getStemTipOffset(noteCenter, sp, isUp: true);
        final stemThickness = metadata.engravingDefaults.stemThickness * sp;
        expect(
          upTip.dx,
          closeTo(noteCenter.dx + upAnchor.dx - stemThickness / 2.0, 0.001),
        );
        expect(upTip.dy, closeTo(noteCenter.dy - (3.5 * sp), 0.001));
      },
    );

    test(
      'RealSheetMusicPainter integra SmuflGlyphPathEngine con Bravura para claves, alteraciones, notas, silencios y plicas',
      () async {
        final metadata = await BravuraFontLoader.ensureLoaded(loadFont: true);
        final renderedGlyphs = <SmuflRenderedGlyphRecord>[];
        final engine = SmuflGlyphPathEngine(
          metadata: metadata,
          onGlyphRendered: renderedGlyphs.add,
        );

        final painter = RealSheetMusicPainter(
          currentSubTick: 2,
          notes: const [
            HierarchicalNote(startTick: 0, durationTicks: 4, noteName: 'C#4'),
            HierarchicalNote(startTick: 4, durationTicks: 2, noteName: 'Bb4'),
            HierarchicalNote(
              startTick: 6,
              durationTicks: 2,
              noteName: '',
              isRest: true,
            ),
            HierarchicalNote(startTick: 8, durationTicks: 6, noteName: 'Fn5'),
            HierarchicalNote(startTick: 14, durationTicks: 2, noteName: 'G5'),
          ],
          history: const {},
          liveNote: '--',
          liveCents: 0.0,
          isCountingIn: false,
          countInBeat: 0,
          clef: InstrumentClef.treble,
          keySignatureFifths: 2,
          smuflEngine: engine,
        );

        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size(640, 240));
        recorder.endRecording().dispose();

        final codepoints = renderedGlyphs.map((g) => g.codepoint).toSet();
        expect(codepoints, contains(SmuflGlyphCodepoints.gClef));
        expect(codepoints, contains(SmuflGlyphCodepoints.noteheadBlack));
        expect(codepoints, contains(SmuflGlyphCodepoints.augmentationDot));
        expect(codepoints, contains(SmuflGlyphCodepoints.flag8thDown));
        expect(codepoints, contains(SmuflGlyphCodepoints.accidentalSharp));
        expect(codepoints, contains(SmuflGlyphCodepoints.accidentalFlat));
        expect(codepoints, contains(SmuflGlyphCodepoints.accidentalNatural));
        expect(codepoints, contains(SmuflGlyphCodepoints.rest8th));
      },
    );
  });
}
