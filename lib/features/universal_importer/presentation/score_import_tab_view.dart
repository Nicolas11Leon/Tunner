import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../tuner_viewmodel.dart';
import '../domain/pdf_import_options.dart';
import '../domain/omr_recognition_options.dart';
import 'pdf_import_options_panel.dart';
import 'omr_review_dialog.dart';
import 'score_import_samples.dart';
import 'score_import_file_picker.dart';
import '../domain/parsed_score_result_entity.dart';
export 'score_import_file_picker.dart' show FilePickerCallback;

/// Vista de pestaña para la importación universal de partituras MusicXML y archivos MIDI.
class ScoreImportTabView extends StatefulWidget {
  final TunerViewModel viewModel;
  final FilePickerCallback? filePicker;
  final bool enableDropOverlay;

  const ScoreImportTabView({
    super.key,
    required this.viewModel,
    this.filePicker,
    this.enableDropOverlay = true,
  });

  @override
  State<ScoreImportTabView> createState() => _ScoreImportTabViewState();
}

class _ScoreImportTabViewState extends State<ScoreImportTabView> {
  final TextEditingController _xmlTextController = TextEditingController();
  String _firstPdfPage = '';
  String _lastPdfPage = '';
  PdfRepeatPolicy _repeatPolicy = PdfRepeatPolicy.preserve;
  OmrRecognitionOptions _omrOptions = const OmrRecognitionOptions();
  bool _isProcessing = false;
  String? _statusMessage;
  bool _isError = false;
  bool _reviewCancelled = false;
  bool _omrOptionsLoaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadOmrOptions());
  }

  Future<void> _loadOmrOptions() async {
    try {
      final options = await widget.viewModel.loadOmrRecognitionOptions();
      if (mounted) setState(() => _omrOptions = options.sanitized());
    } catch (_) {
      // Keep the safe in-memory defaults when local preference loading fails.
    } finally {
      _omrOptionsLoaded = true;
    }
  }

  Future<ParsedScoreResult?> _reviewOmrResult(ParsedScoreResult result) async {
    final reviewed = await showDialog<ParsedScoreResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => OmrReviewDialog(result: result),
    );
    _reviewCancelled = reviewed == null;
    return reviewed;
  }

  void _updateOmrOptions(OmrRecognitionOptions options) {
    final safe = options.sanitized();
    setState(() => _omrOptions = safe);
    unawaited(widget.viewModel.saveOmrRecognitionOptions(safe));
  }

  @override
  void dispose() {
    _xmlTextController.dispose();
    super.dispose();
  }

  Future<void> _processBytes(Uint8List bytes, String fileName) async {
    if (fileName.toLowerCase().endsWith('.pdf') && !_omrOptionsLoaded) {
      await _loadOmrOptions();
    }
    if (!mounted) return;
    _reviewCancelled = false;
    setState(() {
      _isProcessing = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      int? parsePage(String text) {
        if (text.trim().isEmpty) return null;
        final page = int.tryParse(text.trim());
        if (page == null || page < 1) {
          throw const FormatException(
            'Las páginas deben ser números enteros positivos.',
          );
        }
        return page;
      }

      final options = fileName.toLowerCase().endsWith('.pdf')
          ? PdfImportOptions(
              firstPage: parsePage(_firstPdfPage),
              lastPage: parsePage(_lastPdfPage),
              repeatPolicy: _repeatPolicy,
              omrOptions: _omrOptions.sanitized(),
            )
          : null;
      final result = await widget.viewModel.importScoreWithReview(
        bytes,
        fileName,
        pdfOptions: options,
        beforeCommit: fileName.toLowerCase().endsWith('.pdf')
            ? _reviewOmrResult
            : null,
      );
      if (!mounted) return;

      if (result != null) {
        setState(() {
          _isProcessing = false;
          _statusMessage =
              "¡Importado con éxito! Formato: ${result.format} • ${result.totalMeasures} compases • ${result.totalNotes} notas.";
          _isError = false;
        });

        Navigator.of(context).pop();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: widget.viewModel.currentPalette.primaryAccent,
            content: Text(
              result.warnings.isEmpty
                  ? "Partitura '${result.package.title}' cargada en el pentagrama."
                  : "Partitura cargada. ${result.warnings.first}",
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      } else {
        setState(() {
          _isProcessing = false;
          _statusMessage = _reviewCancelled
              ? 'Importación cancelada; no se cargó la copia revisada.'
              : 'No fue posible decodificar el archivo. Formato no compatible.';
          _isError = !_reviewCancelled;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _statusMessage = "Error en el análisis: $e";
        _isError = true;
      });
    }
  }

  void _loadSampleMusicXml() {
    final bytes = Uint8List.fromList(utf8.encode(odeToJoyMusicXmlSample));
    unawaited(_processBytes(bytes, "himno_alegria.musicxml"));
  }

  void _loadSampleMidi() {
    // Generación binaria sintética de un mini MIDI estándar Type 0 para prueba
    // MThd: 6 bytes, Format 0, 1 Track, 480 PPQ
    // MTrk: NoteOn (pitch 60 = Do4) -> Delta 480 -> NoteOff
    final header = [
      0x4D, 0x54, 0x68, 0x64, // MThd
      0x00, 0x00, 0x00, 0x06, // length 6
      0x00, 0x00, // format 0
      0x00, 0x01, // 1 track
      0x01, 0xE0, // 480 PPQ
    ];

    final trackEvents = [
      // Delta 0, NoteOn Ch 0, Pitch 60 (Do4), Vel 90
      0x00, 0x90, 0x3C, 0x5A,
      // Delta 480 (0x83, 0x60 en VLQ), NoteOff Ch 0, Pitch 60, Vel 0
      0x83, 0x60, 0x80, 0x3C, 0x00,
      // Delta 0, NoteOn Ch 0, Pitch 64 (Mi4), Vel 90
      0x00, 0x90, 0x40, 0x5A,
      // Delta 480, NoteOff Ch 0, Pitch 64, Vel 0
      0x83, 0x60, 0x80, 0x40, 0x00,
      // Delta 0, NoteOn Ch 0, Pitch 67 (Sol4), Vel 90
      0x00, 0x90, 0x43, 0x5A,
      // Delta 960 (Blanca = 2 * 480 = 0x87, 0x40 en VLQ), NoteOff Ch 0, Pitch 67
      0x87, 0x40, 0x80, 0x43, 0x00,
      // End of Track Meta-event (FF 2F 00)
      0x00, 0xFF, 0x2F, 0x00,
    ];

    final trackLen = trackEvents.length;
    final trackHeader = [
      0x4D, 0x54, 0x72, 0x6B, // MTrk
      (trackLen >> 24) & 0xFF,
      (trackLen >> 16) & 0xFF,
      (trackLen >> 8) & 0xFF,
      trackLen & 0xFF,
    ];

    final midiBytes = Uint8List.fromList([
      ...header,
      ...trackHeader,
      ...trackEvents,
    ]);
    unawaited(_processBytes(midiBytes, "arpegio_estudio.mid"));
  }

  void _loadSampleAbc() {
    const abcSample = '''X: 1
T: Greensleeves (ABC)
C: Tradicional Inglesa
M: 4/4
L: 1/4
Q: 1/4=100
K: C
A c d e | d B G A | c A A ^G | B ^G E2 |]''';
    final bytes = Uint8List.fromList(utf8.encode(abcSample));
    unawaited(_processBytes(bytes, "greensleeves.abc"));
  }

  void _loadSamplePdf() {
    const pdfStream = '''
50 100 m 450 100 l S
50 110 m 450 110 l S
50 120 m 450 120 l S
50 130 m 450 130 l S
50 140 m 450 140 l S
250 100 m 250 140 l S
450 100 m 450 140 l S
96 96 8 8 re f
146 106 8 8 re f
196 116 8 8 re f
296 126 8 8 re f
346 136 8 8 re f
''';
    final streamBytes = utf8.encode(pdfStream);
    final streamLen = streamBytes.length;

    final pdfContent =
        '''%PDF-1.4
1 0 obj
<< /Type /Catalog /Pages 2 0 R >>
endobj
2 0 obj
<< /Type /Pages /Kids [3 0 R] /Count 1 >>
endobj
3 0 obj
<< /Type /Page /Parent 2 0 R /MediaBox [0 0 500 300] /Contents 4 0 R >>
endobj
4 0 obj
<< /Length $streamLen >>
stream
$pdfStream
endstream
endobj
5 0 obj
<< /Title (Estudio Pentagrama PDF) >>
endobj
xref
0 6
0000000000 65535 f\x20
0000000009 00000 n\x20
0000000058 00000 n\x20
0000000115 00000 n\x20
0000000202 00000 n\x20
0000000485 00000 n\x20
trailer
<< /Size 6 /Root 1 0 R /Info 5 0 R >>
startxref
538
%%EOF''';

    final bytes = Uint8List.fromList(utf8.encode(pdfContent));
    unawaited(_processBytes(bytes, "estudio_pentagrama.pdf"));
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.viewModel.currentPalette;
    final tokens = StudioThemeScope.tokensOf(context);

    final content = SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner explicativo
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.scaffoldBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.surfaceBorderColor),
            ),
            child: Row(
              children: [
                StudioIcon(
                  StudioIconId.fileOpen,
                  color: palette.primaryAccent,
                  size: 28,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Importador Universal Offline",
                        style: TextStyle(
                          color: palette.textColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Soporta MusicXML (.mxl, .musicxml), MIDI (.mid), ABC (.abc), PDF Vectorial (.pdf) y Transcripción de Audio WAV (.wav) offline.",
                        style: TextStyle(
                          color: palette.textMutedColor,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          PdfImportOptionsPanel(
            policy: _repeatPolicy,
            omrOptions: _omrOptions,
            onOmrOptions: _updateOmrOptions,
            diagnostic: _omrOptions.diagnostics.isEmpty
                ? null
                : _omrOptions.diagnostics.join(' '),
            onFirstPage: (value) => _firstPdfPage = value,
            onLastPage: (value) => _lastPdfPage = value,
            onPolicy: (value) => setState(() => _repeatPolicy = value),
          ),
          // Selector de Archivo Nativo (Navegador del dispositivo)
          ElevatedButton.icon(
            icon: const StudioIcon(
              StudioIconId.fileFolder,
              size: 20,
              tintCustomAsset: true,
            ),
            label: const Text(
              "Seleccionar Archivo Local (.xml / .mid / .abc / .pdf / .wav)",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.secondaryAccent,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isProcessing
                ? null
                : () async {
                    final picker =
                        widget.filePicker ??
                        () => ScoreImportFilePicker.pick(
                          gateway: widget.viewModel.platformFileGateway,
                        );
                    final picked = await picker();
                    if (picked != null) {
                      await _processBytes(picked.bytes, picked.fileName);
                    }
                  },
          ),

          const SizedBox(height: 16),

          // Presets / Muestras de prueba con 1 toque
          Text(
            "MUESTRAS CANÓNICAS PARA PRUEBA RÁPIDA",
            style: TextStyle(
              color: palette.textMutedColor,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: StudioIcon(
                    StudioIconId.fileMusicXmlMidi,
                    size: 16,
                    color: palette.primaryAccent,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    "Beethoven (MusicXML)",
                    style: TextStyle(color: palette.textColor, fontSize: 11),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: palette.surfaceBorderColor),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _isProcessing ? null : _loadSampleMusicXml,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: StudioIcon(
                    StudioIconId.modulePianoRoll,
                    size: 16,
                    color: palette.secondaryAccent,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    "Arpegio (MIDI)",
                    style: TextStyle(color: palette.textColor, fontSize: 11),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: palette.surfaceBorderColor),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _isProcessing ? null : _loadSampleMidi,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('load_sample_abc_btn'),
                  icon: StudioIcon(
                    StudioIconId.fileMusicXmlMidi,
                    size: 16,
                    color: palette.primaryAccent,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    "Greensleeves (ABC)",
                    style: TextStyle(color: palette.textColor, fontSize: 11),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: palette.surfaceBorderColor),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _isProcessing ? null : _loadSampleAbc,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('load_sample_pdf_btn'),
                  icon: StudioIcon(
                    StudioIconId.fileExportPdf,
                    size: 16,
                    color: palette.secondaryAccent,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    "Pentagrama (PDF)",
                    style: TextStyle(color: palette.textColor, fontSize: 11),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: palette.surfaceBorderColor),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _isProcessing ? null : _loadSamplePdf,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Pegar código MusicXML manual
          Text(
            "O PEGAR CÓDIGO XML DIRECTO",
            style: TextStyle(
              color: palette.textMutedColor,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),

          TextField(
            controller: _xmlTextController,
            maxLines: 5,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: palette.textColor,
            ),
            decoration: InputDecoration(
              hintText: "Pegue aquí el contenido <score-partwise>...",
              hintStyle: TextStyle(
                color: palette.textMutedColor.withValues(alpha: 0.5),
              ),
              filled: true,
              fillColor: palette.scaffoldBackground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: palette.surfaceBorderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: palette.surfaceBorderColor),
              ),
            ),
          ),

          const SizedBox(height: 12),

          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primaryAccent,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isProcessing
                ? null
                : () {
                    final text = _xmlTextController.text.trim();
                    if (text.isEmpty) {
                      setState(() {
                        _statusMessage =
                            "Por favor ingrese código XML o seleccione una muestra.";
                        _isError = true;
                      });
                      return;
                    }
                    final bytes = Uint8List.fromList(utf8.encode(text));
                    unawaited(
                      _processBytes(bytes, "partitura_pegada.musicxml"),
                    );
                  },
            child: _isProcessing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.black,
                    ),
                  )
                : const Text(
                    "Decodificar y Montar en Pentagrama",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
          ),

          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _isError
                    ? palette.errorPitchColor.withValues(alpha: 0.15)
                    : palette.primaryAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _isError
                      ? palette.errorPitchColor
                      : palette.primaryAccent,
                ),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  color: _isError ? palette.errorPitchColor : palette.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (!widget.enableDropOverlay) {
      return content;
    }

    return StudioDropZoneOverlay(
      key: const Key('score_import_transcription_drop_zone'),
      borderRadius: BorderRadius.circular(tokens.radiusMedium),
      descriptor: StudioDropTargetDescriptor(
        targetId: 'score_import_transcription_fft',
        zone: StudioDropTargetZone.transcriptionFft,
        label: 'Transcribir Audio / Importar Partitura',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.audioFile,
          StudioDragPayloadKind.mediaClip,
          StudioDragPayloadKind.alexandriaSong,
        },
      ),
      onDrop: (payload, action, modifier) async {
        setState(() {
          _isProcessing = true;
          _statusMessage = null;
          _isError = false;
        });
        final result = await widget.viewModel.handleAudioTranscriptionDrop(
          payload,
          action,
          modifier,
        );
        if (mounted) {
          setState(() {
            _isProcessing = false;
            _statusMessage = result.message;
            _isError = !result.success;
          });
        }
        return result;
      },
      child: content,
    );
  }
}
