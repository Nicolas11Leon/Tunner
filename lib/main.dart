import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'app/studio_composition_root.dart';
import 'core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart';
import 'core/audio/domain/ffi/i_native_dsp_bridge.dart';
import 'core/audio/domain/i_audio_transcoder_port.dart';
import 'core/audio/infrastructure/studio_master_dsp_chain.dart';
import 'core/audio/domain/i_studio_audio_device_matrix_service.dart';
import 'core/audio/domain/i_studio_audio_engine.dart';
import 'core/audio/domain/i_studio_audio_input_engine.dart';
import 'core/audio/domain/i_studio_master_clock_service.dart';
import 'core/channels/domain/i_studio_patchbay_routing_service.dart';
import 'core/design_system/studio_theme_provider.dart';
import 'core/drag_drop/application/studio_drag_drop_router.dart';
import 'core/drag_drop/application/studio_drag_session_controller.dart';
import 'core/drag_drop/application/studio_drop_undo_stack.dart';
import 'core/file_system/domain/i_platform_file_gateway.dart';
import 'core/file_system/domain/i_studio_workspace_file_system.dart';
import 'core/logging/domain/i_studio_logger.dart';
import 'core/logging/infrastructure/studio_debug_logger.dart';
import 'core/theme/tunner_theme.dart';
import 'features/audio_onboarding/data/local_audio_onboarding_store.dart';
import 'features/audio_onboarding/domain/audio_onboarding_store.dart';
import 'features/audio_onboarding/presentation/audio_onboarding.dart';
import 'features/dj_console/presentation/dj_console_view_model.dart';
import 'features/media_vault/presentation/media_vault_viewmodel.dart';
import 'features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'features/navigation/presentation/main_app_shell.dart';
import 'features/tuner_viewmodel.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(FfmpegAudioTranscoderService.cleanStaleTemporaryDirectories());
  final compositionRoot = StudioCompositionRoot.create();

  runApp(
    MultiProvider(
      providers: [
        Provider<AudioOnboardingStore>(
          create: (_) => LocalAudioOnboardingStore(),
        ),
        Provider<IStudioWorkspaceFileSystem>.value(
          value: compositionRoot.fileSystemService,
        ),
        Provider<IPlatformFileGateway>.value(
          value: compositionRoot.platformFileGateway,
        ),
        Provider<IAudioTranscoderPort>.value(
          value: compositionRoot.audioTranscoder,
        ),
        Provider<IStudioAudioEngine>.value(value: compositionRoot.audioEngine),
        Provider<IStudioAudioInputEngine>.value(
          value: compositionRoot.audioInputEngine,
        ),
        Provider<IStudioAudioDeviceMatrixService>.value(
          value: compositionRoot.audioMatrixService,
        ),
        Provider<IStudioMasterClockService>.value(
          value: compositionRoot.masterClockService,
        ),
        Provider<IStudioPatchbayRoutingService>.value(
          value: compositionRoot.patchbayService,
        ),
        Provider<StudioDragDropRouter>.value(
          value: compositionRoot.dragDropRouter,
        ),
        Provider<StudioDragSessionController>.value(
          value: compositionRoot.dragSessionController,
        ),
        Provider<StudioDropUndoStack>.value(
          value: compositionRoot.dropUndoStack,
        ),
        Provider<IStudioLogger>.value(value: compositionRoot.logger),
        Provider<INativeDspBridge>.value(
          value: compositionRoot.nativeDspBridge,
        ),
        Provider<IStudioMasterDspChain>.value(
          value: compositionRoot.masterDspChain,
        ),
        Provider<StudioMasterDspChain>.value(
          value: compositionRoot.masterDspChain,
        ),
        ChangeNotifierProvider(
          create: (_) =>
              compositionRoot.createTunerViewModel(seedDefaults: true),
        ),
        ChangeNotifierProvider.value(value: compositionRoot.themeController),
        ChangeNotifierProvider<ModularRackViewModel>(
          create: (_) => compositionRoot.createModularRackViewModel(),
        ),
        ChangeNotifierProvider<DjConsoleViewModel>(
          create: (_) => compositionRoot.createDjConsoleViewModel(),
        ),
        ChangeNotifierProvider<MediaVaultViewModel>(
          create: (_) => compositionRoot.createMediaVaultViewModel(),
        ),
      ],
      child: TunnerApp(compositionRoot: compositionRoot),
    ),
  );
}

/// Aplicación principal Tunner: Laboratorio Acústico y Partituras de Conservatorio.
class TunnerApp extends StatefulWidget {
  final StudioCompositionRoot? compositionRoot;

  const TunnerApp({super.key, this.compositionRoot});

  @override
  State<TunnerApp> createState() => _TunnerAppState();
}

class _TunnerAppState extends State<TunnerApp> {
  final StudioThemeController _fallbackThemeController =
      StudioThemeController();
  StudioThemeController? _observedThemeController;
  String? _lastAppliedPaletteId;
  String? _lastSyncedStudioThemeId;

  void _attachThemeControllerSync(StudioThemeController controller) {
    if (identical(_observedThemeController, controller)) return;
    _observedThemeController?.removeListener(
      _handleStudioThemeControllerChanged,
    );
    _observedThemeController = controller;
    _observedThemeController?.addListener(_handleStudioThemeControllerChanged);
  }

  void _handleStudioThemeControllerChanged() {
    if (!mounted) return;
    final controller = _observedThemeController;
    if (controller == null) return;
    final currentId = controller.tokens.id;
    if (currentId == _lastSyncedStudioThemeId) return;
    _lastSyncedStudioThemeId = currentId;
    try {
      context.read<TunerViewModel>().setActiveStudioThemeId(currentId);
    } catch (_) {
      // Tolerante en árboles de prueba sin TunerViewModel montado.
    }
  }

  @override
  void dispose() {
    _observedThemeController?.removeListener(
      _handleStudioThemeControllerChanged,
    );
    _fallbackThemeController.dispose();
    widget.compositionRoot?.dispose();
    super.dispose();
  }

  void _syncSystemUiStyleIfChanged(TunnerThemePalette palette) {
    if (_lastAppliedPaletteId == palette.id) return;
    _lastAppliedPaletteId = palette.id;

    final isLight = palette.brightness == Brightness.light;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: palette.scaffoldBackground,
        systemNavigationBarIconBrightness: isLight
            ? Brightness.dark
            : Brightness.light,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Selector granular: evita reconstruir MaterialApp en cada frame de pitch (60 FPS)
    final palette = context.select<TunerViewModel, TunnerThemePalette>(
      (vm) => vm.currentPalette,
    );
    StudioThemeController studioThemeController;
    try {
      studioThemeController = context.watch<StudioThemeController>();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'TunnerApp',
        'StudioThemeController no encontrado en arbol; usando fallback: $e',
        error: e,
        stackTrace: st,
      );
      studioThemeController = _fallbackThemeController;
    }

    _attachThemeControllerSync(studioThemeController);
    _syncSystemUiStyleIfChanged(palette);

    return StudioThemeScope(
      controller: studioThemeController,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Tunner: Studio Pitch & Sheet Music Lab',
        theme: ThemeData(
          useMaterial3: true,
          brightness: palette.brightness,
          scaffoldBackgroundColor: palette.scaffoldBackground,
          cardColor: palette.cardBackground,
          colorScheme: ColorScheme.fromSeed(
            seedColor: palette.primaryAccent,
            brightness: palette.brightness,
            surface: palette.cardBackground,
          ),
        ),
        home: AudioOnboardingHost(
          child: MainAppShell(
            nativeDspBridge: widget.compositionRoot?.nativeDspBridge,
            masterDspChain: widget.compositionRoot?.masterDspChain,
          ),
        ),
      ),
    );
  }
}

/// Alias para mantener retrocompatibilidad con tests existentes
typedef FluteTunerApp = TunnerApp;
