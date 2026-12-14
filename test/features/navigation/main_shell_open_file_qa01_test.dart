import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/dj_console/domain/dj_hardware_catalog.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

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
        _file('broken-preset.tuner', StudioFileType.tuningPreset, payload: '{'),
      );
      expect(shell.currentIndex, 1);
      expect(vm.referencePitch, 442);

      await actions.handleOpenFile(
        _file('session.score', StudioFileType.score, payload: score),
      );
      expect(vm.activePackage.id, score.id);
      expect(shell.currentIndex, 4);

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
}
