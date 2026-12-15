import 'dart:typed_data';

import 'media_asset_entity.dart';
import 'timeline_project_entity.dart';

/// Destination tools in Tunner that can receive assets dragged or dispatched
/// from the Multimedia Vault.
enum MediaSynergyTarget {
  djDeckA,
  djDeckB,
  djSamplerPad,
  scoreEditor,
  mixerChannel,
}

extension MediaSynergyTargetLabel on MediaSynergyTarget {
  String get displayName {
    switch (this) {
      case MediaSynergyTarget.djDeckA:
        return 'DJ Deck A';
      case MediaSynergyTarget.djDeckB:
        return 'DJ Deck B';
      case MediaSynergyTarget.djSamplerPad:
        return 'Club Sampler';
      case MediaSynergyTarget.scoreEditor:
        return 'Editor Partitura';
      case MediaSynergyTarget.mixerChannel:
        return 'Mixer Multipista';
    }
  }
}

/// Supported export formats from the Universal I/O engine.
enum MediaExportFormat {
  wavMixdown,
  wav24Mixdown,
  flacMixdown,
  mp3Mixdown,
  cueSheet,
  tunnerBundleJson,
  midi,
  musicXml,
  abcNotation,
}

extension MediaExportFormatMeta on MediaExportFormat {
  bool get isAudioMixdown =>
      this == MediaExportFormat.wavMixdown ||
      this == MediaExportFormat.wav24Mixdown ||
      this == MediaExportFormat.flacMixdown ||
      this == MediaExportFormat.mp3Mixdown;
  String get fileExtension {
    switch (this) {
      case MediaExportFormat.wavMixdown:
      case MediaExportFormat.wav24Mixdown:
        return 'wav';
      case MediaExportFormat.flacMixdown:
        return 'flac';
      case MediaExportFormat.mp3Mixdown:
        return 'mp3';
      case MediaExportFormat.cueSheet:
        return 'cue';
      case MediaExportFormat.tunnerBundleJson:
        return 'tunner.json';
      case MediaExportFormat.midi:
        return 'mid';
      case MediaExportFormat.musicXml:
        return 'musicxml';
      case MediaExportFormat.abcNotation:
        return 'abc';
    }
  }

  String get displayName {
    switch (this) {
      case MediaExportFormat.wavMixdown:
        return 'Audio WAV (PCM 16-bit)';
      case MediaExportFormat.wav24Mixdown:
        return 'Audio WAV (PCM 24-bit)';
      case MediaExportFormat.flacMixdown:
        return 'Audio FLAC';
      case MediaExportFormat.mp3Mixdown:
        return 'Audio MP3';
      case MediaExportFormat.cueSheet:
        return 'Setlist CUE (.cue)';
      case MediaExportFormat.tunnerBundleJson:
        return 'Proyecto Tunner (.tunner.json)';
      case MediaExportFormat.midi:
        return 'Secuencia MIDI (.mid)';
      case MediaExportFormat.musicXml:
        return 'Partitura MusicXML (.musicxml)';
      case MediaExportFormat.abcNotation:
        return 'Notacion ABC (.abc)';
    }
  }
}

/// Outcome returned when importing an external file into the Multimedia Vault.
class MediaImportResult {
  final bool success;
  final List<MediaAssetEntity> importedAssets;
  final TimelineProjectEntity? restoredTimeline;
  final String message;

  const MediaImportResult({
    required this.success,
    this.importedAssets = const <MediaAssetEntity>[],
    this.restoredTimeline,
    required this.message,
  });
}

/// Outcome returned when exporting a timeline mixdown, cue sheet, score, or bundle.
class MediaExportResult {
  final bool success;
  final String fileName;
  final Uint8List bytes;
  final String message;

  const MediaExportResult({
    required this.success,
    required this.fileName,
    required this.bytes,
    required this.message,
  });
}
