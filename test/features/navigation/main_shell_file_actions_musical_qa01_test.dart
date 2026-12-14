import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/domain/i_audio_transcoder_port.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_track_loader_controller.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/universal_importer/domain/i_score_parser_service.dart';
import 'package:tunner/features/universal_importer/domain/parsed_score_result_entity.dart';

class _SuccessfulScoreParser implements IScoreParserService {
  final ParsedScoreResult Function() result;

  const _SuccessfulScoreParser(this.result);

  @override
  bool canParse(String fileName, Uint8List bytes) => true;

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async => result();
}

class _Mp3Transcoder implements IAudioTranscoderPort {
  final Uint8List? wavBytes;
  int calls = 0;

  _Mp3Transcoder(this.wavBytes);

  @override
  bool isSupportedCompressedExtension(String extension) =>
      extension.toLowerCase() == 'mp3';

  @override
  Future<Uint8List?> transcodeToWav16BitPcm(
    Uint8List inputBytes, {
    required String fileExtension,
    int targetSampleRate = 44100,
    int channels = 1,
  }) async {
    calls++;
    return wavBytes;
  }
}

Uint8List _wavBytes() => const CanonicalWavCodec().encodeMono16Bit(
  List<double>.generate(128, (index) => index.isEven ? 0.2 : -0.2),
);

StudioFileEntity _audioFile() => StudioFileEntity(
  id: 'transcription.wav',
  name: 'transcription.wav',
  relativePath: '/workspace/transcription.wav',
  modifiedAtMicros: 1,
  extension: 'wav',
  fileType: StudioFileType.audioWav,
  payload: _wavBytes(),
);

StudioFileEntity _compressedAudioFile() => StudioFileEntity(
  id: 'compressed-track.mp3',
  name: 'compressed-track.mp3',
  relativePath: '/workspace/compressed-track.mp3',
  modifiedAtMicros: 1,
  extension: 'mp3',
  fileType: StudioFileType.audioWav,
  payload: Uint8List.fromList([1, 2, 3, 4]),
);

Future<({MainShellContext shell, MainShellFileActions actions})> _mount(
  WidgetTester tester,
  TunerViewModel viewModel, {
  IAudioTranscoderPort? audioTranscoder,
}) async {
  late MainShellContext shell;
  late MainShellFileActions actions;
  await tester.pumpWidget(
    ChangeNotifierProvider<TunerViewModel>.value(
      value: viewModel,
      child: MaterialApp(
        home: Builder(
          builder: (context) => StudioThemeScope(
            controller: StudioThemeController(
              initialTokens: StudioDesignTokens.studioOledMonochrome,
            ),
            child: Builder(
              builder: (context) {
                shell = MainShellContext(
                  getContext: () => context,
                  isMounted: () => context.mounted,
                  updateState: (callback) => callback(),
                )..currentIndex = 0;
                if (audioTranscoder != null) {
                  shell.audioTranscoder = audioTranscoder;
                }
                actions = MainShellFileActions(shell);
                return const Scaffold(body: SizedBox.expand());
              },
            ),
          ),
        ),
      ),
    ),
  );
  return (shell: shell, actions: actions);
}

void main() {
  testWidgets(
    'failed transcription reports an error and does not claim stems',
    (tester) async {
      final vm = TunerViewModel();
      addTearDown(vm.dispose);
      final harness = await _mount(tester, vm);

      await harness.actions.handleFileMusicalAction(
        _audioFile(),
        StudioFileMusicalAction.transformToScoreAndStems,
      );
      await tester.pump();

      expect(harness.shell.currentIndex, 4);
      expect(
        find.textContaining(
          'No se pudo transcribir a partitura: transcription.wav',
        ),
        findsOneWidget,
      );
      expect(find.byType(SongDecomposerModal), findsNothing);
      expect(find.textContaining('4 Stems: transcription.wav'), findsNothing);
    },
  );

  testWidgets('successful transcription opens the four-stem decomposer', (
    tester,
  ) async {
    late TunerViewModel vm;
    late ParsedScoreResult parsedResult;
    vm = TunerViewModel(
      scoreImporterService: _SuccessfulScoreParser(() => parsedResult),
    );
    final importedPackage = vm.createWorkspaceScore(
      title: 'Transcribed audio',
      bpm: 100,
      timeSignature: TimeSignature.commonTime44,
      initialMeasures: 1,
    );
    parsedResult = ParsedScoreResult(
      package: importedPackage,
      format: 'WAV',
      totalMeasures: importedPackage.totalMeasures,
      totalNotes: 0,
    );
    addTearDown(vm.dispose);
    final harness = await _mount(tester, vm);

    await harness.actions.handleFileMusicalAction(
      _audioFile(),
      StudioFileMusicalAction.transformToScoreAndStems,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(harness.shell.currentIndex, 4);
    expect(vm.activePackage.id, importedPackage.id);
    expect(find.byType(SongDecomposerModal), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('audio open reports transcription failure instead of success', (
    tester,
  ) async {
    final previousIsolateSetting =
        DjVmTrackLoaderController.runAnalysisInIsolate;
    DjVmTrackLoaderController.runAnalysisInIsolate = false;
    addTearDown(
      () => DjVmTrackLoaderController.runAnalysisInIsolate =
          previousIsolateSetting,
    );
    final vm = TunerViewModel();
    addTearDown(vm.dispose);
    final harness = await _mount(tester, vm);
    addTearDown(harness.shell.disposeViewModels);

    await harness.actions.handleOpenFile(_audioFile());
    await tester.pump();

    expect(harness.shell.currentIndex, 5);
    expect(
      find.textContaining(
        'Audio cargado en Deck A; no se pudo transcribir a partitura: transcription.wav',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('transcrito a partitura: transcription.wav'),
      findsNothing,
    );
  });

  testWidgets('audio open preserves the notation tab after successful parse', (
    tester,
  ) async {
    final previousIsolateSetting =
        DjVmTrackLoaderController.runAnalysisInIsolate;
    DjVmTrackLoaderController.runAnalysisInIsolate = false;
    addTearDown(
      () => DjVmTrackLoaderController.runAnalysisInIsolate =
          previousIsolateSetting,
    );
    late ParsedScoreResult parsedResult;
    final vm = TunerViewModel(
      scoreImporterService: _SuccessfulScoreParser(() => parsedResult),
    );
    final importedPackage = vm.createWorkspaceScore(
      title: 'Audio-open score',
      bpm: 100,
      timeSignature: TimeSignature.commonTime44,
      initialMeasures: 1,
    );
    parsedResult = ParsedScoreResult(
      package: importedPackage,
      format: 'WAV',
      totalMeasures: importedPackage.totalMeasures,
      totalNotes: 0,
    );
    addTearDown(vm.dispose);
    final harness = await _mount(tester, vm);
    addTearDown(harness.shell.disposeViewModels);
    harness.shell.currentIndex = 4;

    await harness.actions.handleOpenFile(_audioFile());
    await tester.pump();

    expect(harness.shell.currentIndex, 4);
    expect(vm.activePackage.id, importedPackage.id);
    expect(
      find.textContaining(
        'Audio transcrito a partitura y cargado en Deck A: transcription.wav',
      ),
      findsOneWidget,
    );
  });

  testWidgets('explicit musical actions load audio into either DJ deck', (
    tester,
  ) async {
    final previousIsolateSetting =
        DjVmTrackLoaderController.runAnalysisInIsolate;
    DjVmTrackLoaderController.runAnalysisInIsolate = false;
    addTearDown(
      () => DjVmTrackLoaderController.runAnalysisInIsolate =
          previousIsolateSetting,
    );
    late ParsedScoreResult parsedResult;
    final vm = TunerViewModel(
      scoreImporterService: _SuccessfulScoreParser(() => parsedResult),
    );
    final importedPackage = vm.createWorkspaceScore(
      title: 'DJ action score',
      bpm: 100,
      timeSignature: TimeSignature.commonTime44,
      initialMeasures: 1,
    );
    parsedResult = ParsedScoreResult(
      package: importedPackage,
      format: 'WAV',
      totalMeasures: importedPackage.totalMeasures,
      totalNotes: 0,
    );
    addTearDown(vm.dispose);
    final harness = await _mount(tester, vm);
    addTearDown(harness.shell.disposeViewModels);

    await harness.actions.handleFileMusicalAction(
      _audioFile(),
      StudioFileMusicalAction.loadInDjDeckA,
    );
    expect(harness.shell.currentIndex, 5);
    expect(
      harness.shell.testDjConsoleViewModel!.deckA.trackTitle,
      'transcription.wav',
    );

    await harness.actions.handleFileMusicalAction(
      _audioFile(),
      StudioFileMusicalAction.loadInDjDeckB,
    );
    expect(
      harness.shell.testDjConsoleViewModel!.deckB.trackTitle,
      'transcription.wav',
    );
  });

  testWidgets('compressed audio loads Deck A and transcribes its WAV', (
    tester,
  ) async {
    final previousIsolateSetting =
        DjVmTrackLoaderController.runAnalysisInIsolate;
    DjVmTrackLoaderController.runAnalysisInIsolate = false;
    addTearDown(
      () => DjVmTrackLoaderController.runAnalysisInIsolate =
          previousIsolateSetting,
    );
    late ParsedScoreResult parsedResult;
    final vm = TunerViewModel(
      scoreImporterService: _SuccessfulScoreParser(() => parsedResult),
    );
    final importedPackage = vm.createWorkspaceScore(
      title: 'Transcoded score',
      bpm: 100,
      timeSignature: TimeSignature.commonTime44,
      initialMeasures: 1,
    );
    parsedResult = ParsedScoreResult(
      package: importedPackage,
      format: 'WAV',
      totalMeasures: importedPackage.totalMeasures,
      totalNotes: 0,
    );
    addTearDown(vm.dispose);
    final transcoder = _Mp3Transcoder(_wavBytes());
    final harness = await _mount(tester, vm, audioTranscoder: transcoder);
    addTearDown(harness.shell.disposeViewModels);

    await harness.actions.handleOpenFile(_compressedAudioFile());
    await tester.pump();

    expect(transcoder.calls, 1);
    expect(harness.shell.currentIndex, 5);
    expect(
      harness.shell.testDjConsoleViewModel!.deckA.trackTitle,
      'compressed-track.mp3',
    );
    expect(vm.activePackage.id, importedPackage.id);
  });

  testWidgets('failed MP3 transcode does not claim score import succeeded', (
    tester,
  ) async {
    final previousIsolateSetting =
        DjVmTrackLoaderController.runAnalysisInIsolate;
    DjVmTrackLoaderController.runAnalysisInIsolate = false;
    addTearDown(
      () => DjVmTrackLoaderController.runAnalysisInIsolate =
          previousIsolateSetting,
    );
    final transcoder = _Mp3Transcoder(null);
    final vm = TunerViewModel(audioTranscoder: transcoder);
    addTearDown(vm.dispose);
    final harness = await _mount(tester, vm, audioTranscoder: transcoder);
    addTearDown(harness.shell.disposeViewModels);

    await harness.actions.handleOpenFile(_compressedAudioFile());
    await tester.pump();

    expect(transcoder.calls, 2);
    expect(harness.shell.currentIndex, 5);
    expect(
      vm.lastImportError,
      contains('No se pudo decodificar el archivo de audio'),
    );
    expect(
      find.textContaining('no se pudo transcribir a partitura'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Audio cargado en Deck A de la Consola DJ'),
      findsNothing,
    );
  });
}
