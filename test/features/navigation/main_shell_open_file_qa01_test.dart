import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/dj_console/domain/dj_hardware_catalog.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/instrument/domain/instrument_customization_profile.dart';
import 'package:tunner/features/instrument/domain/universal_instrument_definition.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/navigation/presentation/keyboard_shortcuts_modal.dart';
import 'package:tunner/features/navigation/presentation/pro_command_palette_modal.dart';
import 'package:tunner/core/terminal/application/tunner_os_kernel.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/universal_importer/domain/i_score_parser_service.dart';
import 'package:tunner/features/universal_importer/domain/parsed_score_result_entity.dart';

class _ScoreParser implements IScoreParserService {
  final ParsedScoreResult result;

  const _ScoreParser(this.result);

  @override
  bool canParse(String fileName, Uint8List bytes) =>
      !fileName.startsWith('invalid');

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (fileName.startsWith('invalid')) {
      throw const FormatException('Invalid score fixture');
    }
    return result;
  }
}

StudioFileEntity _file(String name, StudioFileType type, {Object? payload}) =>
    StudioFileEntity(
      id: name,
      name: name,
      relativePath: '/workspace/$name',
      modifiedAtMicros: 1,
      extension: name.contains('.') ? name.split('.').last : '',
      fileType: type,
      payload: payload,
    );

void main() {
  testWidgets(
    'open file dispatches presets, scores, DJ skins and generic files',
    (tester) async {
      final vm = TunerViewModel();
      addTearDown(vm.dispose);
      final score = vm.createWorkspaceScore(
        title: 'File action score',
        bpm: 96,
        timeSignature: TimeSignature.commonTime44,
        initialMeasures: 1,
      );

      late MainShellContext shell;
      late MainShellFileActions actions;
      late DjConsoleViewModel djVm;
      var masterConsoleCalls = 0;
      var playPauseCalls = 0;
      var stopCalls = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider<TunerViewModel>.value(
          value: vm,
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
                    shell.terminalKernel = TunnerOsKernel();
                    shell.onOpenMasterConsoleModal = () => masterConsoleCalls++;
                    shell.onMasterTogglePlayPause = () => playPauseCalls++;
                    shell.onMasterStop = () => stopCalls++;
                    actions = MainShellFileActions(shell);
                    return const Scaffold(body: SizedBox.expand());
                  },
                ),
              ),
            ),
          ),
        ),
      );
      addTearDown(shell.disposeViewModels);
      addTearDown(shell.terminalKernel.dispose);

      await actions.handleOpenFile(
        _file('notes.txt', StudioFileType.genericFile),
      );
      await tester.pump();
      expect(
        find.textContaining('Archivo cargado: notes.txt (0 B)'),
        findsOneWidget,
      );

      await actions.handleOpenFile(
        _file(
          'concert-pitch.tuner',
          StudioFileType.tuningPreset,
          payload: <String, dynamic>{
            'referencePitch': 442,
            'temperamentId': 'equal',
          },
        ),
      );
      expect(vm.referencePitch, 442);
      expect(shell.currentIndex, 1);

      await actions.handleOpenFile(
        _file(
          'json-preset.tuner',
          StudioFileType.tuningPreset,
          payload: '{"referencePitch": 443, "temperamentId": "equal"}',
        ),
      );
      expect(vm.referencePitch, 443);

      await actions.handleOpenFile(
        _file(
          'bytes-preset.tuner',
          StudioFileType.tuningPreset,
          payload: Uint8List.fromList(
            '{"referencePitch": 444, "temperamentId": "equal"}'.codeUnits,
          ),
        ),
      );
      expect(vm.referencePitch, 444);

      await actions.handleOpenFile(
        _file('broken-preset.tuner', StudioFileType.tuningPreset, payload: '{'),
      );
      expect(shell.currentIndex, 1);
      expect(vm.referencePitch, 444);

      await actions.handleOpenFile(
        _file('session.score', StudioFileType.score, payload: score),
      );
      expect(vm.activePackage.id, score.id);
      expect(shell.currentIndex, 4);

      final rackProfile = InstrumentCustomizationProfile.defaultFor(
        UniversalInstrumentDefinition.classicalGuitar,
      ).copyWith(referencePitchA4: 432);
      await actions.handleOpenFile(
        _file('guitar.rack', StudioFileType.rackTool, payload: rackProfile),
      );
      expect(shell.testModularRackViewModel!.customization, rackProfile);
      expect(shell.testModularRackViewModel!.lastReferenceA4Hz, 432);
      expect(shell.currentIndex, 3);

      await actions.handleOpenFile(
        _file(
          'flx4.djskin',
          StudioFileType.djBlueprint,
          payload: 'pioneer_ddj_flx4',
        ),
      );
      djVm = shell.testDjConsoleViewModel!;
      expect(djVm.activeSkin.id, DjHardwareCatalog.ddjFlx4().id);
      expect(shell.currentIndex, 5);

      await actions.handleOpenFile(
        _file(
          'json-blueprint.djskin',
          StudioFileType.djBlueprint,
          payload: '{"id":"pioneer_ddj_flx4"}',
        ),
      );
      expect(djVm.activeSkin.id, DjHardwareCatalog.ddjFlx4().id);

      await actions.handleOpenFile(
        _file(
          'bytes-blueprint.djskin',
          StudioFileType.djBlueprint,
          payload: Uint8List.fromList('{"id":"pioneer_ddj_flx4"}'.codeUnits),
        ),
      );
      expect(djVm.activeSkin.id, DjHardwareCatalog.ddjFlx4().id);

      await actions.handleOpenFile(
        _file(
          'broken-blueprint.djskin',
          StudioFileType.djBlueprint,
          payload: '{invalid-json',
        ),
      );
      expect(djVm.activeSkin.id, DjHardwareCatalog.ddjFlx4().id);

      final suggestions = actions.buildPromptSuggestions(vm);
      void execute(String id, [String raw = '']) => suggestions
          .firstWhere((suggestion) => suggestion.id == id)
          .onExecute(raw);
      execute('cmd_tuner');
      expect(shell.currentIndex, 1);
      execute('cmd_bpm', '/bpm 133');
      expect(vm.bpm, 133);
      execute('cmd_calibrar', '/calibrar 441');
      expect(vm.referencePitch, 441);
      execute('cmd_rack');
      expect(shell.currentIndex, 3);
      execute('cmd_scores');
      expect(shell.currentIndex, 4);
      execute('cmd_dj');
      expect(shell.currentIndex, 5);
      execute('cmd_master');
      execute('cmd_playall');
      execute('cmd_stopall');
      expect(masterConsoleCalls, 1);
      expect(playPauseCalls, 1);
      expect(stopCalls, 1);

      await actions.handlePromptCommandSubmitted('   ');
      expect(shell.isTerminalOpen, isFalse);
      expect(shell.terminalExternalHistory, isEmpty);
      await actions.handlePromptCommandSubmitted('help');
      expect(shell.isTerminalOpen, isTrue);
      expect(shell.terminalExternalHistory.single.commandLine, 'help');
      await actions.handlePromptCommandSubmitted('clear');
      expect(shell.terminalExternalHistory, isEmpty);

      final originalTab = shell.currentIndex;
      actions.navigateToTab(999);
      expect(shell.currentIndex, originalTab);
      expect(
        actions.buildCurrentBreadcrumb(),
        StudioWorkspaceTabSpec.byIndex(originalTab).breadcrumb,
      );
      expect(
        actions.buildCurrentActiveItemId(),
        StudioWorkspaceTabSpec.byIndex(originalTab).activeItemId,
      );

      actions.openCommandPalette(vm);
      await tester.pumpAndSettle();
      expect(find.byType(ProCommandPaletteModal), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      actions.openShortcutsGuide(vm);
      await tester.pumpAndSettle();
      expect(find.byType(KeyboardShortcutsCheatSheetModal), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(shell.context).pop();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('musical actions report when audio bytes are unavailable', (
    tester,
  ) async {
    final vm = TunerViewModel();
    addTearDown(vm.dispose);
    late MainShellFileActions actions;
    await tester.pumpWidget(
      ChangeNotifierProvider<TunerViewModel>.value(
        value: vm,
        child: MaterialApp(
          home: Builder(
            builder: (context) => StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Builder(
                builder: (context) {
                  final shell = MainShellContext(
                    getContext: () => context,
                    isMounted: () => context.mounted,
                    updateState: (callback) => callback(),
                  );
                  actions = MainShellFileActions(shell);
                  return const Scaffold(body: SizedBox.expand());
                },
              ),
            ),
          ),
        ),
      ),
    );

    await actions.handleFileMusicalAction(
      _file('missing.wav', StudioFileType.audioWav),
      StudioFileMusicalAction.transformToScoreAndStems,
    );
    await tester.pump();
    expect(
      find.text('No se pudieron leer los bytes de audio: missing.wav'),
      findsOneWidget,
    );
  });

  testWidgets('failed score byte import preserves the active package', (
    tester,
  ) async {
    final vm = TunerViewModel();
    final score = vm.createWorkspaceScore(
      title: 'Parsed score bytes',
      bpm: 92,
      timeSignature: TimeSignature.commonTime44,
      initialMeasures: 1,
    );
    vm.dispose();
    final parserVm = TunerViewModel(
      scoreImporterService: _ScoreParser(
        ParsedScoreResult(
          package: score,
          format: 'MusicXML',
          totalMeasures: score.totalMeasures,
          totalNotes: 0,
        ),
      ),
    );
    addTearDown(parserVm.dispose);
    late MainShellFileActions actions;
    await tester.pumpWidget(
      ChangeNotifierProvider<TunerViewModel>.value(
        value: parserVm,
        child: MaterialApp(
          home: Builder(
            builder: (context) => StudioThemeScope(
              controller: StudioThemeController(
                initialTokens: StudioDesignTokens.studioOledMonochrome,
              ),
              child: Builder(
                builder: (context) {
                  final shell = MainShellContext(
                    getContext: () => context,
                    isMounted: () => context.mounted,
                    updateState: (callback) => callback(),
                  );
                  actions = MainShellFileActions(shell);
                  return const Scaffold(body: SizedBox.expand());
                },
              ),
            ),
          ),
        ),
      ),
    );

    await actions.handleOpenFile(
      _file(
        'parsed.musicxml',
        StudioFileType.score,
        payload: Uint8List.fromList([60, 64, 67]),
      ),
    );
    await tester.pump();
    expect(parserVm.activePackage.id, score.id);
    expect(
      find.text('Partitura cargada en el Editor: parsed.musicxml'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));

    await actions.handleOpenFile(
      _file(
        'invalid.musicxml',
        StudioFileType.score,
        payload: Uint8List.fromList([0, 1, 2]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parserVm.lastImportError, contains('Invalid score fixture'));
    expect(parserVm.activePackage.id, score.id);
  });

  testWidgets('opening WAV with unreadable bytes reports failure', (
    tester,
  ) async {
    final vm = TunerViewModel();
    addTearDown(vm.dispose);
    late MainShellContext shell;
    late MainShellFileActions actions;
    await tester.pumpWidget(
      ChangeNotifierProvider<TunerViewModel>.value(
        value: vm,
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
                  actions = MainShellFileActions(shell);
                  return const Scaffold(body: SizedBox.expand());
                },
              ),
            ),
          ),
        ),
      ),
    );

    await actions.handleOpenFile(_file('missing.wav', StudioFileType.audioWav));
    await tester.pump();

    expect(shell.currentIndex, 0);
    expect(
      find.text('No se pudieron leer los bytes de audio: missing.wav'),
      findsOneWidget,
    );
  });
}
