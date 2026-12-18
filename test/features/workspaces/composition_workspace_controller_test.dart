import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/features/sheet_music/domain/score_playback_coordinator.dart';
import 'package:tunner/features/sheet_music/presentation/real_sheet_music_painter.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/workspaces/presentation/controllers/composition_workspace_controller.dart';

class _ViewModel implements TunerViewModel {
  int? lastBpm;
  int? selectedMeasure;
  List<HierarchicalNote> notes = [];
  late ScorePlaybackCoordinator playbackCoordinator;
  final List<int> selectedNotes = [];
  int clearedSelections = 0;
  final List<({int measure, int tick})> deletedNotes = [];
  final List<({int measure, int tick, int duration, String name, bool audible})>
  insertedNotes = [];

  @override
  int get totalMeasures => 4;
  @override
  int get currentMeasureIndex => _currentMeasureIndex;
  set currentMeasureIndex(int value) => _currentMeasureIndex = value;
  int _currentMeasureIndex = 0;
  @override
  ScorePlaybackCoordinator get scorePlaybackCoordinator => playbackCoordinator;
  @override
  List<HierarchicalNote> get currentMeasureNotes => notes;
  @override
  void updateBpm(int newBpm) => lastBpm = newBpm;
  @override
  void selectMeasure(int measureIndex) => selectedMeasure = measureIndex;
  @override
  void selectAndPreviewScoreNote(int noteIndex) => selectedNotes.add(noteIndex);
  @override
  void clearSelectedScoreNote() => clearedSelections++;
  @override
  void deleteScoreNote({
    required int measureIndex,
    required int startTick,
    int? voice,
    int? staff,
  }) {
    deletedNotes.add((measure: measureIndex, tick: startTick));
  }

  @override
  void insertOrUpdateScoreNote({
    required int measureIndex,
    required int startTick,
    required int durationTicks,
    required String noteName,
    bool playAudibleFeedback = true,
    int voice = 1,
    int staff = 1,
  }) {
    insertedNotes.add((
      measure: measureIndex,
      tick: startTick,
      duration: durationTicks,
      name: noteName,
      audible: playAudibleFeedback,
    ));
    final index = notes.indexWhere((note) => note.startTick == startTick);
    final updated = HierarchicalNote(
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: noteName,
    );
    if (index < 0) {
      notes = [...notes, updated];
    } else {
      notes = [...notes]..[index] = updated;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late PolyphonicVoicePool voicePool;
  late ScorePlaybackCoordinator coordinator;

  setUp(() {
    voicePool = PolyphonicVoicePool(maxPolyphony: 4);
    coordinator = ScorePlaybackCoordinator(voicePool: voicePool);
  });
  tearDown(() => coordinator.dispose());

  CompositionWorkspaceController createController(_ViewModel vm) {
    vm.playbackCoordinator = coordinator;
    return CompositionWorkspaceController(
      viewModel: vm,
      palette: TunnerThemePalette.obsidianStudio,
      onOpenLibraryModal: () {},
      onOpenMixerModal: () {},
      updateState: (callback) => callback(),
    );
  }

  RealSheetMusicPainter painterFor(_ViewModel vm) => RealSheetMusicPainter(
    currentSubTick: 0,
    notes: vm.currentMeasureNotes,
    history: const {},
    liveNote: '',
    liveCents: 0,
    isCountingIn: false,
    countInBeat: 0,
  );

  test('quick commands clamp measure selection and apply tempo', () {
    final vm = _ViewModel();
    final controller = createController(vm);
    addTearDown(controller.doricoPopoverController.dispose);
    controller.isDoricoPopoverOpen = true;
    controller.doricoPopoverController.text = ' compás 99 ';
    controller.applyDoricoQuickCommand();
    expect(vm.selectedMeasure, 3);
    expect(controller.isDoricoPopoverOpen, isFalse);
    expect(controller.doricoPopoverController.text, isEmpty);
    controller.doricoPopoverController.text = '112 bpm';
    controller.applyDoricoQuickCommand();
    expect(vm.lastBpm, 112);
    controller.doricoPopoverController.text = 'desconocido';
    controller.applyDoricoQuickCommand();
    expect(controller.doricoPopoverController.text, 'desconocido');
  });

  test(
    'AB loop endpoints stay ordered and clear in the playback coordinator',
    () {
      final vm = _ViewModel()..currentMeasureIndex = 2;
      final controller = createController(vm);
      controller.setLoopPointA();
      expect(controller.loopMeasureA, 3);
      expect(controller.loopMeasureB, 3);
      expect(coordinator.isMeasureLoopActive, isFalse);

      vm.currentMeasureIndex = 0;
      controller.setLoopPointB();
      expect(controller.loopMeasureA, 1);
      expect(controller.loopMeasureB, 1);
      expect(controller.isAbLoopActive, isTrue);
      expect(coordinator.loopStartMeasureIndex, 0);
      expect(coordinator.loopEndMeasureIndex, 0);

      vm.currentMeasureIndex = 2;
      controller.setLoopPointA();
      expect(coordinator.loopStartMeasureIndex, 2);
      expect(coordinator.loopEndMeasureIndex, 2);
      controller.clearAbLoop();
      expect(controller.isAbLoopActive, isFalse);
      expect(coordinator.isMeasureLoopActive, isFalse);
    },
  );

  test('canvas writes quantized notes, rests, and skips the left rail', () {
    final vm = _ViewModel()..currentMeasureIndex = 2;
    final controller = createController(vm)
      ..selectedDurationTicks = 3
      ..selectedAccidental = '#';
    final painter = painterFor(vm);
    const size = Size(800, 400);

    controller.handleCanvasTapDown(
      TapDownDetails(localPosition: Offset(500, 100)),
      painter,
      size,
    );
    expect(vm.insertedNotes, hasLength(1));
    expect(vm.insertedNotes.single.measure, 2);
    expect(vm.insertedNotes.single.tick % 3, 0);
    expect(vm.insertedNotes.single.duration, 3);
    expect(vm.insertedNotes.single.name, contains('#'));
    expect(vm.selectedNotes, [0]);

    controller.isRestMode = true;
    controller.handleCanvasTapDown(
      TapDownDetails(localPosition: Offset(700, 100)),
      painterFor(vm),
      size,
    );
    expect(vm.insertedNotes.last.name, '--');

    final count = vm.insertedNotes.length;
    controller.handleCanvasTapDown(
      TapDownDetails(localPosition: Offset(40, 100)),
      painterFor(vm),
      size,
    );
    expect(vm.insertedNotes, hasLength(count));
  });

  test('selection and erase handlers act only on hit notes', () {
    final note = HierarchicalNote.note(
      startTick: 0,
      durationTicks: 4,
      noteName: 'Do4',
    );
    final vm = _ViewModel()..notes = [note];
    final controller = createController(vm);
    const size = Size(800, 400);
    final painter = painterFor(vm);

    controller.editMode = ScoreCanvasEditMode.select;
    controller.handleCanvasTapDown(
      TapDownDetails(localPosition: Offset(80, 100)),
      painter,
      size,
    );
    expect(vm.selectedNotes, [0]);
    controller.handleCanvasTapDown(
      TapDownDetails(localPosition: Offset(700, 100)),
      painter,
      size,
    );
    expect(vm.clearedSelections, 1);

    controller.editMode = ScoreCanvasEditMode.erase;
    controller.handleCanvasTapDown(
      TapDownDetails(localPosition: Offset(80, 100)),
      painter,
      size,
    );
    controller.handleCanvasSecondaryTapDown(
      TapDownDetails(localPosition: Offset(80, 100)),
      painter,
      size,
    );
    expect(vm.deletedNotes, [(measure: 0, tick: 0), (measure: 0, tick: 0)]);
  });

  test('vertical drag preserves duration and clears drag state on end', () {
    final note = HierarchicalNote.note(
      startTick: 0,
      durationTicks: 6,
      noteName: 'La6',
    );
    final vm = _ViewModel()..notes = [note];
    final controller = createController(vm);
    const size = Size(800, 400);
    final painter = painterFor(vm);

    controller.handleCanvasVerticalDragStart(
      DragStartDetails(localPosition: Offset(80, 100)),
      painter,
      size,
    );
    expect(controller.draggingTick, 0);
    expect(vm.selectedNotes, [0]);

    controller.handleCanvasVerticalDragUpdate(
      DragUpdateDetails(globalPosition: const Offset(80, 100)),
      painter,
      size,
    );
    expect(vm.insertedNotes, isEmpty);
    controller.handleCanvasVerticalDragUpdate(
      DragUpdateDetails(globalPosition: const Offset(80, 50)),
      painter,
      size,
    );
    expect(vm.insertedNotes.single.tick, 0);
    expect(vm.insertedNotes.single.duration, 6);

    controller.handleCanvasVerticalDragEnd(DragEndDetails());
    expect(controller.draggingTick, isNull);
    expect(controller.lastDraggedNoteName, isNull);
    controller.handleCanvasVerticalDragUpdate(
      DragUpdateDetails(globalPosition: const Offset(80, 50)),
      painter,
      size,
    );
    expect(vm.insertedNotes, hasLength(1));
  });
}
