import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../tuner_viewmodel.dart';
import '../../../song_library/domain/song_package_entity.dart';
import '../../../instrument/domain/instrument_customization_profile.dart';
import '../studio_prompt_suggestions_builder.dart';
import '../../../instrument/presentation/instrument_selector_modal.dart';
import '../../../song_library/presentation/song_decomposer_modal.dart';
import '../pro_command_palette_modal.dart';
import '../studio_command_catalog_builder.dart';
import '../keyboard_shortcuts_modal.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../../../core/file_system/domain/studio_file_system_node.dart';
import '../../../../core/file_system/domain/studio_file_type.dart';
import '../../../../core/terminal/domain/tunner_os_command_entity.dart';
import 'main_shell_context.dart';

class MainShellFileActions {
  final MainShellContext ctx;

  const MainShellFileActions(this.ctx);

  Future<Uint8List?> resolveFileBytes(StudioFileEntity file) async {
    Uint8List? resolvedBytes;
    if (file.payload is Uint8List) {
      resolvedBytes = file.payload as Uint8List;
    } else if (file.payload is String) {
      resolvedBytes = Uint8List.fromList(utf8.encode(file.payload as String));
    }

    final bool hasStructuredPayload =
        file.payload is SongPackage ||
        file.payload is Map<String, dynamic> ||
        file.payload is InstrumentCustomizationProfile;

    if (!hasStructuredPayload &&
        (resolvedBytes == null || resolvedBytes.isEmpty)) {
      try {
        resolvedBytes = await ctx.fileSystemService.fileSystemRepository
            .readFile(file.relativePath);
      } catch (e, st) {
        ctx.logger.warning(
          'MainAppShell',
          'No se pudieron leer bytes en disco para ${file.relativePath}: $e',
          error: e,
          stackTrace: st,
        );
      }
    }
    return resolvedBytes;
  }

  Future<({Uint8List? wavBytes, String wavFileName})> prepareAudioForDjAndScore(
    StudioFileEntity file,
    Uint8List resolvedBytes,
  ) async {
    final dotIdx = file.name.lastIndexOf('.');
    final ext = dotIdx >= 0
        ? file.name.substring(dotIdx + 1).toLowerCase()
        : '';
    final bool hasRiffHeader =
        resolvedBytes.length >= 12 &&
        resolvedBytes[0] == 0x52 &&
        resolvedBytes[1] == 0x49 &&
        resolvedBytes[2] == 0x46 &&
        resolvedBytes[3] == 0x46;

    Uint8List? wavBytes = hasRiffHeader ? resolvedBytes : null;
    String wavFileName = file.name;
    if (!hasRiffHeader &&
        ctx.audioTranscoder.isSupportedCompressedExtension(ext)) {
      final transcoded = await ctx.audioTranscoder.transcodeToWav16BitPcm(
        resolvedBytes,
        fileExtension: ext,
      );
      if (transcoded != null && transcoded.isNotEmpty) {
        wavBytes = transcoded;
        final baseName = dotIdx >= 0
            ? file.name.substring(0, dotIdx)
            : file.name;
        wavFileName = '$baseName.wav';
      }
    }
    return (wavBytes: wavBytes, wavFileName: wavFileName);
  }

  Future<void> handleFileMusicalAction(
    StudioFileEntity file,
    StudioFileMusicalAction action,
  ) async {
    if (action == StudioFileMusicalAction.openInScoreEditor ||
        action == StudioFileMusicalAction.openDefault) {
      await handleOpenFile(file);
      return;
    }

    final context = ctx.context;
    final vm = context.read<TunerViewModel>();
    final tokens = StudioThemeScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final resolvedBytes = await resolveFileBytes(file);
    if (!ctx.mounted) return;

    if (resolvedBytes == null || resolvedBytes.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudieron leer los bytes de audio: ${file.name}'),
          backgroundColor: tokens.accentWarning,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    switch (action) {
      case StudioFileMusicalAction.transformToScoreAndStems:
        navigateToTab(4);
        final parsed = await vm.transcribeAudioFileToScore(
          resolvedBytes,
          file.name,
        );
        if (!context.mounted || !ctx.mounted) return;
        if (parsed == null) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'No se pudo transcribir a partitura: ${file.name} (${vm.lastImportError ?? 'formato no compatible'})',
              ),
              backgroundColor: tokens.accentWarning,
              duration: const Duration(seconds: 3),
            ),
          );
          break;
        }
        SongDecomposerModal.show(context, vm);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Partitura importada; configura la extracción de 4 Stems: ${file.name}',
            ),
            backgroundColor: tokens.accentSuccess,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
      case StudioFileMusicalAction.loadInDjDeckA:
      case StudioFileMusicalAction.loadInDjDeckB:
        final deckId = action == StudioFileMusicalAction.loadInDjDeckA
            ? 'A'
            : 'B';
        final prepared = await prepareAudioForDjAndScore(file, resolvedBytes);
        if (!ctx.mounted) return;
        navigateToTab(5);
        await ctx.djConsoleViewModel.loadDeckTrack(
          deckId: deckId,
          filePath: file.relativePath,
          wavBytes: prepared.wavBytes,
          title: file.name,
          bpm: vm.bpm.toDouble(),
        );
        if (!ctx.mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Audio cargado en Deck $deckId de la Consola DJ: ${file.name}',
            ),
            backgroundColor: tokens.elevatedSurface,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
      case StudioFileMusicalAction.openInScoreEditor:
      case StudioFileMusicalAction.openDefault:
        break;
    }
  }

  Future<void> handleOpenFile(StudioFileEntity file) async {
    final vm = ctx.context.read<TunerViewModel>();
    final tokens = StudioThemeScope.of(ctx.context);
    final messenger = ScaffoldMessenger.of(ctx.context);

    final resolvedBytes = await resolveFileBytes(file);
    if (!ctx.mounted) return;

    switch (file.fileType) {
      case StudioFileType.score:
        navigateToTab(4);
        bool scoreLoaded = false;
        if (file.payload is SongPackage) {
          vm.loadSongPackage(file.payload as SongPackage);
          scoreLoaded = true;
        } else if (resolvedBytes != null && resolvedBytes.isNotEmpty) {
          final parsed = await vm.importScoreFromBytes(
            resolvedBytes,
            file.name,
          );
          if (!ctx.mounted) return;
          scoreLoaded = parsed != null;
        }
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              scoreLoaded
                  ? 'Partitura cargada en el Editor: ${file.name}'
                  : 'No se pudo cargar la partitura: ${file.name}',
            ),
            backgroundColor: scoreLoaded
                ? tokens.accentSuccess
                : tokens.accentWarning,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
      case StudioFileType.audioWav:
        if (resolvedBytes == null || resolvedBytes.isEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'No se pudieron leer los bytes de audio: ${file.name}',
              ),
              backgroundColor: tokens.accentWarning,
              duration: const Duration(seconds: 2),
            ),
          );
          break;
        }

        final prepared = await prepareAudioForDjAndScore(file, resolvedBytes);
        if (!ctx.mounted) return;
        final Uint8List? wavBytesForDj = prepared.wavBytes;
        final String scoreImportFileName = prepared.wavFileName;

        await ctx.djConsoleViewModel.loadDeckTrack(
          deckId: 'A',
          filePath: file.relativePath,
          wavBytes: wavBytesForDj,
          title: file.name,
          bpm: vm.bpm.toDouble(),
        );
        if (!ctx.mounted) return;

        final parsed = await vm.transcribeAudioFileToScore(
          wavBytesForDj ?? resolvedBytes,
          scoreImportFileName,
        );
        if (!ctx.mounted) return;

        final bool keepNotationTab =
            ctx.currentIndex == 4 || ctx.currentIndex == 2;
        if (!keepNotationTab) {
          navigateToTab(5);
        }
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              parsed == null
                  ? 'Audio cargado en Deck A; no se pudo transcribir a partitura: ${file.name} (${vm.lastImportError ?? 'formato no compatible'})'
                  : keepNotationTab
                  ? 'Audio transcrito a partitura y cargado en Deck A: ${file.name}'
                  : 'Audio cargado en Deck A de la Consola DJ y transcrito a partitura: ${file.name}',
            ),
            backgroundColor: parsed == null
                ? tokens.accentWarning
                : tokens.elevatedSurface,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
      case StudioFileType.tuningPreset:
        navigateToTab(1);
        Map<String, dynamic>? presetMap;
        if (file.payload is Map<String, dynamic>) {
          presetMap = file.payload as Map<String, dynamic>;
        } else {
          final String? rawJson = file.payload is String
              ? file.payload as String
              : (resolvedBytes != null && resolvedBytes.isNotEmpty
                    ? utf8.decode(resolvedBytes, allowMalformed: true)
                    : null);
          if (rawJson != null && rawJson.trim().isNotEmpty) {
            try {
              final decoded = jsonDecode(rawJson);
              if (decoded is Map<String, dynamic>) {
                presetMap = decoded;
              }
            } catch (e, st) {
              ctx.logger.warning(
                'MainAppShell',
                'Error decodificando preset de afinacion: $e',
                error: e,
                stackTrace: st,
              );
            }
          }
        }
        if (presetMap != null) {
          final pitch = (presetMap['referencePitch'] as num?)?.toDouble();
          if (pitch != null) vm.setReferencePitch(pitch);
          final temperamentId = presetMap['temperamentId'] as String?;
          if (temperamentId != null) vm.setTemperament(temperamentId);
        }
        messenger.showSnackBar(
          SnackBar(
            content: Text('Preset de afinación activado: ${file.name}'),
            backgroundColor: tokens.accentWarning,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
      case StudioFileType.rackTool:
        navigateToTab(3);
        if (file.payload is InstrumentCustomizationProfile) {
          ctx.modularRackViewModel.updateCustomization(
            file.payload as InstrumentCustomizationProfile,
          );
        }
        messenger.showSnackBar(
          SnackBar(
            content: Text('Módulo de rack cargado: ${file.name}'),
            backgroundColor: tokens.elevatedSurface,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
      case StudioFileType.djBlueprint:
        navigateToTab(5);
        final String? rawBlueprint = file.payload is String
            ? file.payload as String
            : (resolvedBytes != null && resolvedBytes.isNotEmpty
                  ? utf8.decode(resolvedBytes, allowMalformed: true)
                  : null);
        if (rawBlueprint != null && rawBlueprint.trim().isNotEmpty) {
          final trimmed = rawBlueprint.trim();
          String? skinId;
          if (trimmed.startsWith('{')) {
            try {
              final decoded = jsonDecode(trimmed);
              if (decoded is Map<String, dynamic>) {
                skinId = (decoded['skinId'] ?? decoded['id']) as String?;
              }
            } catch (e, st) {
              ctx.logger.warning(
                'MainAppShell',
                'Error decodificando blueprint DJ: $e',
                error: e,
                stackTrace: st,
              );
            }
          } else {
            skinId = trimmed;
          }
          if (skinId != null && skinId.isNotEmpty) {
            ctx.djConsoleViewModel.selectSkin(skinId);
          }
        }
        messenger.showSnackBar(
          SnackBar(
            content: Text('Modelo de consola DJ aplicado: ${file.name}'),
            backgroundColor: tokens.elevatedSurface,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
      case StudioFileType.project:
        navigateToTab(0);
        if (resolvedBytes != null && resolvedBytes.isNotEmpty) {
          // Descompresion DEFLATE + SHA-256 en Isolate secundario: el hilo de
          // UI sigue animando el indicador durante paquetes de hasta 250 MB.
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                key: const Key('project_import_progress_snackbar'),
                content: Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Importando proyecto: ${file.name}...'),
                    ),
                  ],
                ),
                backgroundColor: tokens.elevatedSurface,
                duration: const Duration(minutes: 5),
              ),
            );
          try {
            await vm.importProjectFromTunnerBytesAsync(resolvedBytes);
          } catch (e, st) {
            ctx.logger.warning(
              'MainAppShell',
              'Error importando proyecto .tunner ${file.name}: $e',
              error: e,
              stackTrace: st,
            );
            if (!ctx.mounted) return;
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text('No se pudo importar el proyecto: $e'),
                  backgroundColor: tokens.accentDanger,
                  duration: const Duration(seconds: 4),
                ),
              );
            break;
          }
          if (!ctx.mounted) return;
        }
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Proyecto Tunner restaurado íntegramente: ${file.name}',
              ),
              backgroundColor: tokens.accentSuccess,
              duration: const Duration(seconds: 3),
            ),
          );
        break;
      case StudioFileType.genericFile:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Archivo cargado: ${file.name} (${file.formattedSize})',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        break;
    }
  }

  void openMasterConsole() {
    ctx.onOpenMasterConsoleModal();
  }

  void onAudioMatrixChanged() {
    if (ctx.mounted) {
      ctx.updateState(() {});
    }
  }

  void navigateToTab(int index) {
    if (index >= 0 && index < StudioWorkspaceTabSpec.canonicalTabs.length) {
      ctx.updateState(() {
        ctx.currentIndex = index;
      });
    }
  }

  Future<void> handlePromptCommandSubmitted(String cmd) async {
    final trimmed = cmd.trim();
    if (trimmed.isEmpty) return;
    ctx.updateState(() => ctx.isTerminalOpen = true);
    final result = await ctx.terminalKernel.execute(trimmed);
    if (!ctx.mounted) return;
    ctx.updateState(() {
      if (result.message == 'CLEAR_SCREEN') {
        ctx.terminalExternalHistory.clear();
      } else {
        ctx.terminalExternalHistory.add(
          TunnerOsCommandHistoryItem(commandLine: trimmed, result: result),
        );
      }
    });
  }

  bool isTextInputFocused() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null) return false;
    final focusContext = focus.context;
    if (focusContext != null) {
      if (focusContext.widget is EditableText) return true;
      if (focusContext.findAncestorWidgetOfExactType<EditableText>() != null) {
        return true;
      }
    }
    return false;
  }

  void openInstrumentSelector(TunerViewModel viewModel) {
    unawaited(InstrumentSelectorModal.show(ctx.context, viewModel));
  }

  void openCommandPalette(TunerViewModel viewModel) {
    final commands = StudioCommandCatalogBuilder.build(
      context: ctx.context,
      viewModel: viewModel,
      modularRackViewModel: ctx.modularRackViewModel,
      mediaVaultViewModel: ctx.mediaVaultViewModel,
      onNavigateToTab: navigateToTab,
      onOpenInstrumentSelector: () => openInstrumentSelector(viewModel),
      onToggleSidebar: () => ctx.desktopShellKey.currentState?.toggleSidebar(),
      onToggleDualSplit: () =>
          ctx.desktopShellKey.currentState?.toggleDualSplit(),
      onToggleTerminal: () =>
          ctx.updateState(() => ctx.isTerminalOpen = !ctx.isTerminalOpen),
      onOpenShortcutsGuide: () => openShortcutsGuide(viewModel),
      onOpenMasterConsole: openMasterConsole,
    );

    unawaited(
      ProCommandPaletteModal.show(
        context: ctx.context,
        palette: viewModel.currentPalette,
        commands: commands,
      ),
    );
  }

  void openShortcutsGuide(TunerViewModel viewModel) {
    unawaited(
      KeyboardShortcutsCheatSheetModal.show(
        context: ctx.context,
        palette: viewModel.currentPalette,
      ),
    );
  }

  void parseAndSetBpm(String rawInput, TunerViewModel viewModel) {
    final parts = rawInput.trim().split(RegExp(r'\s+'));
    if (parts.length > 1) {
      final val = int.tryParse(parts[1]);
      if (val != null && val >= 30 && val <= 300) {
        viewModel.updateBpm(val);
        return;
      }
    }
    viewModel.toggleMetronome();
  }

  void parseAndSetPitch(String rawInput, TunerViewModel viewModel) {
    final parts = rawInput.trim().split(RegExp(r'\s+'));
    if (parts.length > 1) {
      final val = double.tryParse(parts[1]);
      if (val != null && val >= 380 && val <= 480) {
        viewModel.setReferencePitch(val);
      }
    }
  }

  List<PromptSuggestion> buildPromptSuggestions(TunerViewModel viewModel) {
    return StudioPromptSuggestionsBuilder.build(
      context: ctx.context,
      viewModel: viewModel,
      onNavigateTab: navigateToTab,
      onParseAndSetBpm: (raw) => parseAndSetBpm(raw, viewModel),
      onParseAndSetPitch: (raw) => parseAndSetPitch(raw, viewModel),
      onToggleTerminal: () =>
          ctx.updateState(() => ctx.isTerminalOpen = !ctx.isTerminalOpen),
      onOpenMasterConsole: openMasterConsole,
      onOpenInstrumentSelector: () => openInstrumentSelector(viewModel),
      onMasterTogglePlayPause: ctx.onMasterTogglePlayPause,
      onMasterStop: ctx.onMasterStop,
    );
  }

  String buildCurrentBreadcrumb() {
    return StudioWorkspaceTabSpec.byIndex(ctx.currentIndex).breadcrumb;
  }

  String buildCurrentActiveItemId() {
    return StudioWorkspaceTabSpec.byIndex(ctx.currentIndex).activeItemId;
  }
}
