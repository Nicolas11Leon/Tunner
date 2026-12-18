/// Supported MIDI 1.0 channel voice message types for DJ hardware controllers.
enum DjMidiMessageType {
  noteOn,
  noteOff,
  controlChange,
  pitchBend,
  programChange,
}

/// Relative encoder encoding schemes used by DJ jog wheels and endless knobs.
enum DjMidiRelativeEncoding {
  /// Two's complement: 1..63 = +delta, 65..127 = -(128 - value).
  twosComplement,

  /// Binary offset (64-centered): value - 64 (65 = +1, 63 = -1).
  binaryOffset,

  /// Sign-magnitude (bit 6 = sign): (value & 0x40) != 0 -> -(value & 0x3F).
  signMagnitude,
}

/// Canonical Pure Dart representation of a hardware USB MIDI message.
class DjMidiMessage {
  final DjMidiMessageType type;

  /// Zero-based MIDI channel (0..15, corresponding to MIDI Ch 1..16).
  final int channel;

  /// First data byte (note number 0..127, CC number 0..127, or pitch-bend LSB).
  final int data1;

  /// Second data byte (velocity 0..127, CC value 0..127, or pitch-bend MSB).
  final int data2;

  /// Source or target MIDI device identifier.
  final String deviceId;

  /// Optional 14-bit resolution value (0..16383) for PitchBend or paired CC.
  final int? value14Bit;

  const DjMidiMessage({
    required this.type,
    required this.channel,
    required this.data1,
    this.data2 = 0,
    this.deviceId = 'default',
    this.value14Bit,
  });

  /// Parses raw MIDI 1.0 channel voice bytes into a [DjMidiMessage].
  ///
  /// Returns `null` for unsupported, system-realtime, or malformed packets.
  static DjMidiMessage? fromBytes(
    List<int> bytes, {
    String deviceId = 'default',
  }) {
    if (bytes.length < 2) return null;
    final status = bytes[0] & 0xFF;
    if (status < 0x80 || status >= 0xF0) return null;

    final command = status & 0xF0;
    final channel = status & 0x0F;
    final d1 = bytes[1] & 0x7F;
    final d2 = bytes.length >= 3 ? (bytes[2] & 0x7F) : 0;

    switch (command) {
      case 0x80:
        return DjMidiMessage(
          type: DjMidiMessageType.noteOff,
          channel: channel,
          data1: d1,
          data2: d2,
          deviceId: deviceId,
        );
      case 0x90:
        return DjMidiMessage(
          type: d2 == 0 ? DjMidiMessageType.noteOff : DjMidiMessageType.noteOn,
          channel: channel,
          data1: d1,
          data2: d2,
          deviceId: deviceId,
        );
      case 0xB0:
        return DjMidiMessage(
          type: DjMidiMessageType.controlChange,
          channel: channel,
          data1: d1,
          data2: d2,
          deviceId: deviceId,
        );
      case 0xC0:
        return DjMidiMessage(
          type: DjMidiMessageType.programChange,
          channel: channel,
          data1: d1,
          deviceId: deviceId,
        );
      case 0xE0:
        final combined = (d2 << 7) | d1;
        return DjMidiMessage(
          type: DjMidiMessageType.pitchBend,
          channel: channel,
          data1: d1,
          data2: d2,
          deviceId: deviceId,
          value14Bit: combined,
        );
      default:
        return null;
    }
  }

  /// Canonical control identifier independent of note velocity or CC value.
  ///
  /// Note On and Note Off share the same control key (`midi:chX:note:N`) so
  /// press/release transitions match the same pad/button binding.
  String get controlKey {
    final ch = channel.clamp(0, 15) + 1;
    switch (type) {
      case DjMidiMessageType.noteOn:
      case DjMidiMessageType.noteOff:
        return 'midi:ch$ch:note:${data1.clamp(0, 127)}';
      case DjMidiMessageType.controlChange:
        return 'midi:ch$ch:cc:${data1.clamp(0, 127)}';
      case DjMidiMessageType.pitchBend:
        return 'midi:ch$ch:pb';
      case DjMidiMessageType.programChange:
        return 'midi:ch$ch:pc:${data1.clamp(0, 127)}';
    }
  }

  /// Human-readable label for UI badges and MIDI Learn feedback.
  String get displayLabel {
    final ch = channel.clamp(0, 15) + 1;
    switch (type) {
      case DjMidiMessageType.noteOn:
      case DjMidiMessageType.noteOff:
        return 'CH$ch NOTE $data1';
      case DjMidiMessageType.controlChange:
        return 'CH$ch CC $data1';
      case DjMidiMessageType.pitchBend:
        return 'CH$ch PB';
      case DjMidiMessageType.programChange:
        return 'CH$ch PC $data1';
    }
  }

  /// Normalized unipolar value in `[0.0, 1.0]`.
  double get normalizedValue {
    if (type == DjMidiMessageType.noteOff) return 0.0;
    if (value14Bit != null) {
      return (value14Bit!.clamp(0, 16383) / 16383.0).clamp(0.0, 1.0);
    }
    return (data2.clamp(0, 127) / 127.0).clamp(0.0, 1.0);
  }

  /// Normalized bipolar value in `[-1.0, 1.0]`.
  double get bipolarValue {
    if (value14Bit != null) {
      final raw = value14Bit!.clamp(0, 16383);
      return ((raw - 8192) / 8191.0).clamp(-1.0, 1.0);
    }
    final raw = data2.clamp(0, 127);
    return ((raw - 64) / 63.0).clamp(-1.0, 1.0);
  }

  /// Computes signed relative encoder delta from a 7-bit CC value.
  int relativeEncoderDelta({
    DjMidiRelativeEncoding encoding = DjMidiRelativeEncoding.twosComplement,
  }) {
    final v = data2.clamp(0, 127);
    switch (encoding) {
      case DjMidiRelativeEncoding.twosComplement:
        if (v == 0 || v == 64) return 0;
        return v < 64 ? v : v - 128;
      case DjMidiRelativeEncoding.binaryOffset:
        return v - 64;
      case DjMidiRelativeEncoding.signMagnitude:
        final mag = v & 0x3F;
        return (v & 0x40) != 0 ? -mag : mag;
    }
  }

  /// Encodes this message into raw MIDI 1.0 bytes for hardware LED feedback.
  List<int> toBytes() {
    final ch = channel.clamp(0, 15);
    switch (type) {
      case DjMidiMessageType.noteOff:
        return [0x80 | ch, data1 & 0x7F, data2 & 0x7F];
      case DjMidiMessageType.noteOn:
        return [0x90 | ch, data1 & 0x7F, data2 & 0x7F];
      case DjMidiMessageType.controlChange:
        return [0xB0 | ch, data1 & 0x7F, data2 & 0x7F];
      case DjMidiMessageType.programChange:
        return [0xC0 | ch, data1 & 0x7F];
      case DjMidiMessageType.pitchBend:
        final raw14 = value14Bit?.clamp(0, 16383) ?? ((data2 << 7) | data1);
        return [0xE0 | ch, raw14 & 0x7F, (raw14 >> 7) & 0x7F];
    }
  }

  /// Parses a canonical [controlKey] (`midi:ch1:note:36`) into a template message.
  static DjMidiMessage? fromControlKey(
    String controlKey, {
    int value = 127,
    String deviceId = 'default',
  }) {
    final parts = controlKey.split(':');
    if (parts.length < 3 || parts[0] != 'midi') return null;
    final chPart = parts[1];
    if (!chPart.startsWith('ch')) return null;
    final chNum = int.tryParse(chPart.substring(2));
    if (chNum == null || chNum < 1 || chNum > 16) return null;
    final channel = chNum - 1;
    final kind = parts[2];

    if (kind == 'pb') {
      final raw14 = (value.clamp(0, 127) * 129).clamp(0, 16383);
      return DjMidiMessage(
        type: DjMidiMessageType.pitchBend,
        channel: channel,
        data1: raw14 & 0x7F,
        data2: (raw14 >> 7) & 0x7F,
        value14Bit: raw14,
        deviceId: deviceId,
      );
    }
    if (parts.length < 4) return null;
    final num = int.tryParse(parts[3]);
    if (num == null || num < 0 || num > 127) return null;

    switch (kind) {
      case 'note':
        return DjMidiMessage(
          type: value == 0
              ? DjMidiMessageType.noteOff
              : DjMidiMessageType.noteOn,
          channel: channel,
          data1: num,
          data2: value.clamp(0, 127),
          deviceId: deviceId,
        );
      case 'cc':
        return DjMidiMessage(
          type: DjMidiMessageType.controlChange,
          channel: channel,
          data1: num,
          data2: value.clamp(0, 127),
          deviceId: deviceId,
        );
      case 'pc':
        return DjMidiMessage(
          type: DjMidiMessageType.programChange,
          channel: channel,
          data1: num,
          deviceId: deviceId,
        );
      default:
        return null;
    }
  }
}
