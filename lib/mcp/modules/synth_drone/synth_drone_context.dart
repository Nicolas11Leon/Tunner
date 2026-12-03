import 'dart:io';
import 'dart:typed_data';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import '../../../features/audio_synthesizer/domain/polyphonic/polyphonic_synth_voice.dart';
import '../../../features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../../features/audio_synthesizer/domain/sf2/sf2_models.dart';
import '../../../features/audio_synthesizer/domain/stem_audio_synthesizer.dart';
import '../../../features/drone/domain/drone_timbre.dart';
import '../../../features/drone/domain/harmonic_drone_synthesizer.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class SynthDroneMcpContext {
  /// Maximum measures allowed in MCP score synthesis (`MCP-04`).
  static const int maxSynthMeasuresCap = 512;

  final TunnerHeadlessFacade facade;
  final SoundFontSynthesizerService soundFontService;
  final StemAudioSynthesizer stemSynthesizer;
  final HarmonicDroneSynthesizer droneSynthesizer;

  SynthDroneMcpContext(
    this.facade, {
    SoundFontSynthesizerService? soundFontService,
    StemAudioSynthesizer? stemSynthesizer,
    HarmonicDroneSynthesizer? droneSynthesizer,
  }) : soundFontService = soundFontService ?? SoundFontSynthesizerService(),
       stemSynthesizer = stemSynthesizer ?? const StemAudioSynthesizer(),
       droneSynthesizer = droneSynthesizer ?? const HarmonicDroneSynthesizer();

  PolyphonicVoicePool get voicePool => facade.root.synthVoicePool;

  static Future<void> writeBytesEnsuringParent(
    File file,
    Uint8List bytes,
  ) async {
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    await file.writeAsBytes(bytes, flush: true);
  }

  static SoundFontSynthesizerService? createIsolatedSoundFontService({
    required String? nativeFilePath,
    required Uint8List? nativeBytes,
    required String? nativeCustomLib,
    required Sf2SoundFont? pureBankSnapshot,
    required int activePatch,
    required int sampleRate,
  }) {
    if (nativeBytes != null && nativeBytes.isNotEmpty) {
      return SoundFontSynthesizerService.fromSoundFontBytes(
        nativeBytes,
        sampleRate: sampleRate,
        customLibraryPath: nativeCustomLib,
      );
    }
    if (nativeFilePath != null && nativeFilePath.isNotEmpty) {
      return SoundFontSynthesizerService.fromSoundFontFile(
        nativeFilePath,
        sampleRate: sampleRate,
        customLibraryPath: nativeCustomLib,
      );
    }
    if (pureBankSnapshot != null) {
      return SoundFontSynthesizerService(initialBank: pureBankSnapshot)
        ..selectPatch(activePatch);
    }
    return null;
  }

  static WavSampleFormat parseSampleFormat(String? raw) {
    if (raw == null) return WavSampleFormat.pcm16;
    switch (raw.trim().toLowerCase()) {
      case 'pcm16':
        return WavSampleFormat.pcm16;
      case 'pcm24':
        return WavSampleFormat.pcm24;
      case 'ieeefloat32':
      case 'float32':
        return WavSampleFormat.ieeeFloat32;
      default:
        throw McpException.invalidParams(
          'Invalid sampleFormat "$raw". Expected pcm16, pcm24, or ieeeFloat32.',
        );
    }
  }

  static SynthWaveform parseWaveform(String raw) {
    for (final w in SynthWaveform.values) {
      if (w.name == raw) return w;
    }
    throw McpException.invalidParams(
      'Invalid waveform "$raw". Expected sine, sawtooth, pulse, or triangle.',
    );
  }

  static DroneTimbre parseDroneTimbre(String raw) {
    for (final t in DroneTimbre.values) {
      if (t.name == raw) return t;
    }
    throw McpException.invalidParams(
      'Invalid timbre "$raw". Expected pureSine, warmFlute, richCello, or organ.',
    );
  }

  static String requireString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! String || v.trim().isEmpty) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a non-empty string.',
      );
    }
    return v.trim();
  }

  static String? optionalString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    final trimmed = v.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int requireInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v.toInt();
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v.toInt();
  }

  static double requireDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
    }
    return v.toDouble();
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
    }
    return v.toDouble();
  }

  static bool? optionalBool(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return v;
  }
}
