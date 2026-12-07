import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../../song_library/domain/song_decomposer_service.dart';
import '../../domain/dj_audio_processor.dart';
import '../../../../core/channels/presentation/studio_modular_plug_widget.dart';
import '../../domain/dj_action.dart';
import '../../domain/dj_deck_entity.dart';
import '../dj_track_loader_modal.dart';
import 'dj_hot_cue_pad_grid.dart';
import '../vector_jog_wheel.dart';
import 'dj_workstation_controller.dart';
import 'dj_workstation_quick_chips.dart';

class DjWorkstationDeckPanel {
  final DjWorkstationController ctrl;

  const DjWorkstationDeckPanel(this.ctrl);

  Widget buildDeckPanel(
    BuildContext context,
    DjDeckEntity deck,
    String deckId,
    Color accentColor,
    double rotationAngle,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final isCueActive =
        ctrl.viewModel.momentaryLitAction ==
        (deckId == 'A' ? DjAction.deckACue : DjAction.deckBCue);
    return StudioDropZoneOverlay(
      key: Key('dj_deck_${deckId.toLowerCase()}_drop_zone'),
      descriptor: ctrl.dropHandler.deckDescriptor(deckId),
      onDrop: (payload, action, modifier) => ctrl.dropHandler.handleDeckDrop(
        context,
        deckId,
        payload,
        action,
        modifier,
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.panelBackground,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: deck.isPlaying
                ? accentColor.withValues(alpha: 0.45)
                : Colors.white12,
            width: 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Fila Superior de Información de Pista y Carga
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: accentColor),
                  ),
                  child: Text(
                    'DECK $deckId',
                    style: TextStyle(
                      color: accentColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Plug Modular Interactivo de Entrada
                StudioModularPlugWidget(
                  plug: deckId == 'A'
                      ? ctrl.patchbayBridge.deckAPlug
                      : ctrl.patchbayBridge.deckBPlug,
                  routingService: ctrl.patchbayBridge.routingService,
                  showLabel: false,
                  size: 24.0,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        deck.trackTitle,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${deck.effectiveBpm.toStringAsFixed(1)} BPM • Pitch: ${deck.pitchPercentage >= 0 ? "+" : ""}${deck.pitchPercentage.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 10,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: () => ctrl.viewModel.syncBpm(deckId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: deck.isSyncActive
                        ? Colors.black
                        : accentColor,
                    backgroundColor: deck.isSyncActive
                        ? accentColor
                        : Colors.transparent,
                    side: BorderSide(color: accentColor),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                  ),
                  child: const Text(
                    'SYNC',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Fila de Carga de Pistas: Modal Completo + Carga Rápida de Géneros (Lightning)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const StudioIcon(
                      StudioIconId.fileMusicXmlMidi,
                      size: 14,
                      tintCustomAsset: true,
                    ),
                    label: const Text(
                      'CARGAR PISTA / STEM',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accentColor,
                      side: BorderSide(
                        color: accentColor.withValues(alpha: 0.4),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () => DjTrackLoaderModal.show(
                      context,
                      deckId: deckId,
                      viewModel: ctrl.viewModel,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<DjStudioPresetTrack>(
                  key: Key('quick_genre_selector_$deckId'),
                  tooltip: 'Carga Rápida de Géneros de Estudio',
                  icon: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.5),
                      ),
                    ),
                    child: StudioIcon(
                      StudioIconId.uiAutomations,
                      size: 14,
                      color: accentColor,
                      tintCustomAsset: true,
                    ),
                  ),
                  padding: EdgeInsets.zero,
                  color: tokens.elevatedSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  onSelected: (track) {
                    final samples = DjAudioProcessor().generateDemoGroove(
                      bpm: track.bpm,
                      frequencyHz: deckId == 'A' ? 55.0 : 65.0,
                      durationMs: 8000,
                    );
                    ctrl.viewModel.loadTrackWithBeatTracking(
                      deckId,
                      title: track.title,
                      artist: track.artist,
                      audioSamples: samples,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Pista rápida en Deck $deckId: "${track.title}" (${track.bpm} BPM)',
                        ),
                        backgroundColor: tokens.accentSuccess,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                  itemBuilder: (ctx) =>
                      DjTrackLoaderModal.studioLibrary.map((track) {
                        return PopupMenuItem<DjStudioPresetTrack>(
                          value: track,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                track.title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${track.bpm} BPM • ${track.genre}',
                                style: TextStyle(
                                  color: accentColor,
                                  fontSize: 9.5,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Chips rápidos de un solo toque para carga instantánea de repertorio curado
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  DjQuickLoadChip(
                    label: 'Elisa 126',
                    color: accentColor,
                    onTap: () {
                      final curated = SongDecomposerService.getCuratedLibrary();
                      final furElise = curated.firstWhere(
                        (s) =>
                            s.id == 'beethoven_fur_elise' ||
                            s.title.toLowerCase().contains('elisa'),
                        orElse: () => curated.first,
                      );
                      final samples = DjAudioProcessor()
                          .synthesizeSongPackageTrack(
                            furElise,
                            deckId: deckId,
                            durationMs: 16000,
                          );
                      ctrl.viewModel.loadTrackWithBeatTracking(
                        deckId,
                        title: furElise.title,
                        artist: furElise.composer,
                        audioSamples: samples,
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Para Elisa cargada en Deck $deckId (126 BPM)',
                          ),
                          backgroundColor: tokens.accentSuccess,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 4),
                  DjQuickLoadChip(
                    label: 'Canon 68',
                    color: accentColor,
                    onTap: () {
                      final curated = SongDecomposerService.getCuratedLibrary();
                      final canon = curated.firstWhere(
                        (s) =>
                            s.id == 'pachelbel_canon' ||
                            s.title.toLowerCase().contains('canon'),
                        orElse: () => curated.first,
                      );
                      final samples = DjAudioProcessor()
                          .synthesizeSongPackageTrack(
                            canon,
                            deckId: deckId,
                            durationMs: 16000,
                          );
                      ctrl.viewModel.loadTrackWithBeatTracking(
                        deckId,
                        title: canon.title,
                        artist: canon.composer,
                        audioSamples: samples,
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Canon en Re cargado en Deck $deckId (68 BPM)',
                          ),
                          backgroundColor: tokens.accentSuccess,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 4),
                  DjQuickLoadChip(
                    label: 'House 124',
                    color: accentColor,
                    onTap: () {
                      final samples = DjAudioProcessor().synthesizePresetTrack(
                        'Deep Horizon House & Groove',
                        bpm: 124.0,
                        deckId: deckId,
                        durationMs: 16000,
                      );
                      ctrl.viewModel.loadTrackWithBeatTracking(
                        deckId,
                        title: 'Deep Horizon House & Groove',
                        artist: 'Klub Monolith',
                        audioSamples: samples,
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Deep House cargado en Deck $deckId (124 BPM)',
                          ),
                          backgroundColor: tokens.accentSuccess,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 4),
                  DjQuickLoadChip(
                    label: 'Cyber 128',
                    color: accentColor,
                    onTap: () {
                      final samples = DjAudioProcessor().synthesizePresetTrack(
                        'Midnight Cyber Synthwave',
                        bpm: 128.0,
                        deckId: deckId,
                        durationMs: 16000,
                      );
                      ctrl.viewModel.loadTrackWithBeatTracking(
                        deckId,
                        title: 'Midnight Cyber Synthwave',
                        artist: 'Tunner Studio',
                        audioSamples: samples,
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Cyber Synthwave cargado en Deck $deckId (128 BPM)',
                          ),
                          backgroundColor: tokens.accentSuccess,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Jog Wheel Vectorial con Física de Scratch y Scroll de Rueda
            Center(
              child: VectorJogWheel(
                deckLabel: deckId,
                accentColor: accentColor,
                isPlaying: deck.isPlaying,
                rotationAngle: rotationAngle,
                onScratch: (delta) => ctrl.viewModel.scratchDeck(deckId, delta),
                onTap: () => ctrl.viewModel.togglePlay(deckId),
              ),
            ),
            const SizedBox(height: 8),

            // Barra Rápida de Rebobinado y Salto de Compás (Quick Scrub & Rewind)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white12),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    DjQuickScrubChip(
                      label: '-10s',
                      studioIconId: StudioIconId.transportRewind,
                      tooltip: 'Rebobinar 10 segundos',
                      onTap: () => ctrl.viewModel.rewindDeck(
                        deckId,
                        milliseconds: 10000,
                      ),
                    ),
                    const SizedBox(width: 4),
                    DjQuickScrubChip(
                      label: '-5s',
                      studioIconId: StudioIconId.transportRewind,
                      tooltip: 'Rebobinar 5 segundos',
                      onTap: () =>
                          ctrl.viewModel.rewindDeck(deckId, milliseconds: 5000),
                    ),
                    const SizedBox(width: 4),
                    DjQuickScrubChip(
                      label: '0:00',
                      studioIconId: StudioIconId.transportRewind,
                      tooltip: 'Ir al inicio absoluto',
                      color: tokens.accentWarning,
                      onTap: () => ctrl.viewModel.jumpToStart(deckId),
                    ),
                    const SizedBox(width: 4),
                    DjQuickScrubChip(
                      label: '+5s',
                      studioIconId: StudioIconId.transportForward,
                      tooltip: 'Avanzar 5 segundos',
                      onTap: () => ctrl.viewModel.fastForwardDeck(
                        deckId,
                        milliseconds: 5000,
                      ),
                    ),
                    const SizedBox(width: 4),
                    DjQuickScrubChip(
                      label: '+10s',
                      studioIconId: StudioIconId.transportForward,
                      tooltip: 'Avanzar 10 segundos',
                      onTap: () => ctrl.viewModel.fastForwardDeck(
                        deckId,
                        milliseconds: 10000,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Control Rápido de Volumen de Deck con Pulsadores e Indicador
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => ctrl.viewModel.adjustDeckVolume(deckId, -0.05),
                    borderRadius: BorderRadius.circular(3),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: StudioIcon(
                        StudioIconId.audioVolumeOn,
                        size: 16,
                        color: tokens.textSecondary,
                        tintCustomAsset: true,
                      ),
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        activeTrackColor: accentColor,
                        inactiveTrackColor: Colors.white12,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        thumbColor: accentColor,
                      ),
                      child: Slider(
                        value: deck.volume.clamp(0.0, 1.0),
                        min: 0.0,
                        max: 1.0,
                        onChanged: (val) =>
                            ctrl.viewModel.setDeckVolume(deckId, val),
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => ctrl.viewModel.adjustDeckVolume(deckId, 0.05),
                    borderRadius: BorderRadius.circular(3),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: StudioIcon(
                        StudioIconId.audioVolumeOn,
                        size: 16,
                        color: tokens.textSecondary,
                        tintCustomAsset: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => ctrl.viewModel.setDeckVolume(
                      deckId,
                      deck.volume > 0.01 ? 0.0 : 1.0,
                    ),
                    borderRadius: BorderRadius.circular(3),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        '${(deck.volume * 100).toInt()}%',
                        style: TextStyle(
                          color: deck.volume > 0.01
                              ? accentColor
                              : tokens.accentDanger,
                          fontSize: 10,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Fader de Pitch (Control de BPM fino)
            Row(
              children: [
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiAddRemove,
                    size: 14,
                    color: tokens.textSecondary,
                    tintCustomAsset: true,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => ctrl.viewModel.adjustPitch(deckId, -0.005),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      activeTrackColor: accentColor,
                      inactiveTrackColor: Colors.white12,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      thumbColor: accentColor,
                    ),
                    child: Slider(
                      value: deck.pitchMultiplier.clamp(0.92, 1.08),
                      min: 0.92,
                      max: 1.08,
                      onChanged: (val) => ctrl.viewModel.adjustPitch(
                        deckId,
                        val - deck.pitchMultiplier,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiAddRemove,
                    size: 14,
                    color: tokens.textSecondary,
                    tintCustomAsset: true,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => ctrl.viewModel.adjustPitch(deckId, 0.005),
                ),
                TextButton(
                  onPressed: () => ctrl.viewModel.resetPitch(deckId),
                  child: const Text(
                    'RESET',
                    style: TextStyle(color: Colors.white38, fontSize: 9),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Botones de Transporte Táctiles de Alta Respuesta (CUE y PLAY/PAUSE)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => ctrl.viewModel.triggerCue(deckId),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isCueActive
                          ? tokens.accentWarning
                          : tokens.accentWarning.withValues(alpha: 0.45),
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: isCueActive
                            ? tokens.accentWarning
                            : tokens.accentWarning,
                        width: isCueActive ? 2.0 : 1.0,
                      ),
                      shadowColor: isCueActive
                          ? tokens.accentWarning
                          : Colors.transparent,
                      elevation: isCueActive ? 6.0 : 1.0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'CUE',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: () => ctrl.viewModel.togglePlay(deckId),
                    icon: StudioIcon(
                      deck.isPlaying
                          ? StudioIconId.transportPause
                          : StudioIconId.transportPlay,
                      size: 18,
                      color: deck.isPlaying ? Colors.white : Colors.black,
                      tintCustomAsset: true,
                    ),
                    label: Text(
                      deck.isPlaying ? 'PAUSE' : 'PLAY',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 1.0,
                        color: deck.isPlaying ? Colors.white : Colors.black,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: deck.isPlaying
                          ? tokens.accentSuccess
                          : accentColor,
                      foregroundColor: deck.isPlaying
                          ? Colors.white
                          : Colors.black,
                      side: BorderSide(
                        color: deck.isPlaying
                            ? tokens.accentSuccess
                            : Colors.transparent,
                        width: deck.isPlaying ? 2.0 : 0.0,
                      ),
                      shadowColor: deck.isPlaying
                          ? tokens.accentSuccess
                          : Colors.transparent,
                      elevation: deck.isPlaying ? 6.0 : 2.0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 4 Hot Cues
            const Text(
              'HOT CUES',
              style: TextStyle(
                color: Colors.white38,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 4),
            DjHotCuePadGrid(
              deckId: deckId,
              deck: deck,
              accentColor: accentColor,
              momentaryLitAction: ctrl.viewModel.momentaryLitAction,
              onTriggerHotCue: (idx) =>
                  ctrl.viewModel.triggerHotCue(deckId, idx),
              onClearHotCue: (idx) => ctrl.viewModel.clearHotCue(deckId, idx),
              onDropOnPad: (idx, payload, action, modifier) =>
                  ctrl.dropHandler.handleHotCuePadDrop(
                    context,
                    deckId,
                    idx,
                    payload,
                    action,
                    modifier,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
