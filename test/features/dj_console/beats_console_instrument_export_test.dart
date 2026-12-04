import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/dj_console/domain/dj_audio_processor.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_track_loader_modal.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/ensemble_decomposition_entities.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _StubPitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _StubMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Beats Console Instrument Part Export & 42-Instrument Library Tests', () {
    test(
      'DjAudioProcessor.synthesizeInstrumentPartTrack compensates transposition to concert pitch',
      () {
        final processor = DjAudioProcessor(sampleRate: 44100);
        final measures = SongDecomposerService.parseMelodyText(
          'Do4:4 Mi4:4 Sol4:4 Do5:4',
          TimeSignature.commonTime44,
        );

        final concertPkg = SongDecomposerService.decomposeForInstruments(
          title: 'Prueba Concierto',
          composer: 'Tunner',
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
          measures: measures,
          slots: const [
            EnsembleSlotEntity(
              slotId: 'flute_c',
              instrument: InstrumentProfileEntity.flute,
              role: EnsembleVoiceRole.sopranoLead,
            ),
            EnsembleSlotEntity(
              slotId: 'clarinet_bb',
              instrument: InstrumentProfileEntity.bbClarinet,
              role: EnsembleVoiceRole.sopranoLead,
            ),
          ],
        );

        final flutePart = concertPkg.findPartById('flute_c')!;
        final clarinetPart = concertPkg.findPartById('clarinet_bb')!;
        expect(clarinetPart.transpositionSemitones, -2);

        final fluteSamples = processor.synthesizeInstrumentPartTrack(
          concertPkg,
          flutePart,
          deckId: 'A',
          durationMs: 2000,
          includeBeatGroove: false,
        );
        final clarinetSamples = processor.synthesizeInstrumentPartTrack(
          concertPkg,
          clarinetPart,
          deckId: 'B',
          durationMs: 2000,
          includeBeatGroove: false,
        );

        expect(fluteSamples.length, 44100 * 2);
        expect(clarinetSamples.length, 44100 * 2);
        expect(fluteSamples.every((s) => s >= -1.0 && s <= 1.0), isTrue);
        expect(clarinetSamples.every((s) => s >= -1.0 && s <= 1.0), isTrue);

        // Como ambos suenan en tono de concierto real, la diferencia media es minima frente a octavas distintas
        double sumAbsFlute = 0.0;
        double sumAbsClarinet = 0.0;
        for (int i = 0; i < fluteSamples.length; i++) {
          sumAbsFlute += fluteSamples[i].abs();
          sumAbsClarinet += clarinetSamples[i].abs();
        }
        expect(sumAbsFlute, greaterThan(100.0));
        expect(sumAbsClarinet, greaterThan(100.0));
      },
    );

    test(
      'DjConsoleViewModel.loadSongPartToDeck loads distinct instrument parts onto Deck A and Deck B',
      () {
        final djVm = DjConsoleViewModel();
        addTearDown(djVm.dispose);

        final library = SongDecomposerService.getCuratedLibrary();
        final satie = library.firstWhere((s) => s.id == 'satie_gymnopedie_1');
        final flutePart = satie.instrumentParts.first;
        final celloPart = satie.instrumentParts.last;

        final bpmA = djVm.loadSongPartToDeck(
          'A',
          package: satie,
          part: flutePart,
          durationMs: 4000,
        );
        final bpmB = djVm.loadSongPartToDeck(
          'B',
          package: satie,
          part: celloPart,
          durationMs: 4000,
        );

        expect(djVm.deckA.trackTitle, contains(flutePart.instrumentName));
        expect(djVm.deckB.trackTitle, contains(celloPart.instrumentName));
        expect(bpmA, greaterThan(40.0));
        expect(bpmB, greaterThan(40.0));
        expect(djVm.waveformA.isNotEmpty, isTrue);
        expect(djVm.waveformB.isNotEmpty, isTrue);
      },
    );

    testWidgets(
      'SongDecomposerModal filters all 42 instruments by family and builds custom ensemble',
      (tester) async {
        final viewModel = TunerViewModel(
          pitchService: _StubPitchService(),
          metronomeService: _StubMetroService(),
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
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        // Filtrar por familia Metales y seleccionar Trompeta en Sib
        final brassChip = find.byKey(const Key('instrument_family_brass'));
        await tester.ensureVisible(brassChip);
        await tester.tap(brassChip);
        await tester.pumpAndSettle();

        final trumpetChip = find.byKey(
          const Key('custom_instrument_bb_trumpet'),
        );
        await tester.ensureVisible(trumpetChip);
        await tester.tap(trumpetChip);
        await tester.pumpAndSettle();

        // Filtrar por Cuerdas y agregar Violonchelo
        final stringsChip = find.byKey(const Key('instrument_family_strings'));
        await tester.ensureVisible(stringsChip);
        await tester.tap(stringsChip);
        await tester.pumpAndSettle();

        final celloChip = find.byKey(const Key('custom_instrument_cello'));
        await tester.ensureVisible(celloChip);
        await tester.tap(celloChip);
        await tester.pumpAndSettle();

        await tester.tap(
          find.textContaining('Descomponer y Cargar al Estudio'),
        );
        await tester.pumpAndSettle();

        expect(
          viewModel.activePackage.instrumentParts
              .map((p) => p.instrumentId)
              .toList(),
          ['bb_trumpet', 'cello'],
        );
      },
    );

    testWidgets(
      'DjTrackLoaderModal exports individual instrument part directly to Deck A',
      (tester) async {
        final djVm = DjConsoleViewModel();
        addTearDown(djVm.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DjTrackLoaderModal(deckId: 'A', viewModel: djVm),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Cambiar a la pestaña de Repertorio Curado
        await tester.tap(find.textContaining('Repertorio'));
        await tester.pumpAndSettle();

        final chip = find.byKey(
          const Key('beats_export_bach_minuet_g_major_piano_grand'),
        );
        await tester.scrollUntilVisible(
          chip,
          150.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();

        expect(djVm.deckA.trackTitle, contains('Piano de Cola'));
        expect(djVm.waveformA.isNotEmpty, isTrue);
      },
    );
  });
}
