import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';

/// Estado sincronizado resultante de soltar una obra, partitura o backing track
/// sobre cualquiera de los 10 Estudios Simulables GarageBand.
class EnsembleStudioDropState {
  final String studioId;
  final String title;
  final bool isBackingTrack;
  final double bpm;
  final String meter;
  final String? musicalKey;
  final List<String> chords;
  final String? backingTrackPath;

  const EnsembleStudioDropState({
    required this.studioId,
    required this.title,
    required this.isBackingTrack,
    required this.bpm,
    required this.meter,
    this.musicalKey,
    this.chords = const <String>[],
    this.backingTrackPath,
  });
}

/// Utilidades compartidas de Drag & Drop para los 10 Estudios Simulables GarageBand
/// (`guitar`, `piano`, `bass`, `drums`, `strings`, `brass`, `woodwinds`, `synth_pad`,
/// `world_plucked`, `latin_percussion`).
abstract final class EnsembleStudioDropHelper {
  static const Set<StudioDragPayloadKind> acceptedKinds =
      <StudioDragPayloadKind>{
        StudioDragPayloadKind.scoreFile,
        StudioDragPayloadKind.alexandriaSong,
        StudioDragPayloadKind.audioFile,
        StudioDragPayloadKind.mediaClip,
        StudioDragPayloadKind.projectBundle,
      };

  static String targetIdFor(String studioId) => 'ensemble_studio_$studioId';

  static StudioDropTargetDescriptor descriptorFor({
    required String studioId,
    required String studioLabel,
  }) {
    return StudioDropTargetDescriptor(
      targetId: targetIdFor(studioId),
      zone: StudioDropTargetZone.ensembleStudio,
      label: studioLabel,
      acceptedKinds: acceptedKinds,
      metadata: <String, Object?>{'studioId': studioId},
    );
  }

  static EnsembleStudioDropState parsePayload({
    required String studioId,
    required StudioDragPayload payload,
    double fallbackBpm = 110.0,
    String fallbackMeter = '4/4',
  }) {
    final isBackingTrack =
        payload.kind == StudioDragPayloadKind.audioFile ||
        payload.kind == StudioDragPayloadKind.mediaClip;

    final rawMetaBpm = payload.metadata['bpm'];
    final resolvedBpm =
        payload.bpm ??
        (rawMetaBpm is num ? rawMetaBpm.toDouble() : fallbackBpm);
    final clampedBpm = resolvedBpm.clamp(40.0, 240.0).toDouble();

    final rawMeter =
        payload.metadata['meter'] ?? payload.metadata['timeSignature'];
    final meter = (rawMeter is String && rawMeter.trim().isNotEmpty)
        ? rawMeter.trim()
        : fallbackMeter;

    final chords = _extractChords(payload);

    return EnsembleStudioDropState(
      studioId: studioId,
      title: payload.title,
      isBackingTrack: isBackingTrack,
      bpm: clampedBpm,
      meter: meter,
      musicalKey: payload.musicalKey,
      chords: chords,
      backingTrackPath: isBackingTrack ? payload.filePath : null,
    );
  }

  static StudioDropExecutionResult buildExecutionResult({
    required String studioLabel,
    required EnsembleStudioDropState state,
    required StudioDropAction action,
  }) {
    final bpmLabel = '${state.bpm.round()} BPM';
    if (state.isBackingTrack) {
      return StudioDropExecutionResult.ok(
        'Backing track "${state.title}" sincronizado en $studioLabel ($bpmLabel · ${state.meter}).',
        undoLabel: 'Quitar backing track',
      );
    }
    final verb = action.actionId == 'append_ensemble_part'
        ? 'añadida como voz'
        : 'cargada';
    return StudioDropExecutionResult.ok(
      'Obra "${state.title}" $verb en $studioLabel ($bpmLabel · ${state.meter}).',
      undoLabel: 'Deshacer carga en estudio',
    );
  }

  static List<String> _extractChords(StudioDragPayload payload) {
    final raw = payload.metadata['chords'] ?? payload.metadata['progression'];
    if (raw is List) {
      final parsed = raw
          .whereType<String>()
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList(growable: false);
      if (parsed.isNotEmpty) return parsed;
    }

    final key = (payload.musicalKey ?? '').trim().toUpperCase();
    if (key.isEmpty) return const <String>['C', 'G', 'Am', 'F'];

    final isMinor =
        key.contains('MINOR') ||
        key.contains('MENOR') ||
        (key.endsWith('M') && !key.endsWith('MAJ'));

    const majorProgressions = <String, List<String>>{
      'C': <String>['C', 'G', 'Am', 'F'],
      'G': <String>['G', 'D', 'Em', 'C'],
      'D': <String>['D', 'A', 'Bm', 'G'],
      'A': <String>['A', 'E', 'F#m', 'D'],
      'E': <String>['E', 'B', 'C#m', 'A'],
      'F': <String>['F', 'C', 'Dm', 'Bb'],
    };
    const minorProgressions = <String, List<String>>{
      'A': <String>['Am', 'F', 'C', 'G'],
      'E': <String>['Em', 'C', 'G', 'D'],
      'D': <String>['Dm', 'Bb', 'F', 'C'],
      'C': <String>['Cm', 'Ab', 'Eb', 'G'],
      'G': <String>['Gm', 'Eb', 'Bb', 'F'],
    };

    final letter = key[0];
    if (isMinor) {
      return minorProgressions[letter] ?? const <String>['Am', 'F', 'C', 'G'];
    }
    return majorProgressions[letter] ?? const <String>['C', 'G', 'Am', 'F'];
  }
}

/// Banner compacto basado exclusivamente en [StudioDesignTokens] que muestra
/// la obra o backing track sincronizado en un Estudio Simulable GarageBand.
class EnsembleStudioDropBanner extends StatelessWidget {
  final EnsembleStudioDropState state;

  const EnsembleStudioDropBanner({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final accent = state.isBackingTrack
        ? tokens.accentSecondary
        : tokens.accentPrimary;
    final prefix = state.isBackingTrack ? 'Backing Track' : 'Obra';
    final keyPart = state.musicalKey != null ? ' · ${state.musicalKey}' : '';

    return Container(
      key: Key('ensemble_drop_banner_${state.studioId}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          StudioIcon(
            state.isBackingTrack
                ? StudioIconId.audioVolumeOn
                : StudioIconId.moduleScoreSheet,
            size: 14,
            color: accent,
            tintCustomAsset: true,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$prefix: ${state.title} · ${state.bpm.round()} BPM · ${state.meter}$keyPart',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
