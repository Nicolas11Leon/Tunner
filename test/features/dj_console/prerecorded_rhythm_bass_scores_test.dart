import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_track_loader_modal.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _RhythmTestPitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _RhythmTestMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Prerecorded Rhythm Bass Scores (Zero Lazy Computation & DJ Export)', () {
    test(
      'getPrerecordedRhythmBassLibrary returns 7 precomputed valid rhythm bass packages in O(1)',
      () {
        final first = SongDecomposerService.getPrerecordedRhythmBassLibrary();
        final second = SongDecomposerService.getPrerecordedRhythmBassLibrary();

        expect(first.length, 7);
        for (int i = 0; i < first.length; i++) {
          expect(identical(first[i], second[i]), isTrue);
          expect(
            first[i].score.isValidScore,
            isTrue,
            reason: '${first[i].id} invalid',
          );
          final bassPart = first[i].findPartById('bass_groove');
          expect(bassPart, isNotNull);
          expect(bassPart!.clef, InstrumentClef.bass);
          expect(bassPart.score.isValidScore, isTrue);

          final pianoPart = first[i].findPartById('piano_comp');
          expect(pianoPart, isNotNull);
          expect(pianoPart!.clef, InstrumentClef.grandStaff);
        }
      },
    );

    testWidgets(
      'SongDecomposerModal displays Partituras Pregrabadas section and loads rhythm into study',
      (tester) async {
        final viewModel = TunerViewModel(
          pitchService: _RhythmTestPitchService(),
          metronomeService: _RhythmTestMetroService(),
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

        await tester.tap(find.text('Plantillas'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Partituras Pregrabadas'), findsOneWidget);

        final salsaBtn = find.byKey(
          const Key('prerecorded_load_rhythm_salsa_tumbao'),
        );
        await tester.ensureVisible(salsaBtn);
        await tester.tap(salsaBtn);
        await tester.pumpAndSettle();

        expect(viewModel.activePackage.id, 'rhythm_salsa_tumbao');
        expect(
          viewModel.activePackage.findPartById('bass_groove')!.clef,
          InstrumentClef.bass,
        );
      },
    );

    testWidgets(
      'DjTrackLoaderModal loads prerecorded rhythm bass groove directly onto Deck B',
      (tester) async {
        final djVm = DjConsoleViewModel();
        addTearDown(djVm.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DjTrackLoaderModal(deckId: 'B', viewModel: djVm),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('Repertorio'));
        await tester.pumpAndSettle();

        final jazzBassChip = find.byKey(
          const Key('beats_export_rhythm_jazz_walking_bass_bass_groove'),
        );
        await tester.scrollUntilVisible(
          jazzBassChip,
          180.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(jazzBassChip);
        await tester.pumpAndSettle();

        expect(djVm.deckB.trackTitle, contains('Walking Bass'));
        expect(djVm.waveformB.isNotEmpty, isTrue);
      },
    );
  });
}
