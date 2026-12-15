import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/media_synergy_target.dart';

/// Encodes a rendered WAV using the local FFmpeg executable.
class VaultAudioEncoder {
  final String executable;

  const VaultAudioEncoder({this.executable = 'ffmpeg'});

  Future<MediaExportResult> encode({
    required Uint8List wav,
    required String fileName,
    required MediaExportFormat format,
    required int durationMs,
    void Function(double)? onProgress,
  }) async {
    if (format != MediaExportFormat.flacMixdown &&
        format != MediaExportFormat.mp3Mixdown) {
      throw ArgumentError.value(format, 'format');
    }
    Directory? directory;
    Process? process;
    try {
      directory = await Directory.systemTemp.createTemp('tunner_vault_export_');
      final input = File('${directory.path}/input.wav');
      final output = File('${directory.path}/output.${format.fileExtension}');
      await input.writeAsBytes(wav, flush: true);
      process = await Process.start(executable, [
        '-hide_banner',
        '-v',
        'error',
        '-y',
        '-i',
        input.path,
        '-map_metadata',
        '-1',
        '-vn',
        if (format == MediaExportFormat.flacMixdown) ...[
          '-c:a',
          'flac',
          '-sample_fmt',
          's32',
        ] else ...[
          '-c:a',
          'libmp3lame',
          '-q:a',
          '2',
        ],
        '-progress',
        'pipe:1',
        '-nostats',
        output.path,
      ]);
      final errors = process.stderr.transform(utf8.decoder).join();
      final outputDone = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach((line) {
            if (line.startsWith('out_time_us=') && durationMs > 0) {
              final micros = int.tryParse(
                line.substring('out_time_us='.length),
              );
              if (micros != null) {
                onProgress?.call(
                  (micros / (durationMs * 1000)).clamp(0.0, 1.0),
                );
              }
            }
          });
      final exitCode = await process.exitCode;
      await outputDone;
      final diagnostic = await errors;
      if (exitCode != 0 || !await output.exists()) {
        throw StateError('FFmpeg terminó con código $exitCode: $diagnostic');
      }
      final bytes = await output.readAsBytes();
      if (bytes.isEmpty) throw StateError('FFmpeg produjo un archivo vacío.');
      onProgress?.call(1);
      return MediaExportResult(
        success: true,
        fileName: fileName,
        bytes: bytes,
        message: 'Mezcla exportada en ${format.fileExtension.toUpperCase()}.',
      );
    } catch (error) {
      process?.kill();
      return MediaExportResult(
        success: false,
        fileName: fileName,
        bytes: Uint8List(0),
        message: 'No se pudo codificar el audio localmente: $error',
      );
    } finally {
      if (directory != null) {
        try {
          await directory.delete(recursive: true);
        } on FileSystemException {
          // The system may have already removed the temporary directory.
        }
      }
    }
  }
}
