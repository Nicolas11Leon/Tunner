import 'dart:math' as math;
import 'dart:typed_data';

import 'offline_score_wav_renderer.dart';
import 'polyphonic/polyphonic_voice_pool.dart';
import 'sf2/i_soundfont_synthesizer_service.dart';

/// Renderizador Pure Dart de secuencias Standard MIDI File (SMF Tipo 0/1/2)
/// hacia audio estereo real usando [OfflineScoreWavRenderer], sesiones
/// dedicadas TinySoundFont / SoundFont SF2 o pool polifonico aislado.
class MidiSmfRenderer {
  static const int _defaultPpq = 480;
  static const int _defaultMicrosecondsPerQuarter = 500000; // 120 BPM
  static const int _percussionChannel = 9;
  static const int _percussionBank = 128;

  const MidiSmfRenderer();

  /// Verifica si [bytes] contiene una cabecera SMF valida (`MThd`).
  static bool isSmfMidiBytes(Uint8List? bytes) {
    if (bytes == null || bytes.length < 14) return false;
    return bytes[0] == 0x4D &&
        bytes[1] == 0x54 &&
        bytes[2] == 0x68 &&
        bytes[3] == 0x64;
  }

  /// Extrae todos los eventos [OfflineNoteEvent] de un archivo SMF respetando
  /// tempo map (`0xFF 0x51`), cambios de programa (`0xC0`), seleccion de banco
  /// (`CC 0`), paneo (`CC 10`) y percusion en canal 9 (banco 128).
  static ({List<OfflineNoteEvent> events, double durationSeconds})
  extractMidiEvents(Uint8List midiBytes, {double fallbackBpm = 120.0}) {
    if (!isSmfMidiBytes(midiBytes)) {
      return (events: const <OfflineNoteEvent>[], durationSeconds: 0.0);
    }

    final view = ByteData.sublistView(midiBytes);
    final int headerLength = view.getUint32(4);
    final int numTracks = view.getUint16(10);
    final int rawDivision = view.getUint16(12);
    final int ppq = ((rawDivision & 0x8000) == 0 && rawDivision > 0)
        ? rawDivision
        : _defaultPpq;

    final double safeFallbackBpm = fallbackBpm.isFinite && fallbackBpm > 0
        ? fallbackBpm.clamp(20.0, 300.0)
        : 120.0;
    final int defaultUsPerQuarter = (60000000.0 / safeFallbackBpm).round();

    final tempoChanges = <_MidiTempoChange>[
      _MidiTempoChange(tick: 0, usPerQuarter: defaultUsPerQuarter),
    ];
    final rawNotes = <_RawSmfNote>[];
    int maxTickOverall = 0;

    int offset = 8 + headerLength;
    for (int t = 0; t < numTracks && offset + 8 <= midiBytes.length; t++) {
      final isMTrk =
          midiBytes[offset] == 0x4D &&
          midiBytes[offset + 1] == 0x54 &&
          midiBytes[offset + 2] == 0x72 &&
          midiBytes[offset + 3] == 0x6B;
      final int trackLength = view.getUint32(offset + 4);
      offset += 8;
      final int trackEnd = (offset + trackLength).clamp(0, midiBytes.length);

      if (!isMTrk) {
        offset = trackEnd;
        continue;
      }

      int cursor = offset;
      int absTick = 0;
      int runningStatus = 0;

      final List<int> channelProgram = List<int>.filled(16, 0);
      final List<int> channelBankMsb = List<int>.filled(16, 0);
      final List<double> channelPan = List<double>.filled(16, 0.0);
      final Map<int, _ActiveSmfNote> activeNotes = <int, _ActiveSmfNote>{};

      while (cursor < trackEnd) {
        final delta = _readVlq(midiBytes, cursor, trackEnd);
        absTick += delta.value;
        cursor = delta.nextOffset;
        if (absTick > maxTickOverall) {
          maxTickOverall = absTick;
        }
        if (cursor >= trackEnd) break;

        int status = midiBytes[cursor];
        if (status < 0x80) {
          if (runningStatus == 0) break;
          status = runningStatus;
        } else {
          cursor++;
          runningStatus = status >= 0xF0 ? 0 : status;
        }

        if (status == 0xFF) {
          if (cursor >= trackEnd) break;
          final int metaType = midiBytes[cursor++];
          final len = _readVlq(midiBytes, cursor, trackEnd);
          cursor = len.nextOffset;
          final int dataEnd = (cursor + len.value).clamp(0, trackEnd);
          if (metaType == 0x51 && dataEnd - cursor >= 3) {
            final int us =
                (midiBytes[cursor] << 16) |
                (midiBytes[cursor + 1] << 8) |
                midiBytes[cursor + 2];
            if (us > 0) {
              tempoChanges.add(
                _MidiTempoChange(tick: absTick, usPerQuarter: us),
              );
            }
          }
          cursor = dataEnd;
          continue;
        }

        if (status == 0xF0 || status == 0xF7) {
          final len = _readVlq(midiBytes, cursor, trackEnd);
          cursor = (len.nextOffset + len.value).clamp(0, trackEnd);
          continue;
        }

        final int eventType = status & 0xF0;
        final int ch = status & 0x0F;

        if (eventType == 0x90 || eventType == 0x80) {
          if (cursor + 1 >= trackEnd) break;
          final int pitch = midiBytes[cursor++] & 0x7F;
          final int velocity = midiBytes[cursor++] & 0x7F;
          final int key = (ch << 8) | pitch;
          final bool isNoteOn = eventType == 0x90 && velocity > 0;

          if (isNoteOn) {
            final prev = activeNotes.remove(key);
            if (prev != null && absTick > prev.startTick) {
              rawNotes.add(
                _RawSmfNote(
                  startTick: prev.startTick,
                  endTick: absTick,
                  pitch: pitch,
                  velocity: prev.velocity,
                  program: prev.program,
                  bank: prev.bank,
                  pan: prev.pan,
                ),
              );
            }
            activeNotes[key] = _ActiveSmfNote(
              startTick: absTick,
              velocity: velocity,
              program: channelProgram[ch],
              bank: ch == _percussionChannel
                  ? _percussionBank
                  : channelBankMsb[ch],
              pan: channelPan[ch],
            );
          } else {
            final prev = activeNotes.remove(key);
            if (prev != null) {
              final int endTick = math.max(prev.startTick + 1, absTick);
              rawNotes.add(
                _RawSmfNote(
                  startTick: prev.startTick,
                  endTick: endTick,
                  pitch: pitch,
                  velocity: prev.velocity,
                  program: prev.program,
                  bank: prev.bank,
                  pan: prev.pan,
                ),
              );
            }
          }
        } else if (eventType == 0xC0) {
          if (cursor < trackEnd) {
            channelProgram[ch] = midiBytes[cursor++] & 0x7F;
          }
        } else if (eventType == 0xD0) {
          if (cursor < trackEnd) cursor++;
        } else if (eventType == 0xB0) {
          if (cursor + 1 >= trackEnd) break;
          final int cc = midiBytes[cursor++] & 0x7F;
          final int val = midiBytes[cursor++] & 0x7F;
          if (cc == 0) {
            channelBankMsb[ch] = val;
          } else if (cc == 10) {
            channelPan[ch] = ((val - 64.0) / 64.0).clamp(-1.0, 1.0);
          } else if (cc == 120 || cc == 123) {
            for (final entry in activeNotes.entries.toList()) {
              if ((entry.key >> 8) == ch) {
                final prev = activeNotes.remove(entry.key)!;
                final int endTick = math.max(prev.startTick + 1, absTick);
                rawNotes.add(
                  _RawSmfNote(
                    startTick: prev.startTick,
                    endTick: endTick,
                    pitch: entry.key & 0x7F,
                    velocity: prev.velocity,
                    program: prev.program,
                    bank: prev.bank,
                    pan: prev.pan,
                  ),
                );
              }
            }
          }
        } else if (eventType == 0xA0 || eventType == 0xE0) {
          if (cursor + 1 >= trackEnd) break;
          cursor += 2;
        }
      }

      // Cerrar notas colgadas al final de la pista
      for (final entry in activeNotes.entries) {
        final prev = entry.value;
        final int endTick = math.max(prev.startTick + (ppq ~/ 4), absTick);
        if (endTick > maxTickOverall) maxTickOverall = endTick;
        rawNotes.add(
          _RawSmfNote(
            startTick: prev.startTick,
            endTick: endTick,
            pitch: entry.key & 0x7F,
            velocity: prev.velocity,
            program: prev.program,
            bank: prev.bank,
            pan: prev.pan,
          ),
        );
      }

      offset = trackEnd;
    }

    // Si el archivo SMF incluye un SetTempo en tick 0, prevalece sobre el fallback.
    final bool hasExplicitTick0Tempo = tempoChanges
        .skip(1)
        .any((t) => t.tick == 0);
    final List<_MidiTempoChange> sortedTempos = hasExplicitTick0Tempo
        ? tempoChanges.skip(1).toList()
        : tempoChanges;
    sortedTempos.sort((a, b) => a.tick.compareTo(b.tick));
    if (sortedTempos.isEmpty) {
      sortedTempos.add(
        const _MidiTempoChange(
          tick: 0,
          usPerQuarter: _defaultMicrosecondsPerQuarter,
        ),
      );
    }

    double ticksToSeconds(int targetTick) {
      if (targetTick <= 0) return 0.0;
      double totalSec = 0.0;
      int currentTick = 0;
      int currentUsPerQuarter = sortedTempos.first.usPerQuarter;
      for (final tc in sortedTempos) {
        if (tc.tick <= currentTick) {
          currentUsPerQuarter = tc.usPerQuarter;
          continue;
        }
        if (tc.tick >= targetTick) break;
        final int deltaTicks = tc.tick - currentTick;
        totalSec += (deltaTicks / ppq) * (currentUsPerQuarter / 1000000.0);
        currentTick = tc.tick;
        currentUsPerQuarter = tc.usPerQuarter;
      }
      final int remTicks = targetTick - currentTick;
      if (remTicks > 0) {
        totalSec += (remTicks / ppq) * (currentUsPerQuarter / 1000000.0);
      }
      return totalSec;
    }

    final events = <OfflineNoteEvent>[];
    double maxEndSeconds = ticksToSeconds(maxTickOverall);
    for (final note in rawNotes) {
      final double startSec = ticksToSeconds(note.startTick);
      final double endSec = ticksToSeconds(note.endTick);
      final double durSec = math.max(0.03, endSec - startSec);
      if (startSec + durSec > maxEndSeconds) {
        maxEndSeconds = startSec + durSec;
      }
      events.add(
        OfflineNoteEvent(
          startSeconds: startSec,
          durationSeconds: durSec,
          midiPitch: note.pitch,
          velocity: note.velocity,
          patch: note.program,
          bank: note.bank,
          pan: note.pan,
        ),
      );
    }

    return (events: events, durationSeconds: math.max(0.1, maxEndSeconds));
  }

  /// Renderiza bytes SMF [midiBytes] a un [StereoRenderBuffer] normalizado en
  /// `[-1.0, 1.0]` utilizando sesion dedicada SoundFont/TinySoundFont si esta
  /// disponible, o sintesis polifonica/aditiva de respaldo por programa/banco.
  StereoRenderBuffer renderMidiToStereo({
    required Uint8List midiBytes,
    int sampleRate = OfflineScoreWavRenderer.defaultSampleRate,
    double fallbackBpm = 120.0,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
    OfflineScoreWavRenderer scoreRenderer = const OfflineScoreWavRenderer(),
  }) {
    final extracted = extractMidiEvents(midiBytes, fallbackBpm: fallbackBpm);
    final int safeRate = sampleRate > 0 ? sampleRate : 44100;
    final int totalSamples = math.max(
      1,
      (extracted.durationSeconds * safeRate).ceil(),
    );

    if (extracted.events.isEmpty) {
      return StereoRenderBuffer(
        left: Float64List(totalSamples),
        right: Float64List(totalSamples),
        sampleRate: safeRate,
      );
    }

    if (soundFontService is IOfflineRenderCapableSoundFontService &&
        soundFontService.hasNativeSoundFontBackend) {
      final session = soundFontService.createDedicatedOfflineSession(
        sampleRate: safeRate,
      );
      if (session != null) {
        try {
          return scoreRenderer.renderEventsWithSession(
            session: session,
            events: extracted.events,
            totalSamples: totalSamples,
            defaultBank: 0,
            defaultPatch: 0,
          );
        } finally {
          session.dispose();
        }
      }
    }

    final monoScaled = scoreRenderer.renderEventsSamples(
      events: extracted.events,
      totalSamples: totalSamples,
      sampleRate: safeRate,
      soundFontService: soundFontService,
      polyphonicPool: polyphonicPool,
    );

    final outL = Float64List(totalSamples);
    final outR = Float64List(totalSamples);
    const double invLegacyScale = 1.0 / 32768.0;
    for (int i = 0; i < totalSamples; i++) {
      final double v = (monoScaled[i] * invLegacyScale).clamp(-1.0, 1.0);
      outL[i] = v;
      outR[i] = v;
    }
    return StereoRenderBuffer(left: outL, right: outR, sampleRate: safeRate);
  }

  static _MidiVlq _readVlq(Uint8List bytes, int offset, int limit) {
    int value = 0;
    int cursor = offset;
    for (int i = 0; i < 4 && cursor < limit; i++) {
      final int b = bytes[cursor++];
      value = (value << 7) | (b & 0x7F);
      if ((b & 0x80) == 0) break;
    }
    return _MidiVlq(value, cursor);
  }
}

class _MidiVlq {
  final int value;
  final int nextOffset;
  const _MidiVlq(this.value, this.nextOffset);
}

class _MidiTempoChange {
  final int tick;
  final int usPerQuarter;
  const _MidiTempoChange({required this.tick, required this.usPerQuarter});
}

class _ActiveSmfNote {
  final int startTick;
  final int velocity;
  final int program;
  final int bank;
  final double pan;

  const _ActiveSmfNote({
    required this.startTick,
    required this.velocity,
    required this.program,
    required this.bank,
    required this.pan,
  });
}

class _RawSmfNote {
  final int startTick;
  final int endTick;
  final int pitch;
  final int velocity;
  final int program;
  final int bank;
  final double pan;

  const _RawSmfNote({
    required this.startTick,
    required this.endTick,
    required this.pitch,
    required this.velocity,
    required this.program,
    required this.bank,
    required this.pan,
  });
}
