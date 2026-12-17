import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import 'media_vault_viewmodel.dart';
import 'media_vault_clip_waveform_painter.dart';
import 'media_vault_clip_menu.dart';
import 'timeline_arrangement_painter.dart';

class MediaVaultTimelinePanel extends StatelessWidget {
  final MediaVaultViewModel viewModel;
  final TimelineProjectEntity timeline;
  final StudioDesignTokens tokens;

  const MediaVaultTimelinePanel({
    super.key,
    required this.viewModel,
    required this.timeline,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final timeline = this.timeline;
    final tokens = this.tokens;
    final timelineWidth =
        ((timeline.totalDurationMs > 16000 ? timeline.totalDurationMs : 16000) /
            1000.0) *
        vm.pixelsPerSecond;

    return Column(
      children: <Widget>[
        Expanded(
          child: StudioPanel(
            title: 'Secuenciador Multi-Pista (Drag & Drop)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildTimelineScrubRuler(vm, timeline, tokens),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: timelineWidth < 680 ? 680 : timelineWidth + 160,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          RepaintBoundary(
                            child: CustomPaint(
                              painter: TimelineArrangementPainter(
                                masterBpm: timeline.masterBpm,
                                pixelsPerSecond: vm.pixelsPerSecond,
                                snapToBeatgrid: timeline.snapToBeatgrid,
                                meterNumerator: timeline.meterNumerator,
                                meterDenominator: timeline.meterDenominator,
                                tokens: tokens,
                              ),
                            ),
                          ),
                          ListView.separated(
                            padding: const EdgeInsets.all(8),
                            itemCount: timeline.tracks.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final track = timeline.tracks[index];
                              return _buildTimelineTrackLane(vm, track, tokens);
                            },
                          ),
                          IgnorePointer(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: TimelinePlayheadPainter(
                                  playhead: vm.playheadMsNotifier,
                                  pixelsPerSecond: vm.pixelsPerSecond,
                                  color: tokens.accentPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        _buildSynergyDropBar(vm, tokens),
      ],
    );
  }

  static const int defaultEmptyRulerDurationMs = 30000;
  static const int maxTimelineSeekMs = 600000;

  /// Derives the ruler duration from [timeline.totalDurationMs] (falling back
  /// to 30 s when empty) so ruler gestures and playhead share the project scale.
  static int resolveRulerDurationMs(TimelineProjectEntity timeline) =>
      timeline.totalDurationMs <= 0
      ? defaultEmptyRulerDurationMs
      : timeline.totalDurationMs.clamp(1, maxTimelineSeekMs);

  /// Computes evenly-spaced second tick labels for [rulerDurationMs].
  static List<int> buildRulerSecondMarks(int rulerDurationMs) {
    final totalSec = (rulerDurationMs / 1000).ceil();
    if (totalSec <= 0) return const <int>[0];
    if (totalSec <= 6) {
      return List<int>.generate(totalSec + 1, (i) => i, growable: false);
    }
    const steps = <int>[1, 2, 5, 10, 15, 20, 30, 60, 120];
    final step = steps.firstWhere(
      (s) => (totalSec / s).ceil() <= 6,
      orElse: () => 120,
    );
    return <int>[for (var s = 0; s < totalSec; s += step) s, totalSec];
  }

  void _seekFromRulerDx(
    MediaVaultViewModel vm,
    double dx,
    double width,
    int rulerDurationMs,
  ) {
    if (width <= 0 || rulerDurationMs <= 0) return;
    vm.seekPlayheadMs(((dx / width).clamp(0.0, 1.0) * rulerDurationMs).round());
  }

  Widget _buildTimelineScrubRuler(
    MediaVaultViewModel vm,
    TimelineProjectEntity timeline,
    StudioDesignTokens tokens,
  ) {
    final rulerDurationMs = resolveRulerDurationMs(timeline);
    final secondMarks = buildRulerSecondMarks(rulerDurationMs);

    return ValueListenableBuilder<int>(
      valueListenable: vm.playheadMsNotifier,
      builder: (context, playheadMs, child) {
        return SizedBox(
          height: 24,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final ratio = (playheadMs / rulerDurationMs).clamp(0.0, 1.0);
              final playheadX = width * ratio;
              final needleLeft = (playheadX - 1.0).clamp(
                0.0,
                width > 2.0 ? width - 2.0 : 0.0,
              );

              return GestureDetector(
                key: const Key('vault_timeline_scrub_ruler'),
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) => _seekFromRulerDx(
                  vm,
                  details.localPosition.dx,
                  width,
                  rulerDurationMs,
                ),
                onHorizontalDragUpdate: (details) => _seekFromRulerDx(
                  vm,
                  details.localPosition.dx,
                  width,
                  rulerDurationMs,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.panelHeaderBackground,
                    border: Border(
                      bottom: BorderSide(
                        color: tokens.borderHairline,
                        width: tokens.borderWidth,
                      ),
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      if (playheadX > 0)
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: playheadX,
                          child: ColoredBox(
                            color: tokens.accentPrimary.withValues(alpha: 0.14),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: secondMarks
                              .map(
                                (sec) => Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: <Widget>[
                                    Text(
                                      '${sec}s',
                                      style: TextStyle(
                                        color: tokens.textMuted,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 4,
                                      color: tokens.borderHairline,
                                    ),
                                  ],
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                      Positioned(
                        left: needleLeft,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          key: const Key('vault_timeline_scrub_playhead'),
                          width: 2,
                          color: tokens.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<StudioDropExecutionResult> _handleStudioPayloadTrackDrop({
    required MediaVaultViewModel vm,
    required TimelineTrackEntity track,
    required StudioDragPayload payload,
    required StudioDropAction action,
  }) async {
    final items = payload.isBatch
        ? payload.batchItems
        : <StudioDragPayload>[payload];
    if (items.isEmpty) {
      return const StudioDropExecutionResult.failure(
        'No hay elementos válidos para insertar en la pista.',
      );
    }

    int? nextDropMs;
    if (action.actionId == 'append_timeline_clip' ||
        action.actionId == 'batch_append_timeline_clip') {
      nextDropMs = track.clips.isEmpty
          ? 0
          : track.clips.map((c) => c.endMs).reduce((a, b) => a > b ? a : b);
    }

    var insertedCount = 0;
    for (final item in items) {
      final asset = _resolveOrCreateAsset(vm, item);
      vm.dropAssetOnTrack(
        asset: asset,
        trackId: track.trackId,
        dropMs: nextDropMs,
      );
      if (nextDropMs != null) {
        nextDropMs += asset.durationMs;
      }
      insertedCount++;
    }

    return StudioDropExecutionResult.ok(
      insertedCount == 1
          ? 'Clip "${items.first.title}" insertado en ${track.name}'
          : '$insertedCount clips insertados en ${track.name}',
    );
  }

  MediaAssetEntity _resolveOrCreateAsset(
    MediaVaultViewModel vm,
    StudioDragPayload item,
  ) {
    final lookupId = (item.metadata['assetId'] as String?) ?? item.id;
    for (final existing in vm.allAssets) {
      if (existing.id == lookupId) {
        return existing;
      }
    }

    final ext = item.resolvedExtension ?? 'wav';
    final durationRaw = item.metadata['durationMs'];
    final durationMs = durationRaw is num && durationRaw > 0
        ? durationRaw.round()
        : 4000;
    final sampleRateRaw = item.metadata['sampleRate'];
    final sampleRate = sampleRateRaw is num && sampleRateRaw > 0
        ? sampleRateRaw.round()
        : 44100;
    final fileName = item.filePath != null
        ? item.filePath!.replaceAll('\\', '/').split('/').last
        : '${item.id}.$ext';

    final created = MediaAssetEntity(
      id: lookupId,
      title: item.title,
      fileName: fileName,
      extensionName: ext,
      kind: MediaAssetKind.audioTrack,
      durationMs: durationMs,
      bpm: item.bpm ?? vm.timeline.masterBpm,
      camelotKey: item.musicalKey ?? '8A',
      sampleRate: sampleRate,
      createdAt: DateTime.now(),
      rawBytes: item.bytes,
    );
    vm.registerAsset(created);
    return created;
  }

  Widget _buildTimelineTrackLane(
    MediaVaultViewModel vm,
    TimelineTrackEntity track,
    StudioDesignTokens tokens,
  ) {
    return StudioDropZoneOverlay(
      descriptor: StudioDropTargetDescriptor(
        targetId: 'media_vault_timeline_${track.trackId}',
        zone: StudioDropTargetZone.mediaVaultTimeline,
        label: 'Pista ${track.name}',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.audioFile,
          StudioDragPayloadKind.mediaClip,
        },
        supportsBatch: true,
      ),
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      onDrop: (payload, action, modifier) => _handleStudioPayloadTrackDrop(
        vm: vm,
        track: track,
        payload: payload,
        action: action,
      ),
      child: Builder(
        builder: (laneContext) => DragTarget<MediaAssetEntity>(
          key: Key('timeline_drop_lane_${track.trackId}'),
          onAcceptWithDetails: (details) {
            int? dropMs;
            final box = laneContext.findRenderObject() as RenderBox?;
            if (box != null) {
              final local = box.globalToLocal(details.offset);
              final trackDx = (local.dx - 155.0) < 0.0
                  ? 0.0
                  : (local.dx - 155.0);
              dropMs = ((trackDx / vm.pixelsPerSecond) * 1000.0).round();
            }
            vm.dropAssetOnTrack(
              asset: details.data,
              trackId: track.trackId,
              dropMs: dropMs,
            );
          },
          builder: (context, candidateData, rejectedData) {
            final isHovered = candidateData.isNotEmpty;
            return Container(
              height: vm.trackHeight,
              decoration: BoxDecoration(
                color: isHovered
                    ? tokens.accentPrimary.withValues(alpha: 0.18)
                    : tokens.panelBackground.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                border: Border.all(
                  color: isHovered ? tokens.borderFocus : tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 155,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.panelHeaderBackground,
                      border: Border(
                        right: BorderSide(
                          color: tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          track.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: <Widget>[
                            _buildLaneToggleButton(
                              label: 'M',
                              active: track.isMuted,
                              activeColor: tokens.accentDanger,
                              tokens: tokens,
                              onTap: () => vm.toggleTrackMute(track.trackId),
                            ),
                            const SizedBox(width: 5),
                            _buildLaneToggleButton(
                              label: 'S',
                              active: track.isSolo,
                              activeColor: tokens.accentWarning,
                              tokens: tokens,
                              onTap: () => vm.toggleTrackSolo(track.trackId),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: track.clips.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'Arrastra musica, stems o partituras aqui',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          )
                        : Stack(
                            children: track.clips
                                .map((clip) {
                                  final leftPx =
                                      (clip.startMs / 1000.0) *
                                      vm.pixelsPerSecond;
                                  final widthPx =
                                      ((clip.durationMs / 1000.0) *
                                              vm.pixelsPerSecond)
                                          .clamp(92.0, 600.0);
                                  final asset = vm.allAssets
                                      .cast<MediaAssetEntity?>()
                                      .firstWhere(
                                        (a) => a?.id == clip.assetId,
                                        orElse: () => null,
                                      );
                                  var dragDeltaPx = 0.0;
                                  return Positioned(
                                    left: leftPx,
                                    top: 6,
                                    bottom: 6,
                                    width: widthPx,
                                    child: StatefulBuilder(
                                      builder: (context, setClipState) => GestureDetector(
                                        onHorizontalDragUpdate: (details) {
                                          setClipState(() {
                                            dragDeltaPx += details.delta.dx;
                                          });
                                        },
                                        onHorizontalDragEnd: (_) {
                                          final deltaMs =
                                              ((dragDeltaPx /
                                                          vm.pixelsPerSecond) *
                                                      1000.0)
                                                  .round();
                                          final newStartMs =
                                              (clip.startMs + deltaMs).clamp(
                                                0,
                                                600000,
                                              );
                                          setClipState(() {
                                            dragDeltaPx = 0.0;
                                          });
                                          vm.moveClip(
                                            trackId: track.trackId,
                                            clipId: clip.clipId,
                                            newStartMs: newStartMs,
                                          );
                                        },
                                        child: Transform.translate(
                                          offset: Offset(dragDeltaPx, 0),
                                          child: Container(
                                            key: Key(
                                              'timeline_clip_${clip.clipId}',
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.accentPrimary
                                                  .withValues(alpha: 0.85),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    tokens.radiusSmall,
                                                  ),
                                              border: Border.all(
                                                color: tokens.borderFocus,
                                              ),
                                            ),
                                            child: Stack(
                                              children: <Widget>[
                                                if (asset != null &&
                                                    asset
                                                        .waveformPeaks
                                                        .isNotEmpty)
                                                  Positioned.fill(
                                                    child: RepaintBoundary(
                                                      child: CustomPaint(
                                                        painter:
                                                            ClipWaveformPainter(
                                                              peaks: asset
                                                                  .waveformPeaks,
                                                              color: tokens
                                                                  .textOnAccent
                                                                  .withValues(
                                                                    alpha: 0.28,
                                                                  ),
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                Center(
                                                  child: Row(
                                                    children: <Widget>[
                                                      Expanded(
                                                        child: Text(
                                                          clip.label,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color: tokens
                                                                .textOnAccent,
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ),
                                                      MediaVaultClipMenu.forTimeline(
                                                        clip: clip,
                                                        trackId: track.trackId,
                                                        viewModel: vm,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                })
                                .toList(growable: false),
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLaneToggleButton({
    required String label,
    required bool active,
    required Color activeColor,
    required StudioDesignTokens tokens,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: active ? activeColor : tokens.inputSurface,
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: active ? activeColor : tokens.borderHairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? tokens.textOnAccent : tokens.textSecondary,
            fontWeight: FontWeight.w700,
            fontSize: 10.5,
          ),
        ),
      ),
    );
  }

  Widget _buildSynergyDropBar(
    MediaVaultViewModel vm,
    StudioDesignTokens tokens,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(tokens.radiusSmall),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            Text(
              'DESTINOS DE SINCRONIZACION (DRAG & DROP):',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(width: 10),
            ...MediaSynergyTarget.values.map(
              (target) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: DragTarget<MediaAssetEntity>(
                  key: Key('synergy_drop_target_${target.name}'),
                  onAcceptWithDetails: (details) =>
                      vm.dispatchAssetToTool(details.data, target),
                  builder: (context, candidates, _) {
                    final active = candidates.isNotEmpty;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? tokens.accentPrimary
                            : tokens.elevatedSurface,
                        borderRadius: BorderRadius.circular(tokens.radiusSmall),
                        border: Border.all(
                          color: active
                              ? tokens.borderFocus
                              : tokens.borderHairline,
                        ),
                      ),
                      child: Text(
                        target.displayName,
                        style: TextStyle(
                          color: active
                              ? tokens.textOnAccent
                              : tokens.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
