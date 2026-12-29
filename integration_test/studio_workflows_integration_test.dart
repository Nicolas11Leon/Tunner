import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_modal.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/score_editor/presentation/score_editor_modal.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';
import 'package:tunner/features/tuner_screen.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/universal_importer/data/universal_score_importer_service.dart';
import 'package:tunner/features/universal_importer/presentation/score_import_tab_view.dart';

const _musicXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Estudio Linux QA</work-title></work>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>4</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>
      <sound tempo="108"/>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>16</duration><type>whole</type></note>
    </measure>
  </part>
</score-partwise>''';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('DJ plays two decks, crossfades and pauses both', (tester) async {
    _sizeDesktop(tester);
    final player = MemoryDjDeckAudioPlayer();
    final model = DjConsoleViewModel(deckAudioPlayer: player);
    addTearDown(model.dispose);
    model.loadTrackSimple('A', title: 'Deck A QA', bpm: 120);
    model.loadTrackSimple('B', title: 'Deck B QA', bpm: 126);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DjConsoleModal(
            viewModel: model,
            palette: TunnerThemePalette.obsidianStudio,
          ),
        ),
      ),
    );
    expect(find.text('Deck A QA'), findsWidgets);
    expect(find.text('Deck B QA'), findsWidgets);
    expect(player.isPlayingA, isFalse);
    expect(player.isPlayingB, isFalse);

    final playA = find.byKey(const Key('deck_A_play_btn'));
    final playB = find.byKey(const Key('deck_B_play_btn'));
    await _tap(tester, playA);
    await _tap(tester, playB);
    expect(find.text('PAUSE'), findsNWidgets(2));
    expect(player.isPlayingA, isTrue);
    expect(player.isPlayingB, isTrue);

    await _tap(tester, find.byKey(const Key('xfader_hard_left_btn')));
    expect(player.volumeA, greaterThan(0.0));
    expect(player.volumeB, closeTo(0.0, 0.0001));
    await _tap(tester, find.byKey(const Key('xfader_hard_right_btn')));
    expect(player.volumeA, closeTo(0.0, 0.0001));
    expect(player.volumeB, greaterThan(0.0));

    await _tap(tester, playB);
    expect(player.isPlayingB, isFalse);
    expect(player.isPlayingA, isTrue);
    await _tap(tester, playA);
    expect(player.isPlayingA, isFalse);
    expect(find.text('PLAY'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Tuner captures, shows the pitch and stops in the initial mode', (
    tester,
  ) async {
    final (model, input) = await _openTuner(tester);
    expect(model.isEssentialMode, isTrue, reason: 'La app arranca en Simple');
    expect(
      find.byKey(const Key('pro_persistent_mic_toggle_btn')),
      findsNothing,
    );

    await _captureConcertA(
      tester,
      model,
      input,
      microphone: find.byKey(const Key('essential_mic_toggle_btn')),
      reading: [
        find.text('La4'),
        find.text('440.0 Hz'),
        find.textContaining('AFINADO'),
      ],
      idle: find.text('ESPERANDO AUDIO'),
    );
  });

  testWidgets('Tuner captures, shows the pitch and stops in Pro mode', (
    tester,
  ) async {
    final (model, input) = await _openTuner(tester);
    await _tap(tester, find.byKey(const Key('toggle_pro_mode_btn')));
    expect(model.isEssentialMode, isFalse, reason: 'El botón pasa a Pro');

    await _captureConcertA(
      tester,
      model,
      input,
      microphone: find.byKey(const Key('pro_persistent_mic_toggle_btn')),
      reading: [find.text('La4 · 440.0 Hz · +0.0 ct'), find.text('AFINADO')],
      idle: find.text('EN ESPERA'),
    );
  });

  testWidgets('Score imports MusicXML, edits a note and undoes the edit', (
    tester,
  ) async {
    _sizeDesktop(tester);
    final synthesizer = MemoryAudioSynthesizerService();
    final model = TunerViewModel(
      persistenceService: MemoryPersistenceService(),
      scoreImporterService: const UniversalScoreImporterService(),
      audioSynthesizerService: synthesizer,
    );
    addTearDown(model.dispose);
    await model.isInitialized;

    List<String> noteNames() => model.activePackage.score.measures.single.notes
        .where((note) => !note.isRest)
        .map((note) => note.noteName)
        .toList();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: model,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => ScoreImportTabView(
                        viewModel: model,
                        filePicker: () async => (
                          bytes: Uint8List.fromList(utf8.encode(_musicXml)),
                          fileName: 'estudio_qa.musicxml',
                        ),
                      ),
                    ),
                    child: const Text('Abrir importador'),
                  ),
                  TextButton(
                    onPressed: () => ScoreEditorModal.show(context),
                    child: const Text('Abrir editor'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Abrir importador'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 25),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    await _tap(tester, find.textContaining('Seleccionar Archivo Local'));
    await _pumpUntil(
      tester,
      () =>
          model.activePackage.title == 'Estudio Linux QA' &&
          find.byType(ScoreImportTabView).evaluate().isEmpty,
      'partitura importada',
    );
    expect(find.textContaining('Estudio Linux QA'), findsWidgets);
    expect(noteNames(), ['Do4']);
    expect(model.bpm, 108);
    final originalNotes = List.of(
      model.activePackage.score.measures.single.notes,
    );

    await _tap(tester, find.text('Abrir editor'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 25),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    expect(find.byType(ScoreEditorModal), findsOneWidget);
    await _tap(tester, find.text('Sol'));
    await _tap(tester, find.text('Insertar Sol4'));
    expect(noteNames().first, 'Sol4');
    expect(synthesizer.playedNotes.last.frequency, closeTo(392.0, 0.1));
    expect(model.canUndoScoreEdit, isTrue);

    await _tap(tester, find.byTooltip('Deshacer (Undo)'));
    expect(model.activePackage.score.measures.single.notes, originalNotes);
    expect(model.canUndoScoreEdit, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// Abre el afinador como lo ve quien no ha guardado ningún ajuste.
Future<(TunerViewModel, _ManualPcmInput)> _openTuner(
  WidgetTester tester,
) async {
  _sizeDesktop(tester);
  final input = _ManualPcmInput();
  final detector = PitchDetectorService(inputEngine: input);
  final model = TunerViewModel(
    pitchService: detector,
    persistenceService: MemoryPersistenceService(),
  );
  addTearDown(input.dispose);
  addTearDown(detector.dispose);
  addTearDown(model.dispose);
  await model.isInitialized;

  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: model,
      child: const MaterialApp(home: TunerScreen()),
    ),
  );
  return (model, input);
}

/// Pulsa [microphone], entrega un La4 al motor de captura, espera [reading],
/// vuelve a pulsar y comprueba que la pantalla vuelve a [idle].
Future<void> _captureConcertA(
  WidgetTester tester,
  TunerViewModel model,
  _ManualPcmInput input, {
  required Finder microphone,
  required List<Finder> reading,
  required Finder idle,
}) async {
  bool visible(Finder text) => text.hitTestable().evaluate().isNotEmpty;
  void expectNoReading(String reason) {
    expect(visible(idle), isTrue, reason: reason);
    expect(find.textContaining('440.0 Hz'), findsNothing, reason: reason);
  }

  expectNoReading('Sin escuchar no hay lectura');
  expect(input.calls, isEmpty);

  await _tap(tester, microphone);
  await _pumpUntil(tester, () => model.isRecording, 'captura iniciada');
  expect(input.calls, ['start'], reason: 'El botón llega al motor de captura');
  expectNoReading('Sin sonido no hay lectura');

  // La nota sigue sonando hasta que se lee, como con un micrófono. El detector
  // descarta los bloques que esperan más de 45 ms, así que uno solo no basta.
  await _pumpUntil(tester, () {
    input.emitConcertA();
    return reading.every(visible);
  }, 'lectura de La4 a 440.0 Hz');

  await _tap(tester, microphone);
  await _pumpUntil(
    tester,
    () => !model.isRecording && visible(idle),
    'captura detenida y lectura borrada',
  );
  expect(input.calls, ['start', 'stop'], reason: 'El motor de captura se para');
  expect(model.frequency, 0);
  expectNoReading('La lectura desaparece al parar');
  await tester.pumpWidget(const SizedBox.shrink());
}

void _sizeDesktop(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pump();
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() ready,
  String operation,
) async {
  final deadline = Stopwatch()..start();
  while (!ready() && deadline.elapsed < const Duration(seconds: 5)) {
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(ready(), isTrue, reason: 'No se completó: $operation');
}

/// Alimenta el puerto del detector real sin iniciar un temporizador ni abrir
/// un micrófono. El escenario decide cuándo entregar las muestras.
class _ManualPcmInput implements IStudioAudioInputEngine {
  final _frames = StreamController<AudioPcmFrame>.broadcast();

  /// Órdenes que han llegado al motor de captura.
  final calls = <String>[];
  int _emittedSamples = 0;

  @override
  bool isCapturing = false;

  @override
  int effectiveSampleRate = 44100;

  @override
  AudioDeviceEntity get currentDevice => AudioDeviceEntity.systemDefault();

  @override
  Stream<AudioPcmFrame> get pcmFrameStream => _frames.stream;

  @override
  Stream<double> get rmsDbStream => const Stream.empty();

  @override
  Stream<double> get peakDbStream => const Stream.empty();

  @override
  Future<List<AudioDeviceEntity>> listInputDevices() async => [currentDevice];

  @override
  Future<void> setInputDevice(String deviceId) async {}

  @override
  Future<void> startCapture({
    int sampleRate = 44100,
    int bufferSize = 1024,
  }) async {
    effectiveSampleRate = sampleRate;
    calls.add('start');
    isCapturing = true;
  }

  @override
  Future<void> stopCapture() async {
    calls.add('stop');
    isCapturing = false;
  }

  /// Entrega el siguiente tramo de un La4 continuo.
  void emitConcertA() {
    // Unos 46 ms de sonido por cada espera de 25 ms de la prueba.
    const sampleCount = 2048;
    const frequencyHz = 440.0;
    const amplitude = 0.5;
    final bytes = Uint8List(sampleCount * 2);
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < sampleCount; i++) {
      final time = (_emittedSamples + i) / effectiveSampleRate;
      final phase = 2 * math.pi * frequencyHz * time;
      data.setInt16(
        i * 2,
        (amplitude * math.sin(phase) * 32767).round(),
        Endian.little,
      );
    }
    _emittedSamples += sampleCount;
    _frames.add(
      AudioPcmFrame.fromPcm16Bytes(
        bytes: bytes,
        sampleRate: effectiveSampleRate,
      ),
    );
  }

  @override
  void dispose() => unawaited(_frames.close());
}
