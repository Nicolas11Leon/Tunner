import 'dart:typed_data';
import '../../../core/channels/domain/studio_channel_bus.dart';
import '../../../core/channels/domain/studio_plug_type.dart';
import '../../protocol/mcp_error_codes.dart';
import 'core_audio_context.dart';

class CoreAudioMcpHandlers {
  final CoreAudioMcpContext ctx;

  const CoreAudioMcpHandlers(this.ctx);

  Map<String, dynamic> clockSnapshot() {
    final c = ctx.clockService;
    return {
      'bpm': c.bpm,
      'meter': '${c.meterNumerator}/${c.meterDenominator}',
      'meterNumerator': c.meterNumerator,
      'meterDenominator': c.meterDenominator,
      'status': c.status.name,
      'currentMeasure': c.currentMeasure,
      'currentBeat': c.currentBeat,
      'isDownbeat': c.isDownbeat,
      'beatIntervalMs': c.beatIntervalMs,
      'elapsedMs': c.elapsedDuration.inMilliseconds,
    };
  }

  Map<String, dynamic> patchbaySnapshot() {
    final matrix = ctx.patchbayService.matrix;
    final opcodes = matrix.toDspInstructionSequence();
    return {
      'channels': matrix.channels.values
          .map(channelToJson)
          .toList(growable: false),
      'plugs': matrix.plugs.values
          .map(
            (p) => {
              'id': p.id,
              'label': p.label,
              'type': p.type.name,
              'toolId': p.toolId,
              'connectedChannelId': p.connectedChannelId,
              'isInput': p.isInput,
              'isOutput': p.isOutput,
              'isConnected': p.isConnected,
            },
          )
          .toList(growable: false),
      'dspOpcodes': opcodes
          .map(
            (op) => {
              'opcode': op.opcode.name,
              'byteCode': op.opcode.byteCode,
              'sourceId': op.sourceId,
              'targetId': op.targetId,
              'parameter': op.parameter,
              'summary': op.toString(),
            },
          )
          .toList(growable: false),
    };
  }

  Map<String, dynamic> channelToJson(StudioChannelBus c) => {
    'id': c.id,
    'name': c.name,
    'shortCode': c.shortCode,
    'colorHex': c.colorHex,
    'gain': c.gain,
    'isMuted': c.isMuted,
    'isSolo': c.isSolo,
    'activeTrackTitle': c.activeTrackTitle,
    'activeBpm': c.activeBpm,
    'activeCamelotKey': c.activeCamelotKey,
    'isPlaying': c.isPlaying,
    'positionMs': c.positionMs,
  };

  void requireChannelExists(String channelId) {
    if (!ctx.patchbayService.matrix.channels.containsKey(channelId)) {
      throw McpException.invalidParams(
        'Patchbay channel not found: "$channelId".',
      );
    }
  }

  StudioPlugType parsePlugType(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in StudioPlugType.values) {
      if (value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    switch (normalized) {
      case 'audioin':
      case 'audio_in':
        return StudioPlugType.audioInput;
      case 'audioout':
      case 'audio_out':
        return StudioPlugType.audioOutput;
      case 'midiin':
      case 'midi_in':
        return StudioPlugType.midiInput;
      case 'midiout':
      case 'midi_out':
        return StudioPlugType.midiOutput;
      case 'clockin':
      case 'clock_in':
        return StudioPlugType.clockSyncInput;
      case 'clockout':
      case 'clock_out':
        return StudioPlugType.clockSyncOutput;
    }
    throw McpException.invalidParams(
      'Invalid plugType "$raw". Valid values: ${StudioPlugType.values.map((e) => e.name).join(", ")}.',
    );
  }

  DecodedWav decodePcm16Wav(Uint8List bytes, String label) {
    if (bytes.lengthInBytes < 44) {
      throw McpException.acousticError(
        'WAV file "$label" is too short to contain a valid RIFF header.',
      );
    }
    final data = ByteData.sublistView(bytes);
    final riff = String.fromCharCodes(bytes.sublist(0, 4));
    final wave = String.fromCharCodes(bytes.sublist(8, 12));
    if (riff != 'RIFF' || wave != 'WAVE') {
      throw McpException.acousticError(
        'File "$label" is not a valid RIFF/WAVE container.',
      );
    }

    int offset = 12;
    int numChannels = 1;
    int sampleRate = 44100;
    int bitsPerSample = 16;
    int dataOffset = -1;
    int dataSize = 0;

    while (offset + 8 <= bytes.lengthInBytes) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = data.getUint32(offset + 4, Endian.little);
      final chunkStart = offset + 8;
      if (chunkStart + chunkSize > bytes.lengthInBytes) {
        break;
      }
      if (chunkId == 'fmt ' && chunkSize >= 16) {
        final audioFormat = data.getUint16(chunkStart, Endian.little);
        if (audioFormat != 1) {
          throw McpException.acousticError(
            'Unsupported WAV audio format ($audioFormat) in "$label". Only PCM (1) is supported.',
          );
        }
        numChannels = data.getUint16(chunkStart + 2, Endian.little);
        sampleRate = data.getUint32(chunkStart + 4, Endian.little);
        bitsPerSample = data.getUint16(chunkStart + 14, Endian.little);
      } else if (chunkId == 'data') {
        dataOffset = chunkStart;
        dataSize = chunkSize;
        break;
      }
      offset = chunkStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (dataOffset < 0 || bitsPerSample != 16 || numChannels < 1) {
      throw McpException.acousticError(
        'Unsupported WAV layout in "$label" (requires 16-bit PCM mono or stereo).',
      );
    }

    final frameSize = numChannels * 2;
    final frameCount = dataSize ~/ frameSize;
    final left = Float32List(frameCount);
    final right = Float32List(frameCount);

    for (var i = 0; i < frameCount; i++) {
      final base = dataOffset + (i * frameSize);
      final lSample = data.getInt16(base, Endian.little) / 32768.0;
      left[i] = lSample;
      if (numChannels >= 2) {
        right[i] = data.getInt16(base + 2, Endian.little) / 32768.0;
      } else {
        right[i] = lSample;
      }
    }

    return DecodedWav(sampleRate: sampleRate, left: left, right: right);
  }

  Uint8List encodePcm16StereoWav(
    Float32List left,
    Float32List right,
    int sampleRate,
  ) {
    final frames = left.length < right.length ? left.length : right.length;
    const channels = 2;
    const bitsPerSample = 16;
    const bytesPerSample = bitsPerSample ~/ 8;
    final dataSize = frames * channels * bytesPerSample;
    final totalSize = 44 + dataSize;
    final out = Uint8List(totalSize);
    final bd = ByteData.sublistView(out);

    out.setRange(0, 4, 'RIFF'.codeUnits);
    bd.setUint32(4, 36 + dataSize, Endian.little);
    out.setRange(8, 12, 'WAVE'.codeUnits);
    out.setRange(12, 16, 'fmt '.codeUnits);
    bd.setUint32(16, 16, Endian.little);
    bd.setUint16(20, 1, Endian.little); // PCM
    bd.setUint16(22, channels, Endian.little);
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, sampleRate * channels * bytesPerSample, Endian.little);
    bd.setUint16(32, channels * bytesPerSample, Endian.little);
    bd.setUint16(34, bitsPerSample, Endian.little);
    out.setRange(36, 40, 'data'.codeUnits);
    bd.setUint32(40, dataSize, Endian.little);

    var writeOffset = 44;
    for (var i = 0; i < frames; i++) {
      final l = (left[i].clamp(-1.0, 1.0) * 32767.0).round();
      final r = (right[i].clamp(-1.0, 1.0) * 32767.0).round();
      bd.setInt16(writeOffset, l, Endian.little);
      bd.setInt16(writeOffset + 2, r, Endian.little);
      writeOffset += 4;
    }
    return out;
  }
}
