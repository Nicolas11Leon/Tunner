import '../features/media_vault/data/vault_overdub_service.dart';
import '../features/guided_lessons/data/study_plan_store.dart';
import '../features/pedagogy/data/practice_motivation_store.dart';
import '../features/tuner/data/tuning_statistics_file_store.dart';
import '../features/pedagogy_profiles/data/student_profile_store.dart';
import '../features/chord_analyzer/data/polyphonic_analysis_isolate.dart';
import '../features/dj_console/data/local_dj_track_analysis_cache.dart';
import '../features/dj_console/data/local_dj_hot_cue_store.dart';
import 'dart:async';
import 'dart:io';
import '../core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import '../core/audio/domain/ffi/i_native_dsp_bridge.dart';
import '../core/audio/domain/i_audio_transcoder_port.dart';
import '../core/audio/domain/i_studio_audio_engine.dart';
import '../core/audio/domain/i_studio_audio_input_engine.dart';
import '../core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart';
import '../core/audio/infrastructure/ffi/native_dsp_ffi_bridge.dart';
import '../core/audio/infrastructure/memory_studio_audio_engine.dart';
import '../core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import '../core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import '../core/audio/infrastructure/studio_audio_engine.dart';
import '../core/audio/infrastructure/studio_audio_hardware_persistence_service.dart';
import '../core/audio/infrastructure/studio_audio_input_engine.dart';
import '../core/audio/infrastructure/studio_master_clock_service.dart';
import '../core/audio/infrastructure/studio_master_dsp_chain.dart';
import '../core/channels/data/studio_patchbay_routing_service.dart';
import '../core/design_system/data/studio_theme_catalog_service.dart';
import '../core/design_system/studio_theme_provider.dart';
import '../core/drag_drop/application/studio_drag_drop_router.dart';
import '../core/drag_drop/application/studio_drag_session_controller.dart';
import '../core/drag_drop/application/studio_drop_undo_stack.dart';
import '../core/file_system/data/local_disk_studio_file_system_repository.dart';
import '../core/file_system/data/process_system_explorer_launcher.dart';
import '../core/file_system/data/platform_file_gateway.dart';
import '../core/file_system/data/posix_file_gateway.dart';
import '../core/file_system/data/studio_workspace_file_system_service.dart';
import '../core/file_system/domain/i_platform_file_gateway.dart';
import '../core/file_system/domain/studio_file_system_repository.dart';
import '../core/logging/infrastructure/studio_debug_logger.dart';
import '../core/packaging/infrastructure/tunner_package_codec_service.dart';
import '../features/pedagogy_report/infrastructure/pedagogical_report_pdf_generator.dart';
import '../features/tuner_viewmodel.dart';
import '../features/tuner/data/pitch_detector_service.dart';
import '../features/metronome/data/metronome_service.dart';
import '../features/metronome/data/native_metronome_service.dart';
import '../features/audio_synthesizer/data/audio_synthesizer_service.dart';
import '../features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import '../features/audio_synthesizer/data/native_sequencer_ffi.dart';
import '../features/audio_synthesizer/data/native_studio_audio_engine.dart';
import '../features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import '../features/audio_synthesizer/data/stem_export_persistence_service.dart';
import '../features/persistence/data/json_local_persistence_service.dart';
import '../features/practice_recorder/data/audio_playback_service.dart';
import '../features/practice_recorder/data/practice_recorder_service.dart';
import '../features/universal_importer/data/universal_score_importer_service.dart';
import '../features/universal_importer/data/json_omr_recognition_options_store.dart';
import '../features/dj_console/presentation/dj_console_view_model.dart';
import '../features/dj_console/data/dj_console_blueprint_storage_service.dart';
import '../features/dj_console/data/dj_deck_audio_service.dart';
import '../features/dj_console/data/dj_keymap_persistence_service.dart';
import '../features/media_vault/data/universal_media_io_service.dart';
import '../features/media_vault/data/media_vault_waveform_cache.dart';
import '../features/media_vault/data/media_vault_session_recovery.dart';
import '../features/media_vault/presentation/media_vault_viewmodel.dart';
import '../features/modular_rack/presentation/modular_rack_viewmodel.dart';
import '../features/project_format/data/local_project_storage_repository.dart';
import '../features/sheet_music/domain/score_session.dart';
import '../features/vocal_autotune/data/local_vocal_take_file_gateway.dart';
import '../features/vocal_autotune/data/vocal_autotune_worker.dart';
import 'package:tunner_mcp/tunner_mcp.dart';
import 'tunner_ipc_gui_sync.dart';
import 'studio_workspace_seed_provider.dart';

/// Composition Root único de Tunner Studio.
/// Centraliza la instanciación e inyección de dependencias de infraestructura y dominio,
/// evitando acoplamientos directos en la capa de presentación y singletons globales en pruebas.
class StudioCompositionRoot {
  final IStudioLogger logger;
  final IPlatformFileGateway platformFileGateway;
  final IAudioTranscoderPort audioTranscoder;
  final NativeDspFfiBridge nativeDspBridge;
  final StudioMasterDspChain masterDspChain;
  final IStudioAudioEngine audioEngine;
  final IStudioAudioInputEngine audioInputEngine;
  final StudioAudioDeviceMatrixService audioMatrixService;
  final AudioSynthesizerService audioSynthesizerService;
  final StudioMasterClockService masterClockService;
  final StudioWorkspaceFileSystemService fileSystemService;
  final StudioPatchbayRoutingService patchbayService;
  final StudioThemeController themeController;
  final StudioThemeCatalogService themeCatalogService;
  final StudioDragDropRouter dragDropRouter;
  final StudioDragSessionController dragSessionController;
  final StudioDropUndoStack dropUndoStack;
  final LocalProjectStorageRepository projectStorageRepository;
  final bool useNativeAudioEngine;
  final NativeAudioEngineFfi? nativeAudioEngine;
  final NativeSequencerFfi? nativeSequencer;
  final ScoreSession scoreSession = ScoreSession();
  TunnerIpcBridge? _ipcBridge;
  TunnerIpcGuiSync? _ipcGuiSync;
  String? _ipcAuthToken;
  final bool _ownsThemeCatalogService;
  final bool _disablePlatformPlugins;
  bool _isDisposed = false;

  StudioCompositionRoot._({
    required this.logger,
    required this.platformFileGateway,
    required this.audioTranscoder,
    required this.nativeDspBridge,
    required this.masterDspChain,
    required this.audioEngine,
    required this.audioInputEngine,
    required this.audioMatrixService,
    required this.audioSynthesizerService,
    required this.masterClockService,
    required this.fileSystemService,
    required this.patchbayService,
    required this.themeController,
    required this.themeCatalogService,
    required this.dragDropRouter,
    required this.dragSessionController,
    required this.dropUndoStack,
    required this.projectStorageRepository,
    required this.useNativeAudioEngine,
    required this.nativeAudioEngine,
    required this.nativeSequencer,
    required bool ownsThemeCatalogService,
    required bool disablePlatformPlugins,
  }) : _ownsThemeCatalogService = ownsThemeCatalogService,
       _disablePlatformPlugins = disablePlatformPlugins;

  static String _resolveDefaultProjectBasePath() {
    final envRoot = Platform.environment['TUNNER_WORKSPACE_ROOT']?.trim();
    if (envRoot != null && envRoot.isNotEmpty) {
      return envRoot;
    }
    final home =
        (Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'])
            ?.trim();
    if (home != null && home.isNotEmpty) {
      final sep = Platform.pathSeparator;
      return '$home${sep}Documents${sep}TunnerProjects';
    }
    return '${Directory.systemTemp.path}${Platform.pathSeparator}TunnerProjects';
  }

  /// Construye un grafo completo de dependencias aislado y determinista.
  factory StudioCompositionRoot.create({
    IStudioLogger logger = const StudioDebugLogger(),
    IPlatformFileGateway? platformFileGateway,
    Directory? workspaceRootOverride,
    Future<Directory> Function()? rootDirectoryProvider,
    StudioFileSystemRepository? fileSystemRepository,
    IStudioAudioEngine? audioEngine,
    IStudioAudioInputEngine? audioInputEngine,
    bool disablePlatformPlugins = false,
    bool isolatedServices = true,
    bool useNativeAudioEngine = true,
    bool autoStartNativeDuplex = true,
  }) {
    final effectiveLogger = logger;
    final fileGateway =
        platformFileGateway ?? PlatformFileGateway(logger: effectiveLogger);
    final Future<Directory> Function()? effectiveRootDirProvider =
        rootDirectoryProvider ??
        (workspaceRootOverride != null
            ? () async => workspaceRootOverride
            : null);
    final audioTranscoder = FfmpegAudioTranscoderService(
      logger: effectiveLogger,
    );
    final dspBridge = NativeDspFfiBridge(logger: effectiveLogger);
    final dspChain = StudioMasterDspChain(bridge: dspBridge);

    NativeAudioEngineFfi? nativeEngine;
    NativeSequencerFfi? nativeSeq;
    if (useNativeAudioEngine &&
        !disablePlatformPlugins &&
        audioEngine == null) {
      final candidate = NativeAudioEngineFfi();
      if (candidate.isNativeAvailable) {
        nativeEngine = candidate;
        nativeSeq = NativeSequencerFfi.attach(candidate);
      } else {
        candidate.dispose();
      }
    } else if (audioEngine is NativeStudioAudioEngine) {
      nativeEngine = audioEngine.nativeEngine;
      nativeSeq = audioEngine.sequencer;
    }

    final bool effectiveUseNative =
        useNativeAudioEngine &&
        !disablePlatformPlugins &&
        nativeEngine != null &&
        nativeEngine.isNativeAvailable;

    final IStudioAudioEngine outEngine =
        audioEngine ??
        (disablePlatformPlugins
            ? MemoryStudioAudioEngine()
            : (effectiveUseNative
                  ? NativeStudioAudioEngine(
                      nativeEngine: nativeEngine,
                      sequencer: nativeSeq,
                      autoStartDuplex: autoStartNativeDuplex,
                      audioTranscoder: audioTranscoder,
                      logger: effectiveLogger,
                    )
                  : StudioAudioEngine(logger: effectiveLogger)));
    final IStudioAudioInputEngine inEngine =
        audioInputEngine ??
        (disablePlatformPlugins
            ? MemoryStudioAudioInputEngine()
            : StudioAudioInputEngine(logger: effectiveLogger));
    final matrixService = StudioAudioDeviceMatrixService(
      outputEngine: outEngine,
      inputEngine: inEngine,
      nativeAudioEngine: outEngine is NativeStudioAudioEngine
          ? outEngine.nativeEngine
          : null,
      persistenceService: StudioAudioHardwarePersistenceService(
        rootDirectoryProvider: effectiveRootDirProvider,
        logger: effectiveLogger,
      ),
      logger: effectiveLogger,
    );
    final synthService = AudioSynthesizerService(
      audioEngine: outEngine,
      audioTranscoder: audioTranscoder,
      disablePlatformPlugin: disablePlatformPlugins,
      useNativeAudioEngine: effectiveUseNative,
      nativeAudioEngine: nativeEngine,
      nativeSequencer: nativeSeq,
      autoStartNativeDuplex: autoStartNativeDuplex,
      logger: effectiveLogger,
    );
    final clockService = StudioMasterClockService(initialBpm: 120.0);
    final diskRepo =
        fileSystemRepository ??
        LocalDiskStudioFileSystemRepository(
          customRootPath: workspaceRootOverride?.path,
          rootDirectoryProvider: rootDirectoryProvider,
          seedProvider: const StudioWorkspaceSeedProvider(),
          systemExplorerLauncher: const ProcessSystemExplorerLauncher(),
          logger: effectiveLogger,
        );
    final fsService = StudioWorkspaceFileSystemService(
      fileSystemRepository: diskRepo,
      logger: effectiveLogger,
    );
    final patchbay = StudioPatchbayRoutingService();
    final themeCtrl = StudioThemeController();
    final themeCatalog = StudioThemeCatalogService(controller: themeCtrl);
    final dragDropRouter = StudioDragDropRouter();
    final dragSessionController = StudioDragSessionController(
      router: dragDropRouter,
    );
    final dropUndoStack = StudioDropUndoStack();

    final String effectiveProjectBaseDir =
        workspaceRootOverride?.path ??
        (fileGateway is PosixFileGateway
            ? fileGateway.rootDirectory.path
            : _resolveDefaultProjectBasePath());
    final Future<String> Function()? projectBaseDirProvider;
    if (workspaceRootOverride != null || fileGateway is PosixFileGateway) {
      projectBaseDirProvider = null;
    } else if (effectiveRootDirProvider != null) {
      projectBaseDirProvider = () async =>
          (await effectiveRootDirProvider()).path;
    } else {
      projectBaseDirProvider = () async {
        try {
          final docsPath = await fileGateway.getDocumentsDirectoryPath();
          if (docsPath.trim().isNotEmpty) return docsPath;
        } catch (error) {
          effectiveLogger.warning(
            'StudioCompositionRoot',
            'Fallback determinista al directorio base por defecto: $error',
          );
        }
        return effectiveProjectBaseDir;
      };
    }

    final projectStorage = LocalProjectStorageRepository(
      baseDirectoryPath: effectiveProjectBaseDir,
      baseDirectoryProvider: projectBaseDirProvider,
    );

    return StudioCompositionRoot._(
      logger: effectiveLogger,
      platformFileGateway: fileGateway,
      audioTranscoder: audioTranscoder,
      nativeDspBridge: dspBridge,
      masterDspChain: dspChain,
      audioEngine: outEngine,
      audioInputEngine: inEngine,
      audioMatrixService: matrixService,
      audioSynthesizerService: synthService,
      masterClockService: clockService,
      fileSystemService: fsService,
      patchbayService: patchbay,
      themeController: themeCtrl,
      themeCatalogService: themeCatalog,
      dragDropRouter: dragDropRouter,
      dragSessionController: dragSessionController,
      dropUndoStack: dropUndoStack,
      projectStorageRepository: projectStorage,
      useNativeAudioEngine: effectiveUseNative,
      nativeAudioEngine: nativeEngine,
      nativeSequencer: nativeSeq,
      ownsThemeCatalogService: isolatedServices,
      disablePlatformPlugins: disablePlatformPlugins,
    );
  }

  void _syncStudioTheme(String themeId) {
    if (_isDisposed) return;
    final normalized = themeId.trim().toLowerCase();
    if (normalized.isEmpty) return;

    final catalogIndex = themeCatalogService.availableSkins.indexWhere(
      (s) => s.id.toLowerCase() == normalized,
    );
    if (catalogIndex >= 0) {
      themeCatalogService.selectSkin(
        themeCatalogService.availableSkins[catalogIndex].id,
      );
    } else {
      themeController.selectById(themeId);
    }
  }

  /// Crea el ViewModel principal con sus dependencias de infraestructura ya inyectadas.
  TunerViewModel createTunerViewModel({bool seedDefaults = true}) {
    return TunerViewModel(
      polyphonicWorker: IsolatePolyphonicAnalysisWorker(),
      seedDefaults: seedDefaults,
      audioDeviceMatrixService: audioMatrixService,
      platformFileGateway: platformFileGateway,
      studyPlanStore: StudyPlanStore(platformFileGateway),
      motivationStore: PracticeMotivationStore(platformFileGateway),
      tuningStatisticsStore: TuningStatisticsFileStore(platformFileGateway),
      studentProfileStore: StudentProfileStore(platformFileGateway),
      audioTranscoder: audioTranscoder,
      workspaceFileSystem: fileSystemService,
      documentsDirectoryProvider: platformFileGateway.getDocumentsDirectoryPath,
      audioSynthesizerService: audioSynthesizerService,
      playbackService: AudioPlaybackService(
        audioEngine: audioEngine,
        disablePlatformPlugin: _disablePlatformPlugins,
      ),
      pitchService: PitchDetectorService(
        inputEngine: audioInputEngine,
        disablePlatformPlugin: _disablePlatformPlugins,
        logger: logger,
      ),
      metronomeService:
          nativeSequencer != null &&
              nativeSequencer!.isAvailable &&
              audioSynthesizerService.isUsingNativeEngine
          ? NativeMetronomeService(nativeSequencer!, MetronomeService())
          : MetronomeService(),
      // El motor nativo opera en modo solo-reproducción (startPlayback), por lo
      // que el micrófono queda libre para grabación WAV simultánea vía record.
      recorderService: PracticeRecorderService(
        disablePlatformPlugin: _disablePlatformPlugins,
        isUsingNativeEngine: audioSynthesizerService.isUsingNativeEngine,
        logger: logger,
      ),
      persistenceService: JsonLocalPersistenceService(
        documentsPathProvider: platformFileGateway.getDocumentsDirectoryPath,
        logger: logger,
      ),
      scoreImporterService: UniversalScoreImporterService(logger: logger),
      omrRecognitionOptionsStore: JsonOmrRecognitionOptionsStore(
        directoryProvider: () async =>
            Directory(await platformFileGateway.getDocumentsDirectoryPath()),
      ),
      exportPersistenceService: StemExportPersistenceService(
        documentsPathProvider: platformFileGateway.getDocumentsDirectoryPath,
      ),
      soundFontSynthesizer: SoundFontSynthesizerService(),
      packageCodec: const TunnerPackageCodecService(),
      heavyComputeRunner: const IsolateHeavyComputeRunner(),
      pedagogicalPdfGenerator: const PedagogicalReportPdfGenerator(),
      vocalTakeFileGateway: LocalVocalTakeFileGateway(
        platformFileGateway: platformFileGateway,
        logger: logger,
      ),
      onStudioThemeIdChanged: _syncStudioTheme,
      scoreSession: scoreSession,
      onScoreSessionUpdated: (score, {scoreId, composer}) {
        _ipcGuiSync?.emitGuiScoreUpdated(
          score,
          scoreId: scoreId,
          composer: composer,
        );
      },
      logger: logger,
    );
  }

  /// Crea el ViewModel de la Consola DJ con motor de audio unificado inyectado.
  DjConsoleViewModel createDjConsoleViewModel() {
    final userSettingsPersistence = JsonLocalPersistenceService(
      documentsPathProvider: platformFileGateway.getDocumentsDirectoryPath,
      logger: logger,
    );
    return DjConsoleViewModel(
      deckAudioPlayer: DjDeckAudioService(
        audioEngine: audioEngine,
        audioTranscoder: audioTranscoder,
        graphEngine: nativeAudioEngine,
        cueOutputDeviceIdProvider: () =>
            audioMatrixService.matrix.cueOutputDevice?.id,
        logger: logger,
      ),
      audioSynthesizer: audioSynthesizerService,
      fileSystemRepository: fileSystemService.fileSystemRepository,
      persistenceService: DjKeymapPersistenceService(logger: logger),
      hotCueStore: LocalDjHotCueStore(),
      trackCache: LocalDjTrackAnalysisCache(),
      fileGateway: platformFileGateway,
      blueprintStorageService: DjConsoleBlueprintStorageService(logger: logger),
      audioTranscoder: audioTranscoder,
      loadJogSensitivity: () async =>
          (await userSettingsPersistence.loadSettings()).jogSensitivity,
      onJogSensitivityChanged: (sensitivity) async {
        final current = await userSettingsPersistence.loadSettings();
        await userSettingsPersistence.saveSettings(
          current.copyWith(jogSensitivity: sensitivity),
        );
      },
      logger: logger,
    );
  }

  /// Crea el ViewModel de la Bóveda Multimedia con servicios de I/O y audio inyectados.
  MediaVaultViewModel createMediaVaultViewModel() {
    return MediaVaultViewModel(
      overdubService: VaultOverdubService(
        input: audioInputEngine,
        output: audioEngine,
        matrix: () => audioMatrixService.matrix,
        storage: fileSystemService.fileSystemRepository,
      ),
      ioService: UniversalMediaIoService(
        audioTranscoder: audioTranscoder,
        scoreImporter: UniversalScoreImporterService(logger: logger),
        logger: logger,
      ),
      fileGateway: platformFileGateway,
      fileSystemRepository: fileSystemService.fileSystemRepository,
      waveformCache: MediaVaultWaveformCache(
        fileSystemService.fileSystemRepository,
      ),
      sessionRecovery: MediaVaultSessionRecovery(
        fileSystemService.fileSystemRepository,
      ),
      audioEngine: audioEngine,
      audioSynthesizer: audioSynthesizerService,
      logger: logger,
    );
  }

  /// Crea el ViewModel del Rack Modular con motores centralizados inyectados.
  ModularRackViewModel createModularRackViewModel({
    TunerViewModel? tunerViewModel,
  }) {
    return ModularRackViewModel(
      autoTuneWorkerFactory: VocalAutoTuneWorker.new,
      audioEngine: audioEngine,
      audioInputEngine: audioInputEngine,
      patchbayService: patchbayService,
      storageRepository: projectStorageRepository,
      fileGateway: platformFileGateway,
      tunerViewModel: tunerViewModel,
      logger: logger,
    );
  }

  INativeDspBridge get dspBridge => nativeDspBridge;
  int? get ipcPort => _ipcBridge?.boundPort;
  String? get ipcAuthToken => _ipcAuthToken;
  TunnerIpcBridge? get ipcBridge => _ipcBridge;
  TunnerIpcGuiSync? get ipcGuiSync => _ipcGuiSync;

  /// Starts the authenticated loopback IPC server for live MCP <-> GUI
  /// [ScoreSession] and playback synchronization.
  Future<int> startIpcServer({
    int port = 0,
    String? authToken,
    required TunerViewModel tunerViewModel,
  }) async {
    final existingPort = _ipcBridge?.boundPort;
    if (existingPort != null) {
      return existingPort;
    }

    final resolvedToken = (authToken != null && authToken.trim().isNotEmpty)
        ? authToken.trim()
        : TunnerIpcBridge.generateAuthToken();
    _ipcAuthToken = resolvedToken;

    final bridge = TunnerIpcBridge(logger: logger, authToken: resolvedToken);
    final boundPort = await bridge.startServer(
      port: port,
      authToken: resolvedToken,
    );
    _ipcBridge = bridge;

    final sync = TunnerIpcGuiSync(
      bridge: bridge,
      scoreSession: scoreSession,
      playbackCoordinator: tunerViewModel.scorePlaybackCoordinator,
      onRemoteScoreUpdated: tunerViewModel.applyRemoteScore,
      onRemotePlaybackStart:
          (score, {startMeasure = 0, startSubTick = 0, bpm}) {
            tunerViewModel.startSyncedScorePlayback(
              score: score,
              startMeasure: startMeasure,
              startSubTick: startSubTick,
              bpm: bpm,
            );
          },
      onRemotePlaybackStop: ({pause = false}) {
        tunerViewModel.stopSyncedScorePlayback(pause: pause);
      },
    );
    _ipcGuiSync = sync;
    tunerViewModel.onScoreSessionUpdated = sync.emitGuiScoreUpdated;
    return boundPort;
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    unawaited(_ipcGuiSync?.dispose());
    unawaited(_ipcBridge?.close());
    masterClockService.dispose();
    audioMatrixService.dispose();
    audioSynthesizerService.dispose();
    audioInputEngine.dispose();
    unawaited(audioEngine.dispose());
    nativeSequencer?.dispose();
    nativeAudioEngine?.dispose();
    fileSystemService.dispose();
    patchbayService.dispose();
    dropUndoStack.dispose();
    dragSessionController.dispose();
    dragDropRouter.clear();
    if (_ownsThemeCatalogService) {
      themeCatalogService.dispose();
    }
    themeController.dispose();
    masterDspChain.dispose();
    nativeDspBridge.dispose();
  }
}
