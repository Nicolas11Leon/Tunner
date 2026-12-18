import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_audio_playback_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_practice_recorder_service.dart';
import 'package:tunner/features/score_editor/presentation/score_editor_modal.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/song_library/domain/song_package_entity.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/universal_importer/data/universal_score_importer_service.dart';

class _MockPitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _MockMetronomeService implements IMetronomeService {
  @override
  void Function(int)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

class _MockRecorderService implements IPracticeRecorderService {
  @override
  Stream<double> get amplitudeStream => const Stream.empty();
  @override
  bool get isRecording => false;
  @override
  Future<void> startRecording({required String destinationPath}) async {}
  @override
  Future<void> pauseRecording() async {}
  @override
  Future<void> resumeRecording() async {}
  @override
  Future<String?> stopRecording() async => null;
  @override
  void dispose() {}
}

class _MockPlaybackService implements IAudioPlaybackService {
  @override
  Stream<Duration> get onPositionChanged => const Stream.empty();
  @override
  Stream<Duration> get onDurationChanged => const Stream.empty();
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();
  @override
  bool get isPlaying => false;
  @override
  Future<void> play(String filePath) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setPlaybackRate(double rate) async {}
  @override
  void dispose() {}
}

void main() {
  late TunerViewModel viewModel;
  late MemoryAudioSynthesizerService memorySynthesizer;

  setUp(() async {
    memorySynthesizer = MemoryAudioSynthesizerService();
    viewModel = TunerViewModel(
      pitchService: _MockPitchService(),
      metronomeService: _MockMetronomeService(),
      recorderService: _MockRecorderService(),
      playbackService: _MockPlaybackService(),
      persistenceService: MemoryPersistenceService(),
      scoreImporterService: const UniversalScoreImporterService(),
      audioSynthesizerService: memorySynthesizer,
    );
    await viewModel.isInitialized;
  });

  tearDown(() {
    viewModel.dispose();
  });

  Widget createWidgetUnderTest(Widget child) {
    return ChangeNotifierProvider<TunerViewModel>.value(
      value: viewModel,
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
  }

  group('ScoreEditorModal Widget Tests', () {
    testWidgets('Ofrece completar y deshacer un compás incompleto', (
      tester,
    ) async {
      final package = viewModel.activePackage;
      final measures = [...package.score.measures];
      measures[0] = measures[0].copyWith(notes: []);
      viewModel.loadSongPackage(
        package.copyWith(score: package.score.copyWith(measures: measures)),
      );
      await tester.pumpWidget(createWidgetUnderTest(const ScoreEditorModal()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('measure_rhythm_warning')), findsOneWidget);
      final fill = find.byKey(const Key('fill_measure_rests'));
      await tester.ensureVisible(fill);
      await tester.tap(fill);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('measure_rhythm_warning')), findsNothing);
      expect(
        viewModel.activePackage.score.measures.first.notes.single.isRest,
        isTrue,
      );
      viewModel.undoScoreEdit();
      await tester.pumpAndSettle();
      expect(viewModel.activePackage.score.measures.first.notes, isEmpty);
      expect(find.byKey(const Key('measure_rhythm_warning')), findsOneWidget);
    });

    testWidgets(
      'Renders header, duration chips, note selector and export buttons',
      (tester) async {
        await tester.pumpWidget(
          createWidgetUnderTest(const ScoreEditorModal()),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('ESTUDIO DE EDICIÓN SMuFL'), findsOneWidget);
        expect(find.text('FIGURA RÍTMICA'), findsOneWidget);
        expect(find.text('Negra'), findsOneWidget);
        expect(find.text('Blanca'), findsOneWidget);
        expect(find.text('Redonda'), findsOneWidget);
        expect(find.text('MusicXML'), findsOneWidget);
        expect(find.text('MIDI (SMF)'), findsOneWidget);
      },
    );

    testWidgets(
      'Inserts note into active score and triggers audible synthesis feedback',
      (tester) async {
        await tester.pumpWidget(
          createWidgetUnderTest(const ScoreEditorModal()),
        );
        await tester.pumpAndSettle();

        // Tap note "Sol"
        final solChip = find.text('Sol');
        await tester.ensureVisible(solChip);
        await tester.pumpAndSettle();
        await tester.tap(solChip);
        await tester.pumpAndSettle();

        // Tap "Insertar Sol4"
        final insertBtn = find.textContaining('Insertar Sol4');
        expect(insertBtn, findsOneWidget);

        await tester.ensureVisible(insertBtn);
        await tester.tap(insertBtn);
        await tester.pumpAndSettle();

        // Verify audible feedback was triggered
        expect(memorySynthesizer.playedNotes, isNotEmpty);
        expect(
          memorySynthesizer.playedNotes.last.frequency,
          closeTo(392.00, 1.0),
        ); // Sol4 ~ 392 Hz

        // Verify note was inserted into score
        final notes = viewModel.activePackage.score.measures.first.notes;
        expect(notes.any((n) => n.noteName == 'Sol4'), isTrue);

        // Verify undo is now enabled
        expect(viewModel.canUndoScoreEdit, isTrue);
      },
    );

    testWidgets('Exports active score to MusicXML and MIDI without errors', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest(const ScoreEditorModal()));
      await tester.pumpAndSettle();

      // Tap MusicXML button
      final xmlBtn = find.text('MusicXML');
      await tester.ensureVisible(xmlBtn);
      await tester.tap(xmlBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('MusicXML'), findsWidgets);

      // Tap MIDI button
      final midiBtn = find.text('MIDI (SMF)');
      await tester.ensureVisible(midiBtn);
      await tester.tap(midiBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('MIDI'), findsWidgets);
    });

    testWidgets(
      'Separates clipboard copy result from disk save result for MusicXML (TF-ED05)',
      (tester) async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                throw PlatformException(code: 'DENIED', message: 'denied');
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(createWidgetUnderTest(const ScoreEditorModal()));
        await tester.pumpAndSettle();

        final xmlBtn = find.text('MusicXML');
        await tester.ensureVisible(xmlBtn);
        await tester.tap(xmlBtn);
        await tester.pumpAndSettle();

        expect(find.textContaining('MusicXML'), findsWidgets);
        expect(
          find.textContaining('No se pudo copiar al portapapeles'),
          findsOneWidget,
        );
        expect(find.text('Reintentar copia'), findsOneWidget);
      },
    );

    testWidgets(
      'Deleting selected note only removes matching voice/staff at that tick (TF-ED01)',
      (tester) async {
        final polyPackage = SongPackage(
          id: 'poly_delete_test',
          title: 'Polyphonic Delete Test',
          composer: 'Tester',
          genre: MusicGenre.classical,
          difficulty: SongDifficulty.beginner,
          defaultBpm: 120,
          tracks: const [],
          score: HierarchicalScore(
            title: 'Polyphonic Delete Test',
            baseBpm: 120,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: TimeSignature.commonTime44,
                notes: const [
                  HierarchicalNote(
                    noteName: 'Do4',
                    durationTicks: 4,
                    startTick: 0,
                    voice: 1,
                    staff: 1,
                  ),
                  HierarchicalNote(
                    noteName: 'Mi4',
                    durationTicks: 4,
                    startTick: 0,
                    voice: 2,
                    staff: 1,
                  ),
                ],
              ),
            ],
          ),
        );

        viewModel.loadSongPackage(polyPackage);
        viewModel.selectMeasure(0);
        viewModel.selectAndPreviewScoreNote(1);

        await tester.pumpWidget(createWidgetUnderTest(const ScoreEditorModal()));
        await tester.pumpAndSettle();

        final deleteBtn = find.text('Borrar');
        expect(deleteBtn, findsOneWidget);
        await tester.ensureVisible(deleteBtn);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();

        final notes = viewModel.activePackage.score.measures.first.notes;
        final voice1Note = notes.firstWhere((n) => n.voice == 1 && n.staff == 1);
        final voice2Note = notes.firstWhere((n) => n.voice == 2 && n.staff == 1);

        expect(voice1Note.noteName, 'Do4');
        expect(voice1Note.isRest, isFalse);
        expect(voice2Note.noteName, '--');
        expect(voice2Note.isRest, isTrue);
      },
    );

    testWidgets(
      'Inserting/updating selected voice 2 note preserves voice 1 at same tick (TF-ED02)',
      (tester) async {
        final polyPackage = SongPackage(
          id: 'poly_insert_test',
          title: 'Polyphonic Insert Test',
          composer: 'Tester',
          genre: MusicGenre.classical,
          difficulty: SongDifficulty.beginner,
          defaultBpm: 120,
          tracks: const [],
          score: HierarchicalScore(
            title: 'Polyphonic Insert Test',
            baseBpm: 120,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: TimeSignature.commonTime44,
                notes: const [
                  HierarchicalNote(
                    noteName: 'Do4',
                    durationTicks: 4,
                    startTick: 0,
                    voice: 1,
                    staff: 1,
                  ),
                  HierarchicalNote(
                    noteName: 'Mi4',
                    durationTicks: 4,
                    startTick: 0,
                    voice: 2,
                    staff: 1,
                  ),
                ],
              ),
            ],
          ),
        );

        viewModel.loadSongPackage(polyPackage);
        viewModel.selectMeasure(0);
        viewModel.selectAndPreviewScoreNote(1);

        await tester.pumpWidget(createWidgetUnderTest(const ScoreEditorModal()));
        await tester.pumpAndSettle();

        final solChip = find.widgetWithText(ChoiceChip, 'Sol');
        expect(solChip, findsOneWidget);
        await tester.ensureVisible(solChip);
        await tester.tap(solChip);
        await tester.pumpAndSettle();

        final insertBtn = find.textContaining('Insertar Sol4');
        expect(insertBtn, findsOneWidget);
        await tester.ensureVisible(insertBtn);
        await tester.tap(insertBtn);
        await tester.pumpAndSettle();

        final notes = viewModel.activePackage.score.measures.first.notes;
        final voice1Note = notes.firstWhere((n) => n.voice == 1 && n.staff == 1);
        final voice2Note = notes.firstWhere((n) => n.voice == 2 && n.staff == 1);

        expect(voice1Note.noteName, 'Do4');
        expect(voice2Note.noteName, 'Sol4');
      },
    );

    testWidgets(
      'Inserting 5 quarter notes in 4/4 advances to next measure at tick 0 without truncating beat 4 (TF-ED03)',
      (tester) async {
        final empty44Package = SongPackage(
          id: 'measure_overflow_test',
          title: 'Measure Overflow Test',
          composer: 'Tester',
          genre: MusicGenre.classical,
          difficulty: SongDifficulty.beginner,
          defaultBpm: 120,
          tracks: const [],
          score: HierarchicalScore(
            title: 'Measure Overflow Test',
            baseBpm: 120,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: TimeSignature.commonTime44,
                notes: const [],
              ),
            ],
          ),
        );

        viewModel.loadSongPackage(empty44Package);
        viewModel.selectMeasure(0);

        await tester.pumpWidget(createWidgetUnderTest(const ScoreEditorModal()));
        await tester.pumpAndSettle();

        final insertBtn = find.textContaining('Insertar Do4');
        expect(insertBtn, findsOneWidget);

        for (var i = 0; i < 5; i++) {
          await tester.ensureVisible(insertBtn);
          await tester.tap(insertBtn);
          await tester.pumpAndSettle();
        }

        final measures = viewModel.activePackage.score.measures;
        expect(measures.length, 2);

        final m1Notes = measures[0].notes.where((n) => !n.isRest).toList();
        expect(m1Notes.length, 4);
        expect(m1Notes.map((n) => n.startTick).toList(), [0, 4, 8, 12]);
        expect(m1Notes.every((n) => n.durationTicks == 4), isTrue);

        final m2Notes = measures[1].notes.where((n) => !n.isRest).toList();
        expect(m2Notes.length, 1);
        expect(m2Notes.first.startTick, 0);
        expect(m2Notes.first.durationTicks, 4);
      },
    );
  });
}
