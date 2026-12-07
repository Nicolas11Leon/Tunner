import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';

import '../../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../../core/channels/domain/studio_channel_bus.dart';
import '../../../../core/drag_drop/application/studio_drop_undo_stack.dart';
import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../song_library/domain/alexandria_library_catalog.dart';
import '../../../song_library/domain/song_decomposer_service.dart';
import '../../domain/dj_audio_processor.dart';
import '../../domain/dj_console_blueprint_entity.dart';
import '../../domain/dj_hardware_catalog.dart';
import '../../domain/dj_keymap_profile_entity.dart';
import '../../domain/dj_sampler_bank_entity.dart';
import '../../domain/dj_transition_sfx_synthesizer.dart';
import '../dj_console_view_model.dart';
import '../dj_deck_patchbay_bridge.dart';

/// Contrato minimo de acceso al controlador de la estacion DJ para evitar
/// ciclos de importacion entre [DjWorkstationController] y [DjWorkstationDropHandler].
abstract interface class IDjWorkstationDropHost {
  DjConsoleViewModel get viewModel;
  DjDeckPatchbayBridge get patchbayBridge;
}

/// Despachador centralizado de eventos Drag & Drop para todos los modos de
/// [DjStudioWorkstationView] (Split Hibrido, Consola Hardware, Modular DAW y Docking DAW).
///
/// Gestiona:
/// - DND-US-4.1 (#514): Carga en Deck A / Deck B con soporte para audio, partituras,
///   repertorio Alexandria, modificador Alt (play inmediato) y Undo Stack.
/// - DND-US-4.2 (#515): Asignacion en Hot Cue Pads, Sampler Pads, Patchbay (CH A-D)
///   y separacion en Stems Splitter.
/// - DND-US-4.3 (#516): Cambio en caliente de `.djblueprint` / `.djkeymap` sin
///   interrumpir el audio ni la posicion de los decks activos.
class DjWorkstationDropHandler {
  static const Set<StudioDragPayloadKind> deckAcceptedKinds =
      <StudioDragPayloadKind>{
        StudioDragPayloadKind.audioFile,
        StudioDragPayloadKind.scoreFile,
        StudioDragPayloadKind.alexandriaSong,
        StudioDragPayloadKind.mediaClip,
      };

  static const Set<StudioDragPayloadKind> hotCueAcceptedKinds =
      <StudioDragPayloadKind>{
        StudioDragPayloadKind.audioFile,
        StudioDragPayloadKind.mediaClip,
      };

  static const Set<StudioDragPayloadKind> patchbayAcceptedKinds =
      <StudioDragPayloadKind>{
        StudioDragPayloadKind.audioFile,
        StudioDragPayloadKind.mediaClip,
        StudioDragPayloadKind.rackTool,
      };

  static const Set<StudioDragPayloadKind> stemsAcceptedKinds =
      <StudioDragPayloadKind>{
        StudioDragPayloadKind.audioFile,
        StudioDragPayloadKind.mediaClip,
        StudioDragPayloadKind.alexandriaSong,
      };

  static const Set<StudioDragPayloadKind> blueprintAcceptedKinds =
      <StudioDragPayloadKind>{StudioDragPayloadKind.djBlueprint};

  final IDjWorkstationDropHost ctrl;
  int _undoSeq = 0;

  DjWorkstationDropHandler(this.ctrl);

  DjConsoleViewModel get _vm => ctrl.viewModel;

  StudioDropTargetDescriptor deckDescriptor(String deckId) {
    final normalized = deckId.toUpperCase() == 'B' ? 'B' : 'A';
    return StudioDropTargetDescriptor(
      targetId: normalized == 'A' ? 'dj_deck_a' : 'dj_deck_b',
      zone: normalized == 'A'
          ? StudioDropTargetZone.djDeckA
          : StudioDropTargetZone.djDeckB,
      label: 'Deck $normalized',
      acceptedKinds: deckAcceptedKinds,
      metadata: <String, Object?>{'deckId': normalized},
    );
  }

  StudioDropTargetDescriptor hotCuePadDescriptor(String deckId, int slotIndex) {
    final normalized = deckId.toUpperCase() == 'B' ? 'B' : 'A';
    return StudioDropTargetDescriptor(
      targetId: 'dj_hot_cue_${normalized.toLowerCase()}_$slotIndex',
      zone: StudioDropTargetZone.djHotCuePad,
      label: 'Hot Cue ${slotIndex + 1} (Deck $normalized)',
      acceptedKinds: hotCueAcceptedKinds,
      metadata: <String, Object?>{'deckId': normalized, 'padIndex': slotIndex},
    );
  }

  StudioDropTargetDescriptor samplerPadDescriptor(DjSamplerPadType pad) {
    return StudioDropTargetDescriptor(
      targetId: 'dj_sampler_pad_${pad.name}',
      zone: StudioDropTargetZone.djHotCuePad,
      label: 'Sampler ${pad.label}',
      acceptedKinds: hotCueAcceptedKinds,
      metadata: <String, Object?>{'samplerPad': pad.name},
    );
  }

  StudioDropTargetDescriptor patchbayChannelDescriptor(
    String channelId,
    String label,
  ) {
    return StudioDropTargetDescriptor(
      targetId: 'dj_patchbay_$channelId',
      zone: StudioDropTargetZone.djPatchbayChannel,
      label: label,
      acceptedKinds: patchbayAcceptedKinds,
      metadata: <String, Object?>{'channelId': channelId},
    );
  }

  StudioDropTargetDescriptor stemsSplitterDescriptor(String deckId) {
    final normalized = deckId.toUpperCase() == 'B' ? 'B' : 'A';
    return StudioDropTargetDescriptor(
      targetId: 'dj_stems_splitter_${normalized.toLowerCase()}',
      zone: StudioDropTargetZone.djStemsSplitter,
      label: 'Stems Deck $normalized',
      acceptedKinds: stemsAcceptedKinds,
      metadata: <String, Object?>{'deckId': normalized},
    );
  }

  StudioDropTargetDescriptor blueprintDescriptor() {
    return StudioDropTargetDescriptor(
      targetId: 'dj_console_blueprint',
      zone: StudioDropTargetZone.djConsoleBlueprint,
      label: 'Blueprint / Keymap DJ',
      acceptedKinds: blueprintAcceptedKinds,
    );
  }

  /// Carga un payload sobre Deck A o Deck B (DND-US-4.1).
  Future<StudioDropExecutionResult> handleDeckDrop(
    BuildContext context,
    String deckId,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final undoStack = _tryReadUndoStack(context);
    final normalized = deckId.toUpperCase() == 'B' ? 'B' : 'A';
    final prevDeck = normalized == 'A' ? _vm.deckA : _vm.deckB;
    final prevTitle = prevDeck.trackTitle;
    final prevArtist = prevDeck.artist;
    final prevBpm = prevDeck.bpm;
    final prevCamelotKey = prevDeck.camelotKey;
    final prevWasPlaying = prevDeck.isPlaying;
    final prevPositionMs = prevDeck.currentPositionMs;

    if (prevWasPlaying) {
      _vm.pauseDeck(normalized);
    }

    await _loadPayloadIntoDeck(normalized, payload);

    final shouldAutoPlay =
        prevWasPlaying || modifier == StudioDropModifier.altSecondary;
    if (shouldAutoPlay) {
      _vm.playDeck(normalized);
    }

    undoStack?.record(
      StudioDropUndoEntry(
        id: 'dj_deck_${normalized.toLowerCase()}_${++_undoSeq}',
        description: 'Cargado "${payload.title}" en Deck $normalized',
        targetId: normalized == 'A' ? 'dj_deck_a' : 'dj_deck_b',
        onUndo: () {
          final currentDeck = normalized == 'A' ? _vm.deckA : _vm.deckB;
          if (!prevWasPlaying && currentDeck.isPlaying) {
            _vm.pauseDeck(normalized);
          }
          _vm.loadTrackSimple(
            normalized,
            title: prevTitle,
            bpm: prevBpm,
            camelotKey: prevCamelotKey,
            artist: prevArtist,
          );
          if (prevPositionMs > 0) {
            _vm.seekDeck(normalized, prevPositionMs);
          }
          final restoredDeck = normalized == 'A' ? _vm.deckA : _vm.deckB;
          if (prevWasPlaying && !restoredDeck.isPlaying) {
            _vm.playDeck(normalized);
          }
        },
        onRedo: () async {
          await _loadPayloadIntoDeck(normalized, payload);
          if (shouldAutoPlay) {
            _vm.playDeck(normalized);
          }
        },
      ),
    );

    return StudioDropExecutionResult.ok(
      shouldAutoPlay
          ? 'Cargado y reproduciendo "${payload.title}" en Deck $normalized'
          : 'Cargado "${payload.title}" en Deck $normalized',
      undoLabel: 'Deshacer carga en Deck $normalized',
    );
  }

  /// Asigna un sample o clip a un pad Hot Cue (DND-US-4.2).
  Future<StudioDropExecutionResult> handleHotCuePadDrop(
    BuildContext context,
    String deckId,
    int slotIndex,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final undoStack = _tryReadUndoStack(context);
    final normalized = deckId.toUpperCase() == 'B' ? 'B' : 'A';
    final padType =
        DjSamplerPadType.values[slotIndex % DjSamplerPadType.values.length];
    final prevDeck = normalized == 'A' ? _vm.deckA : _vm.deckB;
    final hadHotCue =
        prevDeck.hotCues[slotIndex] != null ||
        prevDeck.hotCues[slotIndex + 1] != null;
    final prevLoopActive = prevDeck.isLoopActive;

    final samples = await _resolveSamplerPcm(payload, padType);
    _vm.triggerSamplerBuffer(samples, pad: padType);
    _vm.triggerHotCue(normalized, slotIndex);

    final enableLoop =
        modifier == StudioDropModifier.altSecondary ||
        action.actionId == 'assign_hot_cue_loop';
    if (enableLoop) {
      final refreshed = normalized == 'A' ? _vm.deckA : _vm.deckB;
      if (!refreshed.isLoopActive) {
        _vm.toggleLoop(normalized);
      }
    }

    undoStack?.record(
      StudioDropUndoEntry(
        id: 'dj_hot_cue_${normalized.toLowerCase()}_${slotIndex}_${++_undoSeq}',
        description:
            'Asignado "${payload.title}" a Hot Cue ${slotIndex + 1} (Deck $normalized)',
        targetId: 'dj_hot_cue_${normalized.toLowerCase()}_$slotIndex',
        onUndo: () {
          if (!hadHotCue) {
            _vm.clearHotCue(normalized, slotIndex);
          }
          final cur = normalized == 'A' ? _vm.deckA : _vm.deckB;
          if (cur.isLoopActive != prevLoopActive) {
            _vm.toggleLoop(normalized);
          }
        },
        onRedo: () {
          _vm.triggerSamplerBuffer(samples, pad: padType);
          _vm.triggerHotCue(normalized, slotIndex);
          if (enableLoop) {
            final cur = normalized == 'A' ? _vm.deckA : _vm.deckB;
            if (!cur.isLoopActive) {
              _vm.toggleLoop(normalized);
            }
          }
        },
      ),
    );

    return StudioDropExecutionResult.ok(
      'Asignado "${payload.title}" a Hot Cue ${slotIndex + 1} (Deck $normalized)',
      undoLabel: 'Deshacer Hot Cue ${slotIndex + 1}',
    );
  }

  /// Asigna y dispara un sample en uno de los 8 Sampler Pads (DND-US-4.2).
  Future<StudioDropExecutionResult> handleSamplerPadDrop(
    BuildContext context,
    DjSamplerPadType pad,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final samples = await _resolveSamplerPcm(payload, pad);
    _vm.triggerSamplerBuffer(samples, pad: pad);

    return StudioDropExecutionResult.ok(
      'Sample "${payload.title}" cargado en pad ${pad.label}',
    );
  }

  /// Enruta audio o inserta un procesador de rack en un canal del Patchbay CH A-D (DND-US-4.2).
  Future<StudioDropExecutionResult> handlePatchbayChannelDrop(
    BuildContext context,
    String channelId,
    String channelLabel,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final mappedDeckId = _deckIdForChannel(channelId);
    final routing = ctrl.patchbayBridge.routingService;

    if (payload.kind == StudioDragPayloadKind.rackTool) {
      final targetDeckId = mappedDeckId ?? 'A';
      final toolKey = (payload.toolId ?? payload.title).toLowerCase();
      final prevDelayActive =
          (targetDeckId == 'A' ? _vm.fxA : _vm.fxB).isDelayActive;
      final prevReverbSend =
          (targetDeckId == 'A' ? _vm.fxA : _vm.fxB).reverbSend;

      if (toolKey.contains('reverb')) {
        _vm.setDeckReverbSend(targetDeckId, 0.45);
      } else {
        if (!prevDelayActive) {
          _vm.toggleChannelDelay(targetDeckId);
        }
      }

      routing.publishChannelParameters(channelId, title: payload.title);

      final undoStack = _tryReadUndoStack(context);
      undoStack?.record(
        StudioDropUndoEntry(
          id: 'dj_patchbay_${channelId}_${++_undoSeq}',
          description: 'Insertado "${payload.title}" en $channelLabel',
          targetId: 'dj_patchbay_$channelId',
          onUndo: () {
            if (toolKey.contains('reverb')) {
              _vm.setDeckReverbSend(targetDeckId, prevReverbSend);
            } else {
              final curDelay =
                  (targetDeckId == 'A' ? _vm.fxA : _vm.fxB).isDelayActive;
              if (curDelay != prevDelayActive) {
                _vm.toggleChannelDelay(targetDeckId);
              }
            }
          },
          onRedo: () {
            if (toolKey.contains('reverb')) {
              _vm.setDeckReverbSend(targetDeckId, 0.45);
            } else {
              final curDelay =
                  (targetDeckId == 'A' ? _vm.fxA : _vm.fxB).isDelayActive;
              if (!curDelay) {
                _vm.toggleChannelDelay(targetDeckId);
              }
            }
          },
        ),
      );

      return StudioDropExecutionResult.ok(
        'Procesador "${payload.title}" insertado en $channelLabel',
        undoLabel: 'Deshacer insercion en $channelLabel',
      );
    }

    if (mappedDeckId != null) {
      await _loadPayloadIntoDeck(mappedDeckId, payload);
      if (modifier == StudioDropModifier.altSecondary) {
        _vm.playDeck(mappedDeckId);
      }
    }

    routing.publishChannelParameters(
      channelId,
      title: payload.title,
      bpm: payload.bpm ?? 124.0,
      key: payload.musicalKey ?? '8B',
    );

    return StudioDropExecutionResult.ok(
      'Enrutado "${payload.title}" a $channelLabel',
    );
  }

  /// Adaptador directo para [StudioChannelPatchbayBarWidget.onChannelDrop].
  Future<StudioDropExecutionResult> handlePatchbayBusDrop(
    BuildContext context,
    StudioChannelBus channel,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) {
    return handlePatchbayChannelDrop(
      context,
      channel.id,
      channel.name,
      payload,
      action,
      modifier,
    );
  }

  /// Carga una pista y dispara la separacion en Stems sobre el Deck objetivo (DND-US-4.2).
  Future<StudioDropExecutionResult> handleStemsSplitterDrop(
    BuildContext context,
    String deckId,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final undoStack = _tryReadUndoStack(context);
    final normalized = deckId.toUpperCase() == 'B' ? 'B' : 'A';
    final prevDeck = normalized == 'A' ? _vm.deckA : _vm.deckB;
    final prevTitle = prevDeck.trackTitle;
    final prevArtist = prevDeck.artist;
    final prevBpm = prevDeck.bpm;
    final prevCamelotKey = prevDeck.camelotKey;

    await _loadPayloadIntoDeck(normalized, payload);

    final isInstrumental =
        modifier == StudioDropModifier.altSecondary ||
        action.actionId == 'split_stems_instrumental';
    final targetPreset = isInstrumental ? 'instrumental' : 'all';
    _vm.applyStemPreset(normalized, targetPreset);

    undoStack?.record(
      StudioDropUndoEntry(
        id: 'dj_stems_${normalized.toLowerCase()}_${++_undoSeq}',
        description:
            'Stems aplicados para "${payload.title}" en Deck $normalized',
        targetId: 'dj_stems_splitter_${normalized.toLowerCase()}',
        onUndo: () {
          _vm.loadTrackSimple(
            normalized,
            title: prevTitle,
            bpm: prevBpm,
            camelotKey: prevCamelotKey,
            artist: prevArtist,
          );
          _vm.applyStemPreset(normalized, 'all');
        },
        onRedo: () async {
          await _loadPayloadIntoDeck(normalized, payload);
          _vm.applyStemPreset(normalized, targetPreset);
        },
      ),
    );

    return StudioDropExecutionResult.ok(
      isInstrumental
          ? 'Pista instrumental extraida para "${payload.title}" en Deck $normalized'
          : 'Stems separados para "${payload.title}" en Deck $normalized',
      undoLabel: 'Deshacer separacion Stems Deck $normalized',
    );
  }

  /// Cambia el blueprint de hardware o perfil `.djkeymap` en vivo sin
  /// interrumpir el estado `isPlaying` ni la posicion de los decks (DND-US-4.3).
  Future<StudioDropExecutionResult> handleBlueprintDrop(
    BuildContext context,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final undoStack = _tryReadUndoStack(context);
    final prevSkinId = _vm.activeSkin.id;
    final prevKeymap = _vm.keymapProfile;

    final applied = await _applyBlueprintOrKeymapPayload(payload);
    if (!applied.success) {
      return StudioDropExecutionResult.failure(applied.message);
    }

    final newSkinId = _vm.activeSkin.id;
    final newKeymap = _vm.keymapProfile;

    undoStack?.record(
      StudioDropUndoEntry(
        id: 'dj_blueprint_${++_undoSeq}',
        description: applied.message,
        targetId: 'dj_console_blueprint',
        onUndo: () {
          _vm.selectSkin(prevSkinId);
          _vm.setKeymapProfile(prevKeymap);
        },
        onRedo: () {
          _vm.selectSkin(newSkinId);
          _vm.setKeymapProfile(newKeymap);
        },
      ),
    );

    return StudioDropExecutionResult.ok(
      applied.message,
      undoLabel: 'Restaurar configuracion de consola',
    );
  }

  Future<void> _loadPayloadIntoDeck(
    String deckId,
    StudioDragPayload payload,
  ) async {
    switch (payload.kind) {
      case StudioDragPayloadKind.alexandriaSong:
        final rawQuery =
            (payload.metadata['presetId'] as String?) ??
            (payload.metadata['songId'] as String?) ??
            (payload.metadata['songQuery'] as String?) ??
            payload.id;
        final normalizedQuery = rawQuery.trim().toLowerCase();
        final titleQuery = payload.title.trim().toLowerCase();
        final curated = SongDecomposerService.getCuratedLibrary();
        SongPackage? matchedCurated;
        for (final song in curated) {
          final idLower = song.id.toLowerCase();
          final titleLower = song.title.toLowerCase();
          if (idLower == normalizedQuery ||
              titleLower == titleQuery ||
              (normalizedQuery.isNotEmpty &&
                  idLower.contains(normalizedQuery)) ||
              (titleQuery.isNotEmpty && titleLower.contains(titleQuery))) {
            matchedCurated = song;
            break;
          }
        }
        if (matchedCurated != null) {
          final samples = DjAudioProcessor().synthesizeSongPackageTrack(
            matchedCurated,
            deckId: deckId,
            durationMs: 16000,
          );
          await _vm.loadTrackWithBeatTrackingAsync(
            deckId,
            title: matchedCurated.title,
            artist: matchedCurated.composer,
            audioSamples: samples,
            explicitBpm: matchedCurated.defaultBpm.toDouble(),
          );
          return;
        }

        AlexandriaSongPreset? alexPreset;
        for (final p in AlexandriaLibraryCatalog.presets) {
          if (p.id.toLowerCase() == normalizedQuery ||
              p.title.toLowerCase() == titleQuery) {
            alexPreset = p;
            break;
          }
        }
        final targetTitle = alexPreset?.title ?? payload.title;
        final targetBpm = alexPreset?.bpm ?? payload.bpm ?? 124.0;
        final targetArtist =
            alexPreset?.genre ?? payload.subtitle ?? 'Alexandria';
        final samples = DjAudioProcessor().synthesizePresetTrack(
          targetTitle,
          bpm: targetBpm,
          deckId: deckId,
          durationMs: 16000,
        );
        await _vm.loadTrackWithBeatTrackingAsync(
          deckId,
          title: targetTitle,
          artist: targetArtist,
          audioSamples: samples,
          explicitBpm: targetBpm,
        );
        return;

      case StudioDragPayloadKind.scoreFile:
        SongPackage? songPackage =
            payload.metadata['songPackage'] is SongPackage
            ? payload.metadata['songPackage'] as SongPackage
            : null;
        if (songPackage == null) {
          final scoreId = (payload.metadata['scoreId'] as String?)
              ?.toLowerCase();
          final titleLower = payload.title.trim().toLowerCase();
          for (final song in SongDecomposerService.getCuratedLibrary()) {
            if ((scoreId != null && song.id.toLowerCase() == scoreId) ||
                song.title.toLowerCase() == titleLower) {
              songPackage = song;
              break;
            }
          }
        }
        if (songPackage != null) {
          final samples = DjAudioProcessor().synthesizeSongPackageTrack(
            songPackage,
            deckId: deckId,
            durationMs: 16000,
          );
          await _vm.loadTrackWithBeatTrackingAsync(
            deckId,
            title: songPackage.title,
            artist: songPackage.composer,
            audioSamples: samples,
            explicitBpm: songPackage.defaultBpm.toDouble(),
          );
          return;
        }
        final samples = DjAudioProcessor().synthesizePresetTrack(
          payload.title,
          bpm: payload.bpm ?? 120.0,
          deckId: deckId,
          durationMs: 8000,
        );
        await _vm.loadTrackWithBeatTrackingAsync(
          deckId,
          title: payload.title,
          artist: payload.subtitle ?? 'Partitura',
          audioSamples: samples,
          explicitBpm: payload.bpm,
        );
        return;

      case StudioDragPayloadKind.audioFile:
      case StudioDragPayloadKind.mediaClip:
        if (payload.hasBinaryContent || payload.hasFilePath) {
          Uint8List? resolvedBytes = payload.bytes;
          if ((resolvedBytes == null || resolvedBytes.isEmpty) &&
              payload.hasFilePath) {
            final path = payload.filePath!;
            try {
              final diskFile = File(path);
              if (await diskFile.exists()) {
                resolvedBytes = await diskFile.readAsBytes();
              }
            } catch (_) {}
          }
          await _vm.loadDeckTrack(
            deckId: deckId,
            filePath: payload.filePath,
            wavBytes: resolvedBytes,
            title: payload.title,
            artist: payload.subtitle,
            bpm: payload.bpm,
          );
          return;
        }
        final synthSamples = DjAudioProcessor().synthesizePresetTrack(
          payload.title,
          bpm: payload.bpm ?? 124.0,
          deckId: deckId,
          durationMs: 8000,
        );
        await _vm.loadTrackWithBeatTrackingAsync(
          deckId,
          title: payload.title,
          artist: payload.subtitle ?? 'Estudio',
          audioSamples: synthSamples,
          explicitBpm: payload.bpm,
        );
        return;

      default:
        return;
    }
  }

  Future<Float32List> _resolveSamplerPcm(
    StudioDragPayload payload,
    DjSamplerPadType fallbackPad,
  ) async {
    Uint8List? bytes = payload.bytes;
    if (bytes == null && payload.hasFilePath) {
      try {
        bytes = await _vm.fileSystemRepository.readFile(payload.filePath!);
      } catch (_) {}
    }
    if (bytes != null && bytes.isNotEmpty) {
      final decoded = CanonicalWavCodec.decodeMonoFloat32OrEmpty(bytes);
      if (decoded.isNotEmpty) {
        return decoded;
      }
    }
    return DjTransitionSfxSynthesizer.generatePadBuffer(
      fallbackPad,
      sampleRate: 44100,
    );
  }

  Future<({bool success, String message})> _applyBlueprintOrKeymapPayload(
    StudioDragPayload payload,
  ) async {
    final metaBlueprint = payload.metadata['blueprint'];
    if (metaBlueprint is DjConsoleBlueprintEntity) {
      DjHardwareCatalog.registerCustomSkin(metaBlueprint.toHardwareSkin());
      _vm.selectSkin(metaBlueprint.id);
      if (metaBlueprint.keyBindings.isNotEmpty) {
        _vm.setKeymapProfile(metaBlueprint.toKeymapProfile());
      }
      return (
        success: true,
        message: 'Blueprint "${metaBlueprint.name}" aplicado en vivo',
      );
    }

    final metaKeymap = payload.metadata['keymapProfile'];
    if (metaKeymap is DjKeymapProfileEntity) {
      _vm.setKeymapProfile(metaKeymap);
      return (
        success: true,
        message: 'Keymap "${metaKeymap.name}" aplicado en vivo',
      );
    }

    Uint8List? rawBytes = payload.bytes;
    if (rawBytes == null && payload.hasFilePath) {
      try {
        rawBytes = await _vm.fileSystemRepository.readFile(payload.filePath!);
      } catch (_) {}
    }

    if (rawBytes != null && rawBytes.isNotEmpty) {
      try {
        final decoded = json.decode(utf8.decode(rawBytes));
        if (decoded is! Map<String, dynamic>) {
          return (
            success: false,
            message: 'El archivo de consola no contiene un JSON valido.',
          );
        }

        final ext = payload.resolvedExtension;
        final isKeymapOnly =
            ext == 'djkeymap' ||
            (decoded.containsKey('keyBindings') &&
                !decoded.containsKey('zones') &&
                decoded['format'] != 'tunner.djconsole');

        if (isKeymapOnly) {
          final keymap = DjKeymapProfileEntity.fromJson(decoded);
          _vm.setKeymapProfile(keymap);
          return (
            success: true,
            message: 'Keymap "${keymap.name}" aplicado en vivo',
          );
        }

        final blueprint = DjConsoleBlueprintEntity.fromJson(decoded);
        DjHardwareCatalog.registerCustomSkin(blueprint.toHardwareSkin());
        _vm.selectSkin(blueprint.id);
        if (blueprint.keyBindings.isNotEmpty) {
          _vm.setKeymapProfile(blueprint.toKeymapProfile());
        }
        return (
          success: true,
          message: 'Blueprint "${blueprint.name}" aplicado en vivo',
        );
      } catch (_) {
        return (
          success: false,
          message: 'No se pudo decodificar "${payload.title}".',
        );
      }
    }

    final requestedKeymapId = payload.metadata['keymapId'] as String?;
    if (requestedKeymapId != null) {
      for (final profile in DjKeymapProfileEntity.factoryProfiles()) {
        if (profile.id == requestedKeymapId) {
          _vm.setKeymapProfile(profile);
          return (
            success: true,
            message: 'Keymap "${profile.name}" aplicado en vivo',
          );
        }
      }
    }

    final requestedSkinId =
        (payload.metadata['skinId'] as String?) ?? payload.toolId;
    if (requestedSkinId != null) {
      final matchesCatalog = DjHardwareCatalog.allSkins().any(
        (s) => s.id == requestedSkinId,
      );
      if (matchesCatalog) {
        _vm.selectSkin(requestedSkinId);
        return (
          success: true,
          message: 'Consola "${_vm.activeSkin.name}" aplicada en vivo',
        );
      }
    }

    return (
      success: false,
      message:
          'No se encontraron datos validos de blueprint o keymap en "${payload.title}".',
    );
  }

  static String? _deckIdForChannel(String channelId) {
    final normalized = channelId.trim().toLowerCase();
    if (normalized == 'canal_a' || normalized == 'a' || normalized == 'ch_a') {
      return 'A';
    }
    if (normalized == 'canal_b' || normalized == 'b' || normalized == 'ch_b') {
      return 'B';
    }
    return null;
  }

  static StudioDropUndoStack? _tryReadUndoStack(BuildContext context) {
    try {
      return Provider.of<StudioDropUndoStack>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }
}
