import 'dart:isolate';
import 'dart:typed_data';
import '../../../core/logging/domain/i_studio_logger.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../song_library/domain/song_decomposer_service.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../transcription/domain/audio_to_score_transcription_engine.dart';
import '../domain/i_score_parser_service.dart';
import '../domain/i_pdf_options_importer.dart';
import '../domain/pdf_import_options.dart';
import '../domain/parsed_score_result_entity.dart';
import 'abc_score_parser.dart';
import 'compressed_musicxml_parser.dart';
import 'midi_score_parser.dart';
import 'musicxml_score_parser.dart';
import 'pdf_score_parser.dart';

/// Servicio orquestador del dominio para ingesta y decodificación universal de música y partituras.
/// Inspecciona extensiones y firmas binarias para delegar al parser o transcriptor correspondiente:
/// - MusicXML (.musicxml, .xml)
/// - Compressed MusicXML (.mxl)
/// - MIDI (.mid, .midi)
/// - ABC Notation (.abc)
/// - Partituras PDF (.pdf) vía Vector OMR
/// - Audio Digital (.wav) para transcripción offline a partitura
class UniversalScoreImporterService
    implements IScoreParserService, IPdfOptionsImporter {
  final MusicXmlScoreParser _musicXmlParser;
  final CompressedMusicXmlParser _compressedMusicXmlParser;
  final MidiScoreParser _midiParser;
  final AbcScoreParser _abcParser;
  final PdfScoreParser _pdfParser;
  final AudioToScoreTranscriptionEngine _audioTranscriber;
  final IStudioLogger _logger;
  final bool runInIsolate;

  const UniversalScoreImporterService({
    MusicXmlScoreParser musicXmlParser = const MusicXmlScoreParser(),
    CompressedMusicXmlParser? compressedMusicXmlParser,
    MidiScoreParser midiParser = const MidiScoreParser(),
    AbcScoreParser abcParser = const AbcScoreParser(),
    PdfScoreParser pdfParser = const PdfScoreParser(),
    AudioToScoreTranscriptionEngine audioTranscriber =
        const AudioToScoreTranscriptionEngine(),
    IStudioLogger logger = const NoOpStudioLogger(),
    this.runInIsolate = true,
  }) : _musicXmlParser = musicXmlParser,
       _compressedMusicXmlParser =
           compressedMusicXmlParser ?? const CompressedMusicXmlParser(),
       _midiParser = midiParser,
       _abcParser = abcParser,
       _pdfParser = pdfParser,
       _audioTranscriber = audioTranscriber,
       _logger = logger;

  @override
  Future<ParsedScoreResult> parsePdfWithOptions({
    required Uint8List bytes,
    required String fileName,
    required PdfImportOptions options,
  }) => _pdfParser.parseScoreData(
    bytes: bytes,
    fileName: fileName,
    options: options,
  );

  @override
  bool canParse(String fileName, Uint8List bytes) {
    final lower = fileName.toLowerCase();
    return _compressedMusicXmlParser.canParse(fileName, bytes) ||
        _abcParser.canParse(fileName, bytes) ||
        _midiParser.canParse(fileName, bytes) ||
        _pdfParser.canParse(fileName, bytes) ||
        _musicXmlParser.canParse(fileName, bytes) ||
        lower.endsWith('.wav') ||
        _isWavHeader(bytes);
  }

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (bytes.isEmpty) {
      throw const FormatException('El archivo provisto está vacío.');
    }

    // 1. Compressed MusicXML (.mxl)
    if (_compressedMusicXmlParser.canParse(fileName, bytes)) {
      try {
        return await _compressedMusicXmlParser.parseScoreData(
          bytes: bytes,
          fileName: fileName,
        );
      } catch (e, st) {
        _logger.warning(
          'UniversalScoreImporterService',
          'Fallo parser .mxl para "$fileName", probando siguientes parsers: $e',
          error: e,
          stackTrace: st,
        );
      }
    }

    // 2. MIDI (.mid, .midi)
    if (_midiParser.canParse(fileName, bytes)) {
      return _midiParser.parseScoreData(bytes: bytes, fileName: fileName);
    }

    // 3. ABC Notation (.abc)
    if (_abcParser.canParse(fileName, bytes)) {
      return _abcParser.parseScoreData(bytes: bytes, fileName: fileName);
    }

    // 4. Partituras PDF (.pdf) vía Vector OMR
    if (_pdfParser.canParse(fileName, bytes)) {
      return _pdfParser.parseScoreData(bytes: bytes, fileName: fileName);
    }

    // 5. MusicXML plano (.musicxml, .xml)
    if (_musicXmlParser.canParse(fileName, bytes)) {
      return _musicXmlParser.parseScoreData(bytes: bytes, fileName: fileName);
    }

    // 6. Audio Digital (WAV) para Transcripción Offline (aislado fuera del hilo UI)
    if (fileName.toLowerCase().endsWith('.wav') || _isWavHeader(bytes)) {
      return _transcribeAudioOffMainThread(bytes: bytes, fileName: fileName);
    }

    // Autodetección heurística por contenido
    final fallbackParsers = <IScoreParserService>[
      _musicXmlParser,
      _midiParser,
      _abcParser,
      _pdfParser,
    ];
    for (final parser in fallbackParsers) {
      try {
        return await parser.parseScoreData(bytes: bytes, fileName: fileName);
      } catch (e, st) {
        _logger.warning(
          'UniversalScoreImporterService',
          'Intento heuristico ${parser.runtimeType} fallo para "$fileName": $e',
          error: e,
          stackTrace: st,
        );
      }
    }
    throw FormatException(
      'Formato no reconocido para "$fileName". Tunner soporta MusicXML (.mxl, .musicxml, .xml), MIDI (.mid, .midi), ABC (.abc), PDF (.pdf) y Audio WAV (.wav).',
    );
  }

  /// Ejecuta la transcripción FFT/MPM de audio WAV en un Isolate dedicado para
  /// evitar bloqueos en el hilo principal de renderizado (60/120 FPS).
  Future<ParsedScoreResult> _transcribeAudioOffMainThread({
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (!runInIsolate) {
      return transcribeAudioToScoreResult(bytes: bytes, fileName: fileName);
    }
    final transcriber = _audioTranscriber;
    try {
      return await Isolate.run(
        () => _runAudioTranscriptionTask(
          transcriber: transcriber,
          bytes: bytes,
          fileName: fileName,
          bpm: 120,
          timeSignature: TimeSignature.commonTime44,
        ),
      );
    } catch (error, stackTrace) {
      _logger.warning(
        'UniversalScoreImporterService',
        'La transcripcion WAV en isolate fallo para "$fileName"; se usara el fallback local.',
        error: error,
        stackTrace: stackTrace,
      );
      return transcribeAudioToScoreResult(bytes: bytes, fileName: fileName);
    }
  }

  static ParsedScoreResult _runAudioTranscriptionTask({
    required AudioToScoreTranscriptionEngine transcriber,
    required Uint8List bytes,
    required String fileName,
    required int bpm,
    required TimeSignature timeSignature,
  }) {
    final title = fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
    final score = transcriber.transcribeAudioFile(
      audioBytes: bytes,
      title: title,
      bpm: bpm,
      timeSignature: timeSignature,
      maxAnalysisFrames: AudioToScoreTranscriptionEngine.maxAnalysisFrames,
    );

    int totalNotes = 0;
    for (final m in score.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
    }

    final SongPackage pkg = SongDecomposerService.decomposeCustomScore(
      title: title,
      composer: 'Transcripción Automática Tunner',
      bpm: bpm,
      timeSignature: timeSignature,
      measures: score.measures,
      includeLead: true,
      includePiano: true,
      includeBass: true,
      includeRhythm: true,
    );

    return ParsedScoreResult(
      package: pkg,
      format: 'AudioWAV',
      totalMeasures: score.measures.length,
      totalNotes: totalNotes,
      warnings: const [
        'Partitura transcrita automáticamente desde audio offline con 4 stems (MPM).',
      ],
    );
  }

  /// Transcribe un archivo de audio directamente a un [ParsedScoreResult] con
  /// descomposición automática en 4 stems (Melodía, Armonía/Piano, Bajo y Ritmo).
  ParsedScoreResult transcribeAudioToScoreResult({
    required Uint8List bytes,
    required String fileName,
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    return _runAudioTranscriptionTask(
      transcriber: _audioTranscriber,
      bytes: bytes,
      fileName: fileName,
      bpm: bpm,
      timeSignature: timeSignature,
    );
  }

  bool _isWavHeader(Uint8List bytes) {
    return bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 && // 'RIFF'
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45; // 'WAVE'
  }
}
