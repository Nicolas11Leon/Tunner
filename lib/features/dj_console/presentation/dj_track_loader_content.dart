import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../domain/dj_track_synthesizer.dart';
import 'dj_console_view_model.dart';

class DjStudioPresetTrack {
  final String title;
  final String artist;
  final double bpm;
  final String camelotKey;
  final String genre;
  final String stemsDescription;

  const DjStudioPresetTrack({
    required this.title,
    required this.artist,
    required this.bpm,
    required this.camelotKey,
    required this.genre,
    required this.stemsDescription,
  });
}

class DjTrackLoaderContent extends StatefulWidget {
  final String deckId;
  final List<DjStudioPresetTrack> studioLibrary;
  final List<SongPackage> curatedLibrary;
  final TabController tabController;
  final TextEditingController pathController;
  final DjConsoleViewModel viewModel;
  final ValueChanged<DjStudioPresetTrack> onLoadPreset;
  final Future<bool> Function(DjStudioPresetTrack) onPreviewPreset;
  final ValueChanged<SongPackage> onLoadCuratedSong;
  final Future<bool> Function(SongPackage) onPreviewCuratedSong;
  final VoidCallback onStopPreview;
  final VoidCallback onImportLocalFile;
  final VoidCallback onLoadManualPath;
  final String? loadErrorMessage;
  final VoidCallback? onRetryLoad;

  const DjTrackLoaderContent({
    super.key,
    required this.deckId,
    required this.studioLibrary,
    required this.curatedLibrary,
    required this.tabController,
    required this.pathController,
    required this.viewModel,
    required this.onLoadPreset,
    required this.onPreviewPreset,
    required this.onLoadCuratedSong,
    required this.onPreviewCuratedSong,
    required this.onStopPreview,
    required this.onImportLocalFile,
    required this.onLoadManualPath,
    this.loadErrorMessage,
    this.onRetryLoad,
  });

  @override
  State<DjTrackLoaderContent> createState() => _DjTrackLoaderContentState();
}

class _DjTrackLoaderContentState extends State<DjTrackLoaderContent> {
  static const Duration _hoverPreviewDelay = Duration(milliseconds: 450);
  Timer? _hoverPreviewTimer;

  void _startPresetPreview(DjStudioPresetTrack track) {
    unawaited(widget.onPreviewPreset(track));
  }

  void _startCuratedPreview(SongPackage song) {
    unawaited(widget.onPreviewCuratedSong(song));
  }

  Widget _previewGestures({
    required Widget child,
    required VoidCallback onPreview,
  }) {
    return MouseRegion(
      onEnter: (_) {
        _hoverPreviewTimer?.cancel();
        _hoverPreviewTimer = Timer(_hoverPreviewDelay, onPreview);
      },
      onExit: (_) {
        _hoverPreviewTimer?.cancel();
        _hoverPreviewTimer = null;
        widget.onStopPreview();
      },
      child: GestureDetector(
        onSecondaryTap: onPreview,
        onLongPress: onPreview,
        child: child,
      ),
    );
  }

  @override
  void dispose() {
    _hoverPreviewTimer?.cancel();
    widget.onStopPreview();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final accentColor = widget.deckId == 'A'
        ? tokens.accentPrimary
        : tokens.accentSecondary;

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Barra de agarre
          Center(
            child: Container(
              width: 48,
              height: 4,
              decoration: BoxDecoration(
                color: tokens.borderHairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Título
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: accentColor),
                ),
                child: Text(
                  'DECK ${widget.deckId}',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'BIBLIOTECA DE PISTAS & STEMS DE ESTUDIO',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Selecciona una obra curada de repertorio, un preset de club con stems o importa tus propios archivos locales.',
            style: TextStyle(color: tokens.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 12),

          // Pestañas de Selección
          TabBar(
            controller: widget.tabController,
            labelColor: accentColor,
            unselectedLabelColor: tokens.textMuted,
            indicatorColor: accentColor,
            indicatorWeight: 2,
            tabs: [
              Tab(
                icon: const Icon(Icons.album, size: 14),
                text: 'Club (${widget.studioLibrary.length})',
              ),
              Tab(
                icon: const Icon(Icons.menu_book, size: 14),
                text: 'Repertorio (${widget.curatedLibrary.length})',
              ),
              const Tab(
                icon: Icon(Icons.file_open, size: 14),
                text: 'Importar Archivo',
              ),
            ],
          ),
          const SizedBox(height: 12),

          Expanded(
            child: TabBarView(
              controller: widget.tabController,
              children: [
                // Pestaña 1: Pistas Club & Presets
                ListView.separated(
                  itemCount: widget.studioLibrary.length,
                  separatorBuilder: (context, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final track = widget.studioLibrary[index];
                    return _previewGestures(
                      onPreview: () => _startPresetPreview(track),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.elevatedSurface,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          border: Border.all(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black26,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    track.bpm.toStringAsFixed(0),
                                    style: TextStyle(
                                      color: tokens.accentPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                  const Text(
                                    'BPM',
                                    style: TextStyle(
                                      color: Colors.white38,
                                      fontSize: 8,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    track.title,
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${track.artist} • ${track.genre}',
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 10,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Stems: ${track.stemsDescription}',
                                    style: TextStyle(
                                      color: tokens.accentSuccess,
                                      fontSize: 9.5,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF8B5CF6,
                                ).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: const Color(
                                    0xFF8B5CF6,
                                  ).withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                track.camelotKey,
                                style: TextStyle(
                                  color: tokens.accentSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Preescucha Cue',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _startPresetPreview(track),
                              icon: const StudioIcon(
                                StudioIconId.audioHeadphones,
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 4),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accentColor,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                minimumSize: Size.zero,
                              ),
                              onPressed: () => widget.onLoadPreset(track),
                              child: Text(
                                'CARGAR EN ${widget.deckId}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

                // Pestaña 2: Repertorio Curado & Stems
                ListView.separated(
                  itemCount: widget.curatedLibrary.length,
                  separatorBuilder: (context, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final song = widget.curatedLibrary[index];
                    final stemsText = song.tracks
                        .map((t) => t.title)
                        .join(', ');

                    return _previewGestures(
                      onPreview: () => _startCuratedPreview(song),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.elevatedSurface,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          border: Border.all(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black26,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        song.defaultBpm.toString(),
                                        style: TextStyle(
                                          color: tokens.accentPrimary,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w900,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                      const Text(
                                        'BPM',
                                        style: TextStyle(
                                          color: Colors.white38,
                                          fontSize: 8,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        song.title,
                                        style: TextStyle(
                                          color: tokens.textPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${song.composer} • ${song.genre.name.toUpperCase()} • ${song.initialTimeSignature.numerator}/${song.initialTimeSignature.denominator} • ${(DjTrackSynthesizer.resolveFullSongDurationMs(song) / 1000).round()} s (${song.score.measures.isNotEmpty ? 'Obra completa' : 'Extracto 16 s'})',
                                        style: TextStyle(
                                          color: tokens.textMuted,
                                          fontSize: 10,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Stems: $stemsText',
                                        style: TextStyle(
                                          color: tokens.accentSuccess,
                                          fontSize: 9.5,
                                          fontStyle: FontStyle.italic,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  tooltip: 'Preescucha Cue',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _startCuratedPreview(song),
                                  icon: const StudioIcon(
                                    StudioIconId.audioHeadphones,
                                    size: 17,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: accentColor,
                                    foregroundColor: Colors.black,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    minimumSize: Size.zero,
                                  ),
                                  onPressed: () =>
                                      widget.onLoadCuratedSong(song),
                                  child: Text(
                                    'CARGAR EN ${widget.deckId}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (song.instrumentParts.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final part in song.instrumentParts)
                                    ActionChip(
                                      key: Key(
                                        'beats_export_${song.id}_${part.partId}',
                                      ),
                                      avatar: StudioIcon(
                                        StudioIconId.moduleScoreSheet,
                                        size: 12,
                                        color: accentColor,
                                      ),
                                      label: Text(
                                        '${part.instrumentName} -> Deck ${widget.deckId}',
                                        style: TextStyle(
                                          color: tokens.textPrimary,
                                          fontSize: 10,
                                        ),
                                      ),
                                      backgroundColor: tokens.panelBackground,
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () {
                                        widget.viewModel.loadSongPartToDeck(
                                          widget.deckId,
                                          package: song,
                                          part: part,
                                        );
                                        Navigator.pop(context);
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Particella "${part.instrumentName}" exportada a Deck ${widget.deckId}',
                                            ),
                                            backgroundColor: accentColor,
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),

                // Pestaña 3: Importador de Archivo Local & Ruta Directa
                SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 16),
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.file_open_outlined, size: 16),
                          label: const Text(
                            'EXAMINAR ARCHIVO (.WAV, .MP3, .FLAC, .OGG, .AIFF)',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.accentPrimary,
                            side: BorderSide(
                              color: tokens.accentPrimary.withValues(
                                alpha: 0.5,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                tokens.radiusSmall,
                              ),
                            ),
                          ),
                          onPressed: widget.onImportLocalFile,
                        ),
                      ),
                      Text(
                        'O ingresa la ruta absoluta del archivo en disco:',
                        style: TextStyle(color: tokens.textMuted, fontSize: 11),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: widget.pathController,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 12,
                              ),
                              decoration: InputDecoration(
                                hintText: '/home/usuario/Musica/mi_cancion.wav',
                                hintStyle: TextStyle(
                                  color: tokens.textMuted.withValues(
                                    alpha: 0.5,
                                  ),
                                  fontSize: 11,
                                ),
                                filled: true,
                                fillColor: tokens.elevatedSurface,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusSmall,
                                  ),
                                  borderSide: BorderSide(
                                    color: tokens.borderHairline,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.check, size: 14),
                            label: const Text('CARGAR'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                            ),
                            onPressed: widget.onLoadManualPath,
                          ),
                        ],
                      ),
                      if (widget.loadErrorMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          key: const Key('dj_track_loader_error_banner'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tokens.accentDanger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSmall,
                            ),
                            border: Border.all(
                              color: tokens.accentDanger.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 18,
                                color: tokens.accentDanger,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  widget.loadErrorMessage!,
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              if (widget.onRetryLoad != null) ...[
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  key: const Key('dj_track_loader_retry_btn'),
                                  onPressed: widget.onRetryLoad,
                                  child: const Text('Reintentar'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.elevatedSurface.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          border: Border.all(color: tokens.borderHairline),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: tokens.accentPrimary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Formatos soportados: WAV PCM (16/24-bit), MP3, FLAC, AIFF y OGG. El motor realizará estimación automática de BPM y detección de tonalidad armónica Camelot en tiempo real.',
                                style: TextStyle(
                                  color: tokens.textMuted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
