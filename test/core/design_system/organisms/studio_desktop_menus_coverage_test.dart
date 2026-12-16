import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/domain/studio_workspace_tab_spec.dart';
import 'package:tunner/core/design_system/organisms/studio_desktop_shell/studio_desktop_menus.dart';
import 'package:tunner/core/design_system/organisms/studio_desktop_shell/studio_desktop_shell_controller.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

void main() {
  late StudioDesktopShellController controller;
  late StudioDesktopMenus menus;
  late Map<String, int> calls;
  int? navigatedTab;

  void record(String action) =>
      calls.update(action, (count) => count + 1, ifAbsent: () => 1);

  setUp(() {
    calls = {};
    navigatedTab = null;
    controller = StudioDesktopShellController(
      sidebarMode: 'tree',
      isCommandPromptVisible: false,
      isInspectorVisible: false,
      updateState: (callback) => callback(),
    );
    final props = StudioDesktopShellProps(
      appTitle: 'Tunner',
      appVersion: '9.8.7-test',
      currentBreadcrumb: 'tunner / inicio',
      navigationSections: const [],
      activeItemId: 'item_home',
      currentTabIndex: 0,
      activeView: const SizedBox(),
      secondaryView: null,
      sidebarFooter: null,
      onOpenSearch: () => record('search'),
      onOpenShortcuts: () => record('shortcuts'),
      onOpenSettings: () => record('settings'),
      onOpenMasterConsole: () => record('master'),
      onOpenAutomations: () => record('automations'),
      onOpenCustomizations: () => record('customizations'),
      customStatusItems: const [],
      onCommandSubmitted: null,
      promptSuggestions: const [],
      onOpenHelp: null,
      isRecording: false,
      onToggleRecording: null,
      engineName: 'Test Engine',
      onMenuNewScore: () => record('new_score'),
      onMenuImportFile: () => record('import'),
      onMenuNewPreset: () => record('new_preset'),
      onMenuSaveWorkspace: () => record('save'),
      onMenuSaveAs: () => record('save_as'),
      onMenuExport: () => record('export'),
      onMenuOpenWorkspaceInExplorer: () => record('explorer'),
      onMenuResetWorkspace: () => record('reset'),
      onMenuToggleRack: () => record('rack'),
      onNavigateToTabIndex: (index) => navigatedTab = index,
      onOpenSpectrogram: () => record('spectrogram'),
      customSidebarExplorer: null,
      initialSidebarMode: 'tree',
      bufferLatencyLabel: null,
      initialCommandPromptVisible: false,
      initialInspectorVisible: false,
      rightInspectorContent: null,
      a4Hz: 440,
      tempoBpm: 120,
      activeInstrumentName: 'Piano',
      activeTabId: 'home',
      audioStatusLabel: null,
      isAudioEngineActive: false,
    );
    menus = StudioDesktopMenus(controller, props);
  });

  void useDesktopViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget buildApp() => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              menus.buildTunnerMenu(context, StudioDesignTokens.studioObsidian),
              menus.buildFileMenu(context, StudioDesignTokens.studioObsidian),
              menus.buildWorkspaceMenu(
                context,
                StudioDesignTokens.studioObsidian,
              ),
              menus.buildViewMenu(context, StudioDesignTokens.studioObsidian),
              menus.buildWindowMenu(context, StudioDesignTokens.studioObsidian),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> choose(WidgetTester tester, String menu, String item) async {
    await tester.tap(find.byTooltip(menu));
    await tester.pumpAndSettle();
    expect(find.text(item), findsOneWidget);
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  testWidgets('Tunner menu routes shortcuts, settings, and About dialog', (
    tester,
  ) async {
    useDesktopViewport(tester);
    await tester.pumpWidget(buildApp());
    await choose(tester, 'Tunner', 'Guía de Atajos de Teclado');
    await choose(tester, 'Tunner', 'Preferencias del Estudio...');
    expect(calls, {'shortcuts': 1, 'settings': 1});

    await tester.tap(find.byTooltip('Tunner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acerca de Tunner'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tunner Studio Workstation'), findsOneWidget);
    expect(find.textContaining('Version 9.8.7-test'), findsOneWidget);
    expect(find.textContaining('100% offline'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('Tunner Studio Workstation'), findsNothing);
  });

  testWidgets('File menu items invoke their corresponding callbacks', (
    tester,
  ) async {
    useDesktopViewport(tester);
    await tester.pumpWidget(buildApp());
    await choose(tester, 'Archivos', 'Nuevo Archivo / Partitura...');
    await choose(tester, 'Archivos', 'Abrir Archivo...');
    await choose(tester, 'Archivos', 'Guardar');
    await choose(tester, 'Archivos', 'Guardar como...');
    await choose(
      tester,
      'Archivos',
      'Importar (MusicXML / MIDI / Audio / PDF)...',
    );
    await choose(
      tester,
      'Archivos',
      'Exportar (PDF / MusicXML / MIDI / Stems)...',
    );
    await choose(tester, 'Archivos', 'Abrir carpeta en explorador del sistema');

    expect(calls, {
      'new_score': 1,
      'import': 2,
      'save': 1,
      'save_as': 1,
      'export': 1,
      'explorer': 1,
    });
  });

  testWidgets('Workspace actions route score, preset, save, and reset', (
    tester,
  ) async {
    useDesktopViewport(tester);
    await tester.pumpWidget(buildApp());
    await choose(tester, 'Workspace', 'Nueva Partitura...');
    await choose(tester, 'Workspace', 'Importar Archivo Universal...');
    await choose(tester, 'Workspace', 'Nuevo Preset de Afinación...');
    await choose(tester, 'Workspace', 'Guardar Estado de Sesión');
    await choose(tester, 'Workspace', 'Reiniciar Espacio de Trabajo');

    expect(calls, {
      'new_score': 1,
      'import': 1,
      'new_preset': 1,
      'save': 1,
      'reset': 1,
    });
  });

  testWidgets('View menu toggles shell state and dispatches tools', (
    tester,
  ) async {
    useDesktopViewport(tester);
    await tester.pumpWidget(buildApp());
    await choose(tester, 'View', 'Alternar Barra Lateral');
    expect(controller.isSidebarVisible, isFalse);
    await choose(tester, 'View', 'Alternar Vista Dividida Dual');
    expect(controller.isDualSplitActive, isTrue);
    await choose(tester, 'View', 'Mostrar Barra de Comandos CLI');
    expect(controller.isCommandPromptVisible, isTrue);
    useDesktopViewport(tester);
    await tester.pumpWidget(buildApp());
    await choose(tester, 'View', 'Ocultar Barra de Comandos CLI');
    expect(controller.isCommandPromptVisible, isFalse);
    await choose(tester, 'View', 'Búsqueda Rápida Omnibox');
    await choose(tester, 'View', 'Rack Modular de Estudio');
    await choose(tester, 'View', 'Espectrograma FFT Pantalla Completa');
    await choose(tester, 'View', 'Panel de Automatizaciones');
    await choose(tester, 'View', 'Personalización Técnica DSP');

    expect(calls, {
      'search': 1,
      'rack': 1,
      'spectrogram': 1,
      'automations': 1,
      'customizations': 1,
    });
  });

  testWidgets('Window menu navigates to each canonical tab', (tester) async {
    useDesktopViewport(tester);
    await tester.pumpWidget(buildApp());
    for (final spec in StudioWorkspaceTabSpec.canonicalTabs) {
      await choose(tester, 'Window', spec.windowMenuTitle);
      expect(navigatedTab, spec.index);
    }
  });
}
