import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import 'package:provider/provider.dart';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/i_audio_transcoder_port.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../song_library/domain/song_decomposer_service.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../domain/dj_audio_processor.dart';
import '../domain/dj_track_synthesizer.dart';
import 'dj_console_view_model.dart';
import 'dj_track_loader_content.dart';

export 'dj_track_loader_content.dart' show DjStudioPresetTrack;

/// Selector profesional de pistas y stems de audio para los Decks DJ.
/// Permite cargar obras del catálogo curado de conservatorio, presets de club o importar archivos locales.
class DjTrackLoaderModal extends StatefulWidget {
  final String deckId;
  final DjConsoleViewModel viewModel;
  final IPlatformFileGateway? fileGateway;
  final IAudioTranscoderPort? audioTranscoder;
  final IStudioLogger logger;

  const DjTrackLoaderModal({
    super.key,
    required this.deckId,
    required this.viewModel,
    this.fileGateway,
    this.audioTranscoder,
    this.logger = const NoOpStudioLogger(),
  });

  static const List<DjStudioPresetTrack> studioLibrary = [
    DjStudioPresetTrack(
      title: 'Midnight Cyber Synthwave',
      artist: 'Tunner Studio Sessions',
      bpm: 128.0,
      camelotKey: '8A (Am)',
      genre: 'Synthwave / Retro Electro',
      stemsDescription: 'Vocals, Analog Synths, 808 Bass, Punchy Drums',
    ),
    DjStudioPresetTrack(
      title: 'Deep Horizon House & Groove',
      artist: 'Klub Monolith',
      bpm: 124.0,
      camelotKey: '9A (Em)',
      genre: 'Deep House / Tech',
      stemsDescription: 'Vocal Chops, House Stabs, Sub Bass, 4x4 Kick/Clap',
    ),
    DjStudioPresetTrack(
      title: 'Acoustic Soul & Funk Fusion',
      artist: 'The Poly Groove Collective',
      bpm: 116.0,
      camelotKey: '7A (Dm)',
      genre: 'Funk / Nu-Soul',
      stemsDescription:
          'Live Brass, Electric Guitar, Slap Bass, Acoustic Drums',
    ),
    DjStudioPresetTrack(
      title: 'Afrobeat Energy & Poly-Rhythm',
      artist: 'Lagos Midnight Lab',
      bpm: 120.0,
      camelotKey: '11A (F#m)',
      genre: 'Afrobeat / Percussive',
      stemsDescription: 'Kalimba, Vocal Chants, Percussion Wall, Log Drum',
    ),
    DjStudioPresetTrack(
      title: 'Lo-Fi Chillhop & Rain Piano',
      artist: 'Study Beats Archive',
      bpm: 85.0,
      camelotKey: '4A (Fm)',
      genre: 'Lo-Fi / Downtempo',
      stemsDescription: 'Rhodes Piano, Vinyl Crackle, Boombap Drums, Sub Bass',
    ),
  ];

  static Future<void> show(
    BuildContext context, {
    required String deckId,
    required DjConsoleViewModel viewModel,
    IPlatformFileGateway? fileGateway,
  }) {
    final tokens = StudioThemeScope.tokensOf(context);
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      builder: (_) => DjTrackLoaderModal(
        deckId: deckId,
        viewModel: viewModel,
        fileGateway: fileGateway ?? viewModel.fileGateway,
      ),
    );
  }

  @override
  State<DjTrackLoaderModal> createState() => _DjTrackLoaderModalState();
}

class _DjTrackLoaderModalState extends State<DjTrackLoaderModal>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _pathController = TextEditingController();
  String? _loadErrorMessage;
  VoidCallback? _retryLoadAction;
  final List<SongPackage> _curatedLibrary = [
    ...SongDecomposerService.getCuratedLibrary(),
    ...SongDecomposerService.getPrerecordedRhythmBassLibrary(),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  void _loadPreset(BuildContext context, DjStudioPresetTrack track) {
    final tokens = StudioThemeScope.tokensOf(context);
    final samples = DjAudioProcessor().synthesizePresetTrack(
      track.title,
      bpm: track.bpm,
      deckId: widget.deckId,
      durationMs: 16000,
    );

    final detectedBpm = widget.viewModel.loadTrackWithBeatTracking(
      widget.deckId,
      title: track.title,
      artist: track.artist,
      audioSamples: samples,
    );

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Pista cargada en Deck ${widget.deckId}: "${track.title}" (${detectedBpm.toStringAsFixed(1)} BPM)',
        ),
        backgroundColor: tokens.accentSuccess,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _loadCuratedSong(BuildContext context, SongPackage song) {
    final tokens = StudioThemeScope.tokensOf(context);
    final hasFullScore = song.score.measures.isNotEmpty;
    final durationMs = DjTrackSynthesizer.resolveFullSongDurationMs(song);
    final samples = DjAudioProcessor().synthesizeSongPackageTrack(
      song,
      deckId: widget.deckId,
      durationMs: durationMs,
    );

    final detectedBpm = widget.viewModel.loadTrackWithBeatTracking(
      widget.deckId,
      title: song.title,
      artist: song.composer,
      audioSamples: samples,
    );

    final originLabel = hasFullScore ? 'Obra completa' : 'Extracto 16 s';
    final durationSec = (durationMs / 1000).round();
    final meter =
        '${song.initialTimeSignature.numerator}/${song.initialTimeSignature.denominator}';
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$originLabel cargada en Deck ${widget.deckId}: "${song.title}" ($durationSec s · $meter · ${detectedBpm.toStringAsFixed(1)} BPM)',
        ),
        backgroundColor: tokens.accentSuccess,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<bool> _previewPreset(DjStudioPresetTrack track) async {
    final processor = DjAudioProcessor();
    final samples = processor.synthesizePresetTrack(
      track.title,
      bpm: track.bpm,
      deckId: widget.deckId,
      durationMs: 16000,
    );
    return widget.viewModel.previewCueTrack(
      samples,
      sampleRate: processor.sampleRate,
    );
  }

  Future<bool> _previewCuratedSong(SongPackage song) async {
    final processor = DjAudioProcessor();
    final samples = processor.synthesizeSongPackageTrack(
      song,
      deckId: widget.deckId,
      durationMs: 16000,
    );
    return widget.viewModel.previewCueTrack(
      samples,
      sampleRate: processor.sampleRate,
    );
  }

  Future<void> _importLocalFile(BuildContext context) async {
    final tokens = StudioThemeScope.tokensOf(context);
    try {
      final file = await widget.fileGateway?.pickFile(
        allowedExtensions: const [
          'wav',
          'mp3',
          'flac',
          'ogg',
          'm4a',
          'aac',
          'aiff',
        ],
      );
      if (file != null && context.mounted) {
        final path = file.path;
        final name = file.name;
        Uint8List? bytes = file.bytes;
        // La ruta local se conserva file-backed; solo decodificar bytes cuando
        // el picker no proporcione una ruta (web/asset embebido).
        if ((path == null || path.isEmpty) &&
            bytes != null &&
            bytes.isNotEmpty) {
          Uint8List effectiveWavBytes = bytes;
          final dotIdx = name.lastIndexOf('.');
          final ext = dotIdx >= 0
              ? name.substring(dotIdx + 1).toLowerCase()
              : '';
          IAudioTranscoderPort transcoder;
          if (widget.audioTranscoder != null) {
            transcoder = widget.audioTranscoder!;
          } else {
            try {
              transcoder = context.read<IAudioTranscoderPort>();
            } on ProviderNotFoundException {
              transcoder = const NoOpAudioTranscoderPort();
            }
          }
          if (ext != 'wav' && transcoder.isSupportedCompressedExtension(ext)) {
            final converted = await transcoder.transcodeToWav16BitPcm(
              bytes,
              fileExtension: ext,
            );
            if (converted != null && converted.isNotEmpty) {
              effectiveWavBytes = converted;
            }
          }

          final pcm = CanonicalWavCodec.decodeMonoFloat32OrEmpty(
            effectiveWavBytes,
          );
          if (pcm.isNotEmpty) {
            final bpm = await widget.viewModel.loadTrackWithBeatTrackingAsync(
              widget.deckId,
              title: name,
              artist: 'Archivo Local (${ext.toUpperCase()})',
              audioSamples: pcm,
            );
            if (context.mounted) {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Pista analizada y cargada en Deck ${widget.deckId}: "$name" (${bpm.toStringAsFixed(1)} BPM)',
                  ),
                  backgroundColor: tokens.accentSuccess,
                ),
              );
            }
            return;
          }
        }

        await widget.viewModel.loadDeckTrack(
          deckId: widget.deckId,
          filePath: path,
          wavBytes: bytes,
          title: name,
          artist: 'Archivo Local',
          bpm: null,
        );
        if (context.mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Pista cargada en Deck ${widget.deckId}: "$name"'),
              backgroundColor: tokens.accentSuccess,
            ),
          );
        }
      }
    } catch (e) {
      widget.logger.warning(
        'DjTrackLoaderModal',
        'Error al seleccionar archivo: $e',
      );
      if (mounted) {
        setState(() {
          _loadErrorMessage =
              'No se pudo cargar el archivo en Deck ${widget.deckId}: $e';
          _retryLoadAction = () => _importLocalFile(context);
        });
      }
    }
  }

  Future<void> _loadManualPath(BuildContext context) async {
    final tokens = StudioThemeScope.tokensOf(context);
    final path = _pathController.text.trim();
    if (path.isEmpty) return;
    if (_loadErrorMessage != null) {
      setState(() {
        _loadErrorMessage = null;
        _retryLoadAction = null;
      });
    }
    final name = path.split(RegExp(r'[/\\]')).last;
    try {
      await widget.viewModel.loadDeckTrack(
        deckId: widget.deckId,
        filePath: path,
        title: name,
        artist: 'Archivo Local',
        bpm: null,
      );
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Audio cargado en Deck ${widget.deckId}: "$name"'),
            backgroundColor: tokens.accentSuccess,
          ),
        );
      }
    } catch (e) {
      widget.logger.warning('DjTrackLoaderModal', 'Error al cargar ruta: $e');
      if (mounted) {
        setState(() {
          _loadErrorMessage =
              'No se pudo cargar "$name" en Deck ${widget.deckId}: $e';
          _retryLoadAction = () => _loadManualPath(context);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => DjTrackLoaderContent(
    deckId: widget.deckId,
    studioLibrary: DjTrackLoaderModal.studioLibrary,
    curatedLibrary: _curatedLibrary,
    tabController: _tabController,
    pathController: _pathController,
    viewModel: widget.viewModel,
    onLoadPreset: (track) => _loadPreset(context, track),
    onPreviewPreset: _previewPreset,
    onLoadCuratedSong: (song) => _loadCuratedSong(context, song),
    onPreviewCuratedSong: _previewCuratedSong,
    onStopPreview: widget.viewModel.stopCuePreview,
    onImportLocalFile: () => _importLocalFile(context),
    onLoadManualPath: () => _loadManualPath(context),
    loadErrorMessage: _loadErrorMessage,
    onRetryLoad: _retryLoadAction,
  );
}
