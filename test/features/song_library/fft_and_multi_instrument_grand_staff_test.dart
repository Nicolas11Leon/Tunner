import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/guided_lessons/domain/instrument_pedagogy_adapter_engine.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart';
import 'package:tunner/features/song_library/domain/ensemble_decomposition_entities.dart';
import 'package:tunner/features/song_library/domain/fft_polyphonic_instrument_decomposer.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/workspaces/presentation/composition_notation_workspace_view.dart';

class _TestPitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _TestMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

Float64List _synthesizeHarmonicChord({
  required List<int> midiNotes,
  required int sampleCount,
  double sampleRate = 44100.0,
}) {
  final buffer = Float64List(sampleCount);
  final double amp = 0.65 / math.max(1, midiNotes.length);
  for (final midi in midiNotes) {
    final double f0 = 440.0 * math.pow(2.0, (midi - 69) / 12.0);
    for (int i = 0; i < sampleCount; i++) {
      final double t = i / sampleRate;
      buffer[i] +=
          amp *
          (0.72 * math.sin(2.0 * math.pi * f0 * t) +
              0.20 * math.sin(2.0 * math.pi * (2.0 * f0) * t) +
              0.08 * math.sin(2.0 * math.pi * (3.0 * f0) * t));
    }
  }
  return buffer;
}

class _SpySmuflEngine extends SmuflGlyphPathEngine {
  int gClefCount = 0;
  int fClefCount = 0;
  int braceCount = 0;
  int flagCountCalls = 0;
  final List<Offset> noteheadCenters = [];
  final List<Offset> accidentalCenters = [];

  @override
  void drawGClef(
    Canvas canvas, {
    required Offset anchorLine2,
    required double staffSpace,
    required Color color,
    bool is8va = false,
  }) {
    gClefCount++;
    super.drawGClef(
      canvas,
      anchorLine2: anchorLine2,
      staffSpace: staffSpace,
      color: color,
      is8va: is8va,
    );
  }

  @override
  void drawFClef(
    Canvas canvas, {
    required Offset anchorLine4,
    required double staffSpace,
    required Color color,
  }) {
    fClefCount++;
    super.drawFClef(
      canvas,
      anchorLine4: anchorLine4,
      staffSpace: staffSpace,
      color: color,
    );
  }

  @override
  void drawBrace(
    Canvas canvas, {
    required Offset topLeft,
    required double totalHeight,
    required double staffSpace,
    required Color color,
  }) {
    braceCount++;
    super.drawBrace(
      canvas,
      topLeft: topLeft,
      totalHeight: totalHeight,
      staffSpace: staffSpace,
      color: color,
    );
  }

  @override
  void drawNotehead(
    Canvas canvas, {
    required Offset center,
    required double staffSpace,
    required Color color,
    bool isWhole = false,
    bool isHalf = false,
  }) {
    noteheadCenters.add(center);
    super.drawNotehead(
      canvas,
      center: center,
      staffSpace: staffSpace,
      color: color,
      isWhole: isWhole,
      isHalf: isHalf,
    );
  }

  @override
  void drawAccidental(
    Canvas canvas, {
    required Offset center,
    required double staffSpace,
    required String accidental,
    required Color color,
  }) {
    accidentalCenters.add(center);
    super.drawAccidental(
      canvas,
      center: center,
      staffSpace: staffSpace,
      accidental: accidental,
      color: color,
    );
  }

  @override
  void drawFlag(
    Canvas canvas, {
    required Offset stemTip,
    required double staffSpace,
    required bool isUp,
    required int flagCount,
    required Color color,
  }) {
    flagCountCalls++;
    super.drawFlag(
      canvas,
      stemTip: stemTip,
      staffSpace: staffSpace,
      isUp: isUp,
      flagCount: flagCount,
      color: color,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const adapter = InstrumentPedagogyAdapterEngine();

  group('Zero Lazy Computation & Real FFT Radix-2 Multi-Instrument Suite', () {
    test(
      'getCuratedLibrary returns precomputed SongPackage instances with valid scores in O(1)',
      () {
        final first = SongDecomposerService.getCuratedLibrary();
        final second = SongDecomposerService.getCuratedLibrary();

        expect(first.length, greaterThanOrEqualTo(6));
        expect(first.length, second.length);
        for (int i = 0; i < first.length; i++) {
          expect(identical(first[i], second[i]), isTrue);
          expect(first[i].score.isValidScore, isTrue);
          for (final part in first[i].instrumentParts) {
            expect(part.score.isValidScore, isTrue);
          }
        }
        expect(first.any((p) => p.id == 'bach_minuet_g_major'), isTrue);
        expect(first.any((p) => p.id == 'beethoven_moonlight_sonata'), isTrue);
        expect(first.any((p) => p.id == 'satie_gymnopedie_1'), isTrue);
      },
    );

    test(
      'FFT Radix-2 detects real synthesized harmonic chords from A0 (27.5 Hz) to C7 (2093 Hz)',
      () {
        final decomposer = FftPolyphonicInstrumentDecomposer(fftSize: 8192);
        final samples = _synthesizeHarmonicChord(
          midiNotes: const [21, 60, 96], // La0, Do4, Do7
          sampleCount: 8192,
        );

        final result = decomposer.analyzeFrame(samples);
        expect(result.isSilent, isFalse);
        expect(result.detectedMidiNotes, containsAll(const [21, 60, 96]));
        expect(result.recommendedClef, InstrumentClef.grandStaff);
      },
    );

    test(
      'decomposeAudioSamplesWithFft decomposes real PCM progression into transposed ensemble parts',
      () {
        const sampleRate = 44100;
        const halfSamples = 44100;
        final chord1 = _synthesizeHarmonicChord(
          midiNotes: const [48, 64, 67],
          sampleCount: halfSamples,
        );
        final chord2 = _synthesizeHarmonicChord(
          midiNotes: const [50, 65, 69],
          sampleCount: halfSamples,
        );
        final fullAudio = Float64List(halfSamples * 2)
          ..setRange(0, halfSamples, chord1)
          ..setRange(halfSamples, halfSamples * 2, chord2);

        final pkg = SongDecomposerService.decomposeAudioSamplesWithFft(
          title: 'Progresion Real FFT',
          composer: 'Laboratorio Acustico',
          samples: fullAudio,
          sampleRate: sampleRate.toDouble(),
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
          slots: EnsemblePresetEntity.standardPresets[1].slots,
        );

        expect(pkg.score.isValidScore, isTrue);
        expect(pkg.instrumentParts.length, 3);
        expect(pkg.instrumentParts[0].clef, InstrumentClef.treble);
        expect(pkg.instrumentParts[1].transpositionSemitones, -2);
        expect(pkg.instrumentParts[2].clef, InstrumentClef.bass);

        final celloMidis = pkg.instrumentParts[2].score.measures.first.notes
            .where((n) => !n.isRest)
            .map((n) => adapter.noteNameToMidi(n.noteName)!)
            .toList();
        expect(celloMidis.isNotEmpty, isTrue);
        expect(celloMidis.every((m) => m < 60), isTrue);
      },
    );

    test(
      'parseMelodyText & decomposeForInstruments handle chords, multi-layer (&) and written transposition',
      () {
        const notation =
            '[Re3,La4,Fa#5]:4 [La2,Do#5,Mi5]:4 [Si2,Fa#4,Re5]:4 [Fa#2,La4,Do#5]:4';
        final measures = SongDecomposerService.parseMelodyText(
          notation,
          TimeSignature.commonTime44,
        );
        expect(measures.length, 1);
        expect(measures.first.isValidMeasure, isTrue);
        expect(measures.first.notes.where((n) => n.startTick == 0).length, 3);

        final pkg = SongDecomposerService.decomposeForInstruments(
          title: 'Canon Real',
          composer: 'Pachelbel',
          bpm: 68,
          timeSignature: TimeSignature.commonTime44,
          measures: measures,
          slots: const [
            EnsembleSlotEntity(
              slotId: 'tpt',
              instrument: InstrumentProfileEntity.bbTrumpet,
              role: EnsembleVoiceRole.sopranoLead,
            ),
            EnsembleSlotEntity(
              slotId: 'cello',
              instrument: InstrumentProfileEntity.cello,
              role: EnsembleVoiceRole.bassLine,
            ),
            EnsembleSlotEntity(
              slotId: 'piano',
              instrument: InstrumentProfileEntity.grandPiano,
              role: EnsembleVoiceRole.fullPolyphonic,
            ),
          ],
        );

        expect(pkg.findPartById('tpt')!.clef, InstrumentClef.treble);
        expect(pkg.findPartById('cello')!.clef, InstrumentClef.bass);
        expect(pkg.findPartById('piano')!.clef, InstrumentClef.grandStaff);
      },
    );
  });

  group('Real Canvas Grand Staff, SMuFL Engraving & UI Integration', () {
    test(
      'RealSheetMusicPainter draws Grand Staff with brace, G+F clefs, displaced seconds, staggered accidentals & 2D hit-test',
      () {
        final spy = _SpySmuflEngine();
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);

        final notes = [
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: 2,
            noteName: 'La2',
          ),
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: 2,
            noteName: 'Mi3',
          ),
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: 2,
            noteName: 'Fa#4',
          ),
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: 2,
            noteName: 'Sol#4',
          ),
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: 2,
            noteName: 'Si4',
          ),
          HierarchicalNote.rest(startTick: 2, durationTicks: 14),
        ];

        final painter = RealSheetMusicPainter(
          currentSubTick: 0,
          notes: notes,
          history: const {},
          liveNote: 'La4',
          liveCents: 0.0,
          isCountingIn: false,
          countInBeat: 0,
          clef: InstrumentClef.grandStaff,
          smuflEngine: spy,
        );

        const size = Size(800, 320);
        painter.paint(canvas, size);

        expect(spy.braceCount, 1);
        expect(spy.gClefCount, 1);
        expect(spy.fClefCount, 1);
        expect(spy.noteheadCenters.length, 5);
        expect(spy.flagCountCalls, 2);

        final trebleCenters = spy.noteheadCenters
            .where((c) => c.dy < 160)
            .toList();
        expect(
          trebleCenters.map((c) => c.dx.toStringAsFixed(1)).toSet().length,
          greaterThanOrEqualTo(2),
        );
        expect(spy.accidentalCenters.length, 2);
        expect(
          (spy.accidentalCenters[0].dx - spy.accidentalCenters[1].dx).abs(),
          greaterThan(4.0),
        );

        final upperHit = painter.findNoteIndexAtOffset(
          const Offset(105, 85),
          size,
        );
        final lowerHit = painter.findNoteIndexAtOffset(
          const Offset(105, 225),
          size,
        );
        expect(upperHit, greaterThanOrEqualTo(2));
        expect(lowerHit, lessThan(2));
      },
    );

    testWidgets(
      'SongDecomposerModal decomposes multi-instrument preset into real ensemble parts',
      (tester) async {
        final viewModel = TunerViewModel(
          pitchService: _TestPitchService(),
          metronomeService: _TestMetroService(),
          persistenceService: MemoryPersistenceService(),
          audioSynthesizerService: MemoryAudioSynthesizerService(),
        );
        await viewModel.isInitialized;
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: SongDecomposerModal(viewModel: viewModel),
                      ),
                    ),
                  ),
                  child: const Text('Abrir Descompositor'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir Descompositor'));
        await tester.pumpAndSettle();

        final trioChip = find.byKey(const Key('ensemble_preset_trio_chamber'));
        await tester.ensureVisible(trioChip);
        await tester.tap(trioChip);
        await tester.pumpAndSettle();

        final decomposeBtn = find.textContaining(
          'Descomponer y Cargar al Estudio',
        );
        await tester.ensureVisible(decomposeBtn);
        await tester.tap(decomposeBtn);
        await tester.pumpAndSettle();

        expect(viewModel.activePackage.instrumentParts.length, 3);
        expect(
          viewModel.activePackage.instrumentParts
              .map((p) => p.instrumentId)
              .toList(),
          ['flute', 'bb_clarinet', 'cello'],
        );
      },
    );

    testWidgets(
      'CompositionNotationWorkspaceView displays part selector chips and switches clef cleanly',
      (tester) async {
        final viewModel = TunerViewModel(
          pitchService: _TestPitchService(),
          metronomeService: _TestMetroService(),
          persistenceService: MemoryPersistenceService(),
          audioSynthesizerService: MemoryAudioSynthesizerService(),
        );
        await viewModel.isInitialized;
        addTearDown(viewModel.dispose);

        final measures = SongDecomposerService.parseMelodyText(
          '[Re3,La4,Fa#5]:4 [La2,Do#5,Mi5]:4 [Si2,Fa#4,Re5]:4 [Fa#2,La4,Do#5]:4',
          TimeSignature.commonTime44,
        );
        final pkg = SongDecomposerService.decomposeForInstruments(
          title: 'Canon Real',
          composer: 'Pachelbel',
          bpm: 68,
          timeSignature: TimeSignature.commonTime44,
          measures: measures,
          slots: EnsemblePresetEntity.standardPresets[1].slots,
        );
        viewModel.loadSongPackage(pkg);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 900,
                height: 640,
                child: ListenableBuilder(
                  listenable: viewModel,
                  builder: (context, _) => CompositionNotationWorkspaceView(
                    viewModel: viewModel,
                    palette: TunnerThemePalette.obsidianStudio,
                    onOpenLibraryModal: () {},
                    onOpenMixerModal: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('instrument_parts_selector_bar')),
          findsOneWidget,
        );
        final celloChip = find.byKey(const Key('part_chip_cello_bass'));
        await tester.ensureVisible(celloChip);
        await tester.tap(celloChip);
        await tester.pumpAndSettle();

        expect(viewModel.selectedPartId, 'cello_bass');
        expect(viewModel.activeScoreClef, InstrumentClef.bass);
      },
    );
  });
}
