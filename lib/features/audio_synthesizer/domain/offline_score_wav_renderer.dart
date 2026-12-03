import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/domain/theory/theory.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../universal_importer/domain/canonical_midi_exporter.dart';
import 'polyphonic/polyphonic_voice_pool.dart';
import 'sf2/i_soundfont_synthesizer_service.dart';
import 'sf2/sf2_models.dart';
import 'sf2/sf2_wavetable_oscillator.dart';

/// Sesion de sintesis estereo aislada y desechable para renderizado offline.
///
/// Garantiza que el renderizado offline opere sobre un pool dedicado sin alterar
/// el estado, voces activas ni frecuencia de muestreo del motor en vivo.
abstract class IOfflineSynthPoolSession {
  int get sampleRate;
  bool hasPreset({required int bank, required int preset});
  void noteOn({
    required int bank,
    required int preset,
    required int midiKey,
    required double velocity,
  });
  void noteOff({required int bank, required int preset, required int midiKey});
  void reset();
  void renderStereoBlock({
    required Float64List leftOut,
    required Float64List rightOut,
    required int frameCount,
  });
  void dispose();
}

/// Extension de dominio puro para servicios SoundFont capaces de instanciar
/// sesiones offline dedicadas (por ejemplo TinySoundFont nativo).
abstract class IOfflineRenderCapableSoundFontService
    implements ISoundFontSynthesizerService {
  bool get hasNativeSoundFontBackend;
  IOfflineSynthPoolSession? createDedicatedOfflineSession({
    required int sampleRate,
    int maxVoices = 64,
  });
}

/// Buffer estereo planar normalizado en `[-1.0, 1.0]`.
class StereoRenderBuffer {
  final Float64List left;
  final Float64List right;
  final int sampleRate;

  const StereoRenderBuffer({
    required this.left,
    required this.right,
    required this.sampleRate,
  });

  int get frameCount => math.min(left.length, right.length);
}

/// Resultado de renderizado estereo para una [Part] individual de [FullSongScore].
class FullSongPartRenderResult {
  final Part part;
  final StereoRenderBuffer stereo;
  final Uint8List wavBytes;
  final int eventCount;

  const FullSongPartRenderResult({
    required this.part,
    required this.stereo,
    required this.wavBytes,
    required this.eventCount,
  });
}

/// Resultado consolidado del renderizado offline de un [FullSongScore].
class FullSongRenderResult {
  final List<FullSongPartRenderResult> partStems;
  final StereoRenderBuffer masterStereo;
  final Uint8List masterWavBytes;
  final double durationSeconds;

  const FullSongRenderResult({
    required this.partStems,
    required this.masterStereo,
    required this.masterWavBytes,
    required this.durationSeconds,
  });
}

/// Evento de nota determinista para renderizado offline multi-nota / polifonico.
class OfflineNoteEvent {
  final double startSeconds;
  final double durationSeconds;
  final int midiPitch;
  final int velocity;
  final int? patch;
  final int bank;
  final double pan;
  final String? partId;

  const OfflineNoteEvent({
    required this.startSeconds,
    required this.durationSeconds,
    required this.midiPitch,
    this.velocity = 100,
    this.patch,
    this.bank = 0,
    this.pan = 0.0,
    this.partId,
  });
}

/// Renderizador offline multipista y multi-nota en Pure Dart para partituras y secuencias MIDI.
///
/// Soporta motores unificados con aislamiento estricto del pool en vivo:
/// 1. Sesion dedicada del banco SoundFont nativo (`IOfflineRenderCapableSoundFontService` / TinySoundFont).
/// 2. Banco SoundFont Pure Dart (`ISoundFontSynthesizerService`) mediante interpolacion Hermite-4.
/// 3. Copia aislada del motor polifonico sustractivo (`PolyphonicVoicePool.cloneIsolated`).
/// 4. Fallback aditivo armonico / percusivo puro cuando no hay banco SF2 ni pool configurado.
class OfflineScoreWavRenderer {
  static const int defaultSampleRate = 44100;
  static const int ticksPerBeat = 4;
  static const int _renderBlockSize = 1024;
  static const double _legacyScale = 32768.0;

  final Sf2WavetableOscillator _sf2Oscillator;

  const OfflineScoreWavRenderer({
    Sf2WavetableOscillator sf2Oscillator = const Sf2WavetableOscillator(),
  }) : _sf2Oscillator = sf2Oscillator;

  /// Extrae todos los eventos sonoros de una partitura [HierarchicalScore] a [bpm].
  static List<OfflineNoteEvent> extractScoreEvents({
    required HierarchicalScore score,
    required int bpm,
    int velocity = 100,
    int? patch,
    int bank = 0,
    double pan = 0.0,
    TempoMap? tempoMap,
  }) {
    if (score.measures.isEmpty) return const [];
    final safeBpm = bpm.clamp(20, 300);
    final effectiveTempoMap =
        tempoMap ??
        ((score.tempoMap != null && bpm == score.baseBpm)
            ? score.tempoMap!
            : TempoMap.constant(safeBpm.toDouble()));
    final scale = score.tickToPpq960Scale;
    final events = <OfflineNoteEvent>[];
    int currentMeasureStartTick = 0;

    for (final measure in score.measures) {
      final measureScale = measure.ticksPerQuarter == ppq
          ? 1
          : (ppq ~/
                (measure.ticksPerQuarter > 0
                    ? measure.ticksPerQuarter
                    : score.ticksPerQuarter));
      for (final note in measure.notes) {
        final isRest =
            note.isRest ||
            note.noteName == '--' ||
            note.noteName.toLowerCase() == 'rest' ||
            note.noteName.isEmpty;
        if (isRest) continue;

        final midiPitch = CanonicalMidiExporter.noteNameToMidiPitch(
          note.noteName,
        );
        final absStart960 =
            (currentMeasureStartTick * scale) + (note.startTick * measureScale);
        final absEnd960 = absStart960 + (note.durationTicks * measureScale);
        final startSec = ticksToMs(absStart960, effectiveTempoMap) / 1000.0;
        final endSec = ticksToMs(absEnd960, effectiveTempoMap) / 1000.0;
        final durationSec = math.max(0.02, endSec - startSec);
        events.add(
          OfflineNoteEvent(
            startSeconds: startSec,
            durationSeconds: durationSec,
            midiPitch: midiPitch,
            velocity: velocity,
            patch: patch,
            bank: bank,
            pan: pan,
          ),
        );
      }
      currentMeasureStartTick += measure.expectedTotalTicks;
    }

    return events;
  }

  /// Extrae los eventos de nota reales de una [Part] perteneciente a [FullSongScore].
  static List<OfflineNoteEvent> extractPartEvents({
    required FullSongScore score,
    required Part part,
    int? bpm,
    TempoMap? tempoMap,
  }) {
    final partMeasures = score.measuresForPart(part);
    if (partMeasures.isEmpty) return const [];

    final resolvedBpm = (bpm ?? score.metadata.initialTempo.round()).clamp(
      20,
      300,
    );
    final effectiveTempoMap =
        tempoMap ?? TempoMap.constant(resolvedBpm.toDouble());
    final int transpositionSemitones = part.isPercussion
        ? 0
        : part.transposition.semitones;
    final int effectiveBank = part.effectiveBank;
    final double effectivePan = part.normalizedPan;

    final events = <OfflineNoteEvent>[];
    int currentMeasureStartTick960 = 0;

    for (final measure in partMeasures) {
      final int measureTicks960 = measure.timeSignature.totalTicks;
      for (final entry in measure.voices.entries) {
        final voiceNotes = entry.value;
        int cursorTick960 = 0;
        for (final note in voiceNotes) {
          if (note.grace) {
            final int? rawMidi = note.effectiveMidiPitch;
            if (rawMidi != null) {
              final int absTick = currentMeasureStartTick960 + cursorTick960;
              final double startSec =
                  ticksToMs(absTick, effectiveTempoMap) / 1000.0;
              events.add(
                OfflineNoteEvent(
                  startSeconds: startSec,
                  durationSeconds: 0.05,
                  midiPitch: (rawMidi + transpositionSemitones).clamp(0, 127),
                  velocity: note.velocity.clamp(1, 127),
                  patch: part.gmProgram,
                  bank: effectiveBank,
                  pan: effectivePan,
                  partId: part.id,
                ),
              );
            }
            continue;
          }

          final int noteTicks = note.ticks;
          final int absStart960 = currentMeasureStartTick960 + cursorTick960;
          final int absEnd960 = absStart960 + noteTicks;
          cursorTick960 += noteTicks;

          final int? rawMidi = note.effectiveMidiPitch;
          if (rawMidi == null) continue;

          final double startSec =
              ticksToMs(absStart960, effectiveTempoMap) / 1000.0;
          final double endSec =
              ticksToMs(absEnd960, effectiveTempoMap) / 1000.0;
          final double durationSec = math.max(0.02, endSec - startSec);

          events.add(
            OfflineNoteEvent(
              startSeconds: startSec,
              durationSeconds: durationSec,
              midiPitch: (rawMidi + transpositionSemitones).clamp(0, 127),
              velocity: note.velocity.clamp(1, 127),
              patch: part.gmProgram,
              bank: effectiveBank,
              pan: effectivePan,
              partId: part.id,
            ),
          );
        }
      }
      currentMeasureStartTick960 += measureTicks960;
    }

    return events;
  }

  /// Calcula la duracion total en segundos de una partitura [HierarchicalScore].
  static double calculateScoreDurationSeconds({
    required HierarchicalScore score,
    required int bpm,
    TempoMap? tempoMap,
  }) {
    if (score.measures.isEmpty) return 2.0;
    final safeBpm = bpm.clamp(20, 300);
    final effectiveTempoMap =
        tempoMap ??
        ((score.tempoMap != null && bpm == score.baseBpm)
            ? score.tempoMap!
            : TempoMap.constant(safeBpm.toDouble()));
    int totalTicks960 = 0;
    for (final measure in score.measures) {
      totalTicks960 += measure.timeSignature.totalTicks960;
    }
    return math.max(1.0, ticksToMs(totalTicks960, effectiveTempoMap) / 1000.0);
  }

  /// Calcula la duracion total en segundos de un [FullSongScore].
  static double calculateFullSongDurationSeconds({
    required FullSongScore score,
    int? bpm,
    TempoMap? tempoMap,
  }) {
    final resolvedBpm = (bpm ?? score.metadata.initialTempo.round()).clamp(
      20,
      300,
    );
    final effectiveTempoMap =
        tempoMap ?? TempoMap.constant(resolvedBpm.toDouble());

    int maxTicks960 = 0;
    for (final part in score.parts) {
      final measures = score.measuresForPart(part);
      int partTicks = 0;
      for (final m in measures) {
        partTicks += m.timeSignature.totalTicks;
      }
      if (partTicks > maxTicks960) {
        maxTicks960 = partTicks;
      }
    }
    if (maxTicks960 == 0 && score.measures.isNotEmpty) {
      for (final m in score.measures) {
        maxTicks960 += m.timeSignature.totalTicks;
      }
    }
    if (maxTicks960 == 0) return 2.0;
    return math.max(1.0, ticksToMs(maxTicks960, effectiveTempoMap) / 1000.0);
  }

  /// Calcula ganancias estereo de potencia constante para [pan] en `[-1.0, 1.0]`.
  static ({double leftGain, double rightGain}) equalPowerPanGains(double pan) {
    final double clamped = pan.isFinite ? pan.clamp(-1.0, 1.0) : 0.0;
    final double normalized = (clamped + 1.0) * 0.5;
    final double theta = normalized * (math.pi * 0.5);
    return (leftGain: math.cos(theta), rightGain: math.sin(theta));
  }

  /// Renderiza una partitura [HierarchicalScore] en muestras Float64 (escala PCM 16-bit).
  Float64List renderScoreSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = defaultSampleRate,
    int? totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final durationSeconds = calculateScoreDurationSeconds(
      score: score,
      bpm: bpm,
    );
    final targetSamples =
        totalSamples ?? (durationSeconds * sampleRate).round();
    if (score.measures.isEmpty || targetSamples <= 0) {
      return Float64List(math.max(0, targetSamples));
    }

    final events = extractScoreEvents(score: score, bpm: bpm, patch: sf2Patch);

    return renderEventsSamples(
      events: events,
      totalSamples: targetSamples,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      soundFontService: soundFontService,
      sf2Patch: sf2Patch,
      polyphonicPool: polyphonicPool,
    );
  }

  /// Renderiza una lista arbitraria de [OfflineNoteEvent] a muestras Float64 (escala PCM 16-bit).
  Float64List renderEventsSamples({
    required List<OfflineNoteEvent> events,
    required int totalSamples,
    int sampleRate = defaultSampleRate,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final buffer = Float64List(math.max(0, totalSamples));
    if (events.isEmpty || totalSamples <= 0) return buffer;

    final safeA4 = (a4Ref > 20.0 && a4Ref.isFinite) ? a4Ref : 440.0;

    if (soundFontService is IOfflineRenderCapableSoundFontService &&
        soundFontService.hasNativeSoundFontBackend) {
      final session = soundFontService.createDedicatedOfflineSession(
        sampleRate: sampleRate,
      );
      if (session != null) {
        try {
          final stereo = renderEventsWithSession(
            session: session,
            events: events,
            totalSamples: totalSamples,
            defaultPatch: sf2Patch ?? soundFontService.activePatch,
          );
          for (int i = 0; i < totalSamples; i++) {
            buffer[i] =
                ((stereo.left[i] + stereo.right[i]) * 0.5) * _legacyScale;
          }
          return buffer;
        } finally {
          session.dispose();
        }
      }
    }

    final bool canUseSf2 =
        soundFontService != null &&
        soundFontService.activeSoundFont.sampleHeaders.isNotEmpty &&
        soundFontService.activeSoundFont.presets.isNotEmpty;

    if (canUseSf2) {
      _renderEventsWithSoundFont(
        buffer: buffer,
        events: events,
        sampleRate: sampleRate,
        a4Ref: safeA4,
        soundFont: soundFontService.activeSoundFont,
        defaultPatch: sf2Patch ?? soundFontService.activePatch,
      );
      return buffer;
    }

    if (polyphonicPool != null) {
      _renderEventsWithVoicePool(
        buffer: buffer,
        events: events,
        sampleRate: sampleRate,
        a4Ref: safeA4,
        pool: polyphonicPool,
      );
      return buffer;
    }

    _renderEventsAdditiveFallback(
      buffer: buffer,
      events: events,
      sampleRate: sampleRate,
      a4Ref: safeA4,
    );
    return buffer;
  }

  /// Renderiza un conjunto de eventos en una sesion aislada [IOfflineSynthPoolSession]
  /// devolviendo un [StereoRenderBuffer] planar normalizado en `[-1.0, 1.0]`.
  StereoRenderBuffer renderEventsWithSession({
    required IOfflineSynthPoolSession session,
    required List<OfflineNoteEvent> events,
    required int totalSamples,
    int defaultBank = 0,
    int defaultPatch = 0,
  }) {
    final safeTotal = math.max(0, totalSamples);
    final outLeft = Float64List(safeTotal);
    final outRight = Float64List(safeTotal);
    if (events.isEmpty || safeTotal == 0) {
      return StereoRenderBuffer(
        left: outLeft,
        right: outRight,
        sampleRate: session.sampleRate,
      );
    }

    session.reset();
    final int sr = session.sampleRate;
    final timeline = <_ScheduledVoiceAction>[];
    for (final e in events) {
      final int startSample = (e.startSeconds * sr).round().clamp(0, safeTotal);
      final int endSample = ((e.startSeconds + e.durationSeconds) * sr)
          .round()
          .clamp(startSample, safeTotal);
      final int bank = e.bank;
      final int preset = e.patch ?? defaultPatch;
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: startSample,
          isNoteOn: true,
          midiPitch: e.midiPitch.clamp(0, 127),
          velocity: (e.velocity / 127.0).clamp(0.05, 1.0),
          bank: bank,
          preset: preset,
        ),
      );
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: endSample,
          isNoteOn: false,
          midiPitch: e.midiPitch.clamp(0, 127),
          velocity: 0.0,
          bank: bank,
          preset: preset,
        ),
      );
    }

    timeline.sort((a, b) {
      final cmp = a.sampleIndex.compareTo(b.sampleIndex);
      if (cmp != 0) return cmp;
      if (a.isNoteOn == b.isNoteOn) return 0;
      return a.isNoteOn ? 1 : -1;
    });

    final blockLeft = Float64List(_renderBlockSize);
    final blockRight = Float64List(_renderBlockSize);
    int cursor = 0;
    int actionIdx = 0;

    while (cursor < safeTotal) {
      while (actionIdx < timeline.length &&
          timeline[actionIdx].sampleIndex <= cursor) {
        final action = timeline[actionIdx++];
        if (action.isNoteOn) {
          session.noteOn(
            bank: action.bank,
            preset: action.preset,
            midiKey: action.midiPitch,
            velocity: action.velocity,
          );
        } else {
          session.noteOff(
            bank: action.bank,
            preset: action.preset,
            midiKey: action.midiPitch,
          );
        }
      }

      final int nextEventSample = actionIdx < timeline.length
          ? timeline[actionIdx].sampleIndex
          : safeTotal;
      final int target = math.min(nextEventSample, safeTotal);
      int remaining = target - cursor;
      if (remaining <= 0) {
        if (actionIdx >= timeline.length) break;
        continue;
      }

      while (remaining > 0) {
        final int chunkLen = math.min(remaining, _renderBlockSize);
        session.renderStereoBlock(
          leftOut: blockLeft,
          rightOut: blockRight,
          frameCount: chunkLen,
        );
        for (int i = 0; i < chunkLen; i++) {
          outLeft[cursor + i] = blockLeft[i];
          outRight[cursor + i] = blockRight[i];
        }
        cursor += chunkLen;
        remaining -= chunkLen;
      }
    }

    return StereoRenderBuffer(left: outLeft, right: outRight, sampleRate: sr);
  }

  /// Renderiza una [Part] individual a un buffer estereo normalizado `[-1.0, 1.0]`
  /// aplicando su programa GM real, banco real (`0` o `128`) y paneo estereo real.
  StereoRenderBuffer renderPartStereoSamples({
    required FullSongScore score,
    required Part part,
    int? bpm,
    int sampleRate = defaultSampleRate,
    int? totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    IOfflineSynthPoolSession? sharedDedicatedSession,
    PolyphonicVoicePool? polyphonicPool,
    bool applyPartVolume = true,
    bool applyPartPan = true,
  }) {
    final double durationSeconds = calculateFullSongDurationSeconds(
      score: score,
      bpm: bpm,
    );
    final int targetSamples = math.max(
      1,
      totalSamples ?? (durationSeconds * sampleRate).round(),
    );
    final events = extractPartEvents(score: score, part: part, bpm: bpm);
    final double safeA4 = (a4Ref > 20.0 && a4Ref.isFinite) ? a4Ref : 440.0;

    late StereoRenderBuffer rawStereo;
    IOfflineSynthPoolSession? ownedSession;

    try {
      IOfflineSynthPoolSession? session = sharedDedicatedSession;
      if (session == null &&
          soundFontService is IOfflineRenderCapableSoundFontService &&
          soundFontService.hasNativeSoundFontBackend) {
        ownedSession = soundFontService.createDedicatedOfflineSession(
          sampleRate: sampleRate,
        );
        session = ownedSession;
      }

      if (session != null) {
        rawStereo = renderEventsWithSession(
          session: session,
          events: events,
          totalSamples: targetSamples,
          defaultBank: part.effectiveBank,
          defaultPatch: part.gmProgram,
        );
      } else {
        final monoScaled = Float64List(targetSamples);
        final bool canUsePureSf2 =
            !part.isPercussion &&
            soundFontService != null &&
            soundFontService.activeSoundFont.sampleHeaders.isNotEmpty &&
            soundFontService.activeSoundFont.presets.isNotEmpty;

        if (canUsePureSf2) {
          _renderEventsWithSoundFont(
            buffer: monoScaled,
            events: events,
            sampleRate: sampleRate,
            a4Ref: safeA4,
            soundFont: soundFontService.activeSoundFont,
            defaultPatch: part.gmProgram,
          );
        } else if (polyphonicPool != null && !part.isPercussion) {
          _renderEventsWithVoicePool(
            buffer: monoScaled,
            events: events,
            sampleRate: sampleRate,
            a4Ref: safeA4,
            pool: polyphonicPool,
          );
        } else {
          _renderEventsAdditiveFallback(
            buffer: monoScaled,
            events: events,
            sampleRate: sampleRate,
            a4Ref: safeA4,
          );
        }

        final left = Float64List(targetSamples);
        final right = Float64List(targetSamples);
        for (int i = 0; i < targetSamples; i++) {
          final double v = monoScaled[i] / _legacyScale;
          left[i] = v;
          right[i] = v;
        }
        rawStereo = StereoRenderBuffer(
          left: left,
          right: right,
          sampleRate: sampleRate,
        );
      }
    } finally {
      ownedSession?.dispose();
    }

    final double vol = applyPartVolume ? part.normalizedVolume : 1.0;
    final panGains = applyPartPan
        ? equalPowerPanGains(part.normalizedPan)
        : (leftGain: 1.0, rightGain: 1.0);

    final outL = Float64List(targetSamples);
    final outR = Float64List(targetSamples);
    final double gainL = vol * panGains.leftGain;
    final double gainR = vol * panGains.rightGain;

    for (int i = 0; i < targetSamples; i++) {
      outL[i] = rawStereo.left[i] * gainL;
      outR[i] = rawStereo.right[i] * gainR;
    }

    return StereoRenderBuffer(left: outL, right: outR, sampleRate: sampleRate);
  }

  /// Renderiza todas las [Part] de un [FullSongScore] en stems estereo independientes
  /// y genera el mixdown maestro estereo en el [format] solicitado.
  FullSongRenderResult renderFullSong({
    required FullSongScore score,
    int? bpm,
    int sampleRate = defaultSampleRate,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    final double durationSeconds = calculateFullSongDurationSeconds(
      score: score,
      bpm: bpm,
    );
    final int totalSamples = math.max(
      1,
      (durationSeconds * sampleRate).round(),
    );

    IOfflineSynthPoolSession? dedicatedSession;
    if (soundFontService is IOfflineRenderCapableSoundFontService &&
        soundFontService.hasNativeSoundFontBackend) {
      dedicatedSession = soundFontService.createDedicatedOfflineSession(
        sampleRate: sampleRate,
      );
    }

    final partStems = <FullSongPartRenderResult>[];
    final masterLeft = Float64List(totalSamples);
    final masterRight = Float64List(totalSamples);

    try {
      for (int pIdx = 0; pIdx < score.parts.length; pIdx++) {
        final part = score.parts[pIdx];
        final events = extractPartEvents(score: score, part: part, bpm: bpm);
        final stereo = renderPartStereoSamples(
          score: score,
          part: part,
          bpm: bpm,
          sampleRate: sampleRate,
          totalSamples: totalSamples,
          a4Ref: a4Ref,
          soundFontService: soundFontService,
          sharedDedicatedSession: dedicatedSession,
          polyphonicPool: polyphonicPool,
        );

        for (int i = 0; i < totalSamples; i++) {
          masterLeft[i] += stereo.left[i];
          masterRight[i] += stereo.right[i];
        }

        final stemWav = CanonicalWavCodec.encodeStereo(
          left: stereo.left,
          right: stereo.right,
          sampleRate: sampleRate,
          format: format,
          enableTpdfDither: enableTpdfDither,
          applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
          ditherSeed: CanonicalWavCodec.defaultDitherSeed + pIdx + 1,
        );

        partStems.add(
          FullSongPartRenderResult(
            part: part,
            stereo: stereo,
            wavBytes: stemWav,
            eventCount: events.length,
          ),
        );
      }
    } finally {
      dedicatedSession?.dispose();
    }

    final masterStereo = StereoRenderBuffer(
      left: masterLeft,
      right: masterRight,
      sampleRate: sampleRate,
    );
    final masterWavBytes = CanonicalWavCodec.encodeStereo(
      left: masterLeft,
      right: masterRight,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
    );

    return FullSongRenderResult(
      partStems: partStems,
      masterStereo: masterStereo,
      masterWavBytes: masterWavBytes,
      durationSeconds: durationSeconds,
    );
  }

  /// Renderiza un [FullSongScore] directamente a un WAV estereo maestro en [format].
  Uint8List renderFullSongToWav({
    required FullSongScore score,
    int? bpm,
    int sampleRate = defaultSampleRate,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    return renderFullSong(
      score: score,
      bpm: bpm,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      soundFontService: soundFontService,
      polyphonicPool: polyphonicPool,
      format: format,
      enableTpdfDither: enableTpdfDither,
    ).masterWavBytes;
  }

  /// Renderiza una partitura completa a un buffer canonico WAV mono en [format].
  Uint8List renderScoreToWav({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = defaultSampleRate,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    final samples = renderScoreSamples(
      score: score,
      bpm: bpm,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      soundFontService: soundFontService,
      sf2Patch: sf2Patch,
      polyphonicPool: polyphonicPool,
    );
    return encodeFloatSamplesToWav(
      samples,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
    );
  }

  /// Renderiza eventos discretos a un buffer canonico WAV mono en [format].
  Uint8List renderEventsToWav({
    required List<OfflineNoteEvent> events,
    required double totalDurationSeconds,
    int sampleRate = defaultSampleRate,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    final totalSamples = math.max(
      1,
      (totalDurationSeconds * sampleRate).round(),
    );
    final samples = renderEventsSamples(
      events: events,
      totalSamples: totalSamples,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      soundFontService: soundFontService,
      sf2Patch: sf2Patch,
      polyphonicPool: polyphonicPool,
    );
    return encodeFloatSamplesToWav(
      samples,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
    );
  }

  /// Codifica muestras Float64 (escala PCM 16-bit) a WAV mono mediante [CanonicalWavCodec]
  /// con limitador suave `tanh` y dither TPDF en cuantizacion entera (16/24-bit).
  static Uint8List encodeFloatSamplesToWav(
    Float64List buffer, {
    int sampleRate = defaultSampleRate,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    return CanonicalWavCodec.encodeMono(
      buffer,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
      inputScale: _legacyScale,
    );
  }

  void _renderEventsWithSoundFont({
    required Float64List buffer,
    required List<OfflineNoteEvent> events,
    required int sampleRate,
    required double a4Ref,
    required Sf2SoundFont soundFont,
    required int defaultPatch,
  }) {
    for (final event in events) {
      final int startSample = (event.startSeconds * sampleRate).round();
      if (startSample >= buffer.length || startSample < 0) continue;

      final patch = event.patch ?? defaultPatch;
      final preset = soundFont.findPreset(patch, bank: event.bank);
      if (preset == null) {
        _mixAdditiveEvent(buffer, event, sampleRate, a4Ref);
        continue;
      }

      Sf2Zone? matchingPresetZone;
      for (final zone in preset.zones) {
        if (zone.keyRange.contains(event.midiPitch) &&
            zone.velRange.contains(event.velocity)) {
          matchingPresetZone = zone;
          break;
        }
      }

      final instrumentId =
          matchingPresetZone?.instrumentId ??
          (preset.zones.isNotEmpty ? preset.zones.first.instrumentId : 0);

      Sf2Instrument? inst;
      if (instrumentId != null && instrumentId < soundFont.instruments.length) {
        inst = soundFont.instruments[instrumentId];
      } else if (soundFont.instruments.isNotEmpty) {
        inst = soundFont.instruments.first;
      }

      Sf2Zone? matchingInstZone;
      if (inst != null) {
        for (final zone in inst.zones) {
          if (zone.keyRange.contains(event.midiPitch) &&
              zone.velRange.contains(event.velocity)) {
            matchingInstZone = zone;
            break;
          }
        }
        matchingInstZone ??= inst.zones.isNotEmpty ? inst.zones.first : null;
      }

      final sampleId = matchingInstZone?.sampleId ?? 0;
      if (sampleId >= soundFont.sampleHeaders.length) {
        _mixAdditiveEvent(buffer, event, sampleRate, a4Ref);
        continue;
      }

      final header = soundFont.sampleHeaders[sampleId];
      final combinedGens = <int, int>{};
      if (matchingPresetZone != null) {
        combinedGens.addAll(matchingPresetZone.generators);
      }
      if (matchingInstZone != null) {
        combinedGens.addAll(matchingInstZone.generators);
      }

      final envelope = Sf2EnvelopeParams(
        delaySeconds: combinedGens.containsKey(Sf2GeneratorType.delayVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.delayVolEnv]!,
              )
            : 0.001,
        attackSeconds: combinedGens.containsKey(Sf2GeneratorType.attackVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.attackVolEnv]!,
              )
            : 0.015,
        holdSeconds: combinedGens.containsKey(Sf2GeneratorType.holdVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.holdVolEnv]!,
              )
            : 0.010,
        decaySeconds: combinedGens.containsKey(Sf2GeneratorType.decayVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.decayVolEnv]!,
              )
            : 0.400,
        sustainLevel: combinedGens.containsKey(Sf2GeneratorType.sustainVolEnv)
            ? Sf2EnvelopeParams.centibelsToGain(
                combinedGens[Sf2GeneratorType.sustainVolEnv]!,
              )
            : 0.40,
        releaseSeconds: combinedGens.containsKey(Sf2GeneratorType.releaseVolEnv)
            ? Sf2EnvelopeParams.timecentsToSeconds(
                combinedGens[Sf2GeneratorType.releaseVolEnv]!,
              )
            : 0.080,
      );

      final rendered = _sf2Oscillator.renderNoteSamples(
        sampleData: soundFont.sampleData,
        header: header,
        targetMidiPitch: event.midiPitch,
        durationSeconds: event.durationSeconds,
        outputSampleRate: sampleRate,
        velocity: event.velocity,
        envelope: envelope,
        a4Ref: a4Ref,
      );

      final int count = math.min(rendered.length, buffer.length - startSample);
      for (int i = 0; i < count; i++) {
        buffer[startSample + i] += rendered[i];
      }
    }
  }

  /// Renderiza eventos usando una copia aislada (`cloneIsolated`) de [pool]
  /// sin invocar `panic()` ni alterar el estado o frecuencia de muestreo del pool vivo.
  void _renderEventsWithVoicePool({
    required Float64List buffer,
    required List<OfflineNoteEvent> events,
    required int sampleRate,
    required double a4Ref,
    required PolyphonicVoicePool pool,
  }) {
    final isolatedPool = pool.cloneIsolated(sampleRate: sampleRate.toDouble());

    final timeline = <_ScheduledVoiceAction>[];
    for (final e in events) {
      final startSample = (e.startSeconds * sampleRate).round().clamp(
        0,
        buffer.length,
      );
      final endSample = ((e.startSeconds + e.durationSeconds) * sampleRate)
          .round()
          .clamp(startSample, buffer.length);
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: startSample,
          isNoteOn: true,
          midiPitch: e.midiPitch,
          velocity: (e.velocity / 127.0).clamp(0.05, 1.0),
          bank: e.bank,
          preset: e.patch ?? 0,
        ),
      );
      timeline.add(
        _ScheduledVoiceAction(
          sampleIndex: endSample,
          isNoteOn: false,
          midiPitch: e.midiPitch,
          velocity: 0.0,
          bank: e.bank,
          preset: e.patch ?? 0,
        ),
      );
    }

    timeline.sort((a, b) {
      final cmp = a.sampleIndex.compareTo(b.sampleIndex);
      if (cmp != 0) return cmp;
      // Procesar noteOff antes de noteOn en la misma muestra
      if (a.isNoteOn == b.isNoteOn) return 0;
      return a.isNoteOn ? 1 : -1;
    });

    int cursor = 0;
    int actionIdx = 0;
    final tempBlock = Float64List(buffer.length);

    while (cursor < buffer.length) {
      while (actionIdx < timeline.length &&
          timeline[actionIdx].sampleIndex <= cursor) {
        final action = timeline[actionIdx++];
        if (action.isNoteOn) {
          final freq = PolyphonicVoicePool.midiToFrequency(
            action.midiPitch,
            referencePitchHz: a4Ref,
          );
          isolatedPool.noteOn(
            action.midiPitch,
            action.velocity,
            frequency: freq,
          );
        } else {
          isolatedPool.noteOff(action.midiPitch);
        }
      }

      final nextEventSample = actionIdx < timeline.length
          ? timeline[actionIdx].sampleIndex
          : buffer.length;
      final chunkLen = math.min(nextEventSample, buffer.length) - cursor;
      if (chunkLen <= 0) break;

      final slice = Float64List.sublistView(
        tempBlock,
        cursor,
        cursor + chunkLen,
      );
      isolatedPool.renderMonoBlock(out: slice, numSamples: chunkLen);
      for (int i = 0; i < chunkLen; i++) {
        buffer[cursor + i] += slice[i] * 24000.0;
      }
      cursor += chunkLen;
    }

    isolatedPool.panic();
  }

  void _renderEventsAdditiveFallback({
    required Float64List buffer,
    required List<OfflineNoteEvent> events,
    required int sampleRate,
    required double a4Ref,
  }) {
    for (final event in events) {
      if (event.bank == 128) {
        _mixPercussionFallbackEvent(buffer, event, sampleRate);
      } else {
        _mixAdditiveEvent(buffer, event, sampleRate, a4Ref);
      }
    }
  }

  static void _mixPercussionFallbackEvent(
    Float64List buffer,
    OfflineNoteEvent event,
    int sampleRate,
  ) {
    final startSample = (event.startSeconds * sampleRate).round();
    final noteTotalSamples = (event.durationSeconds * sampleRate).round();
    final endSample = math.min(buffer.length, startSample + noteTotalSamples);
    if (startSample < 0 ||
        startSample >= buffer.length ||
        endSample <= startSample) {
      return;
    }

    final int activeLength = endSample - startSample;
    final double velScale = (event.velocity / 127.0).clamp(0.1, 1.0);
    final rng = math.Random(event.midiPitch * 997 + startSample);

    final bool isKick = event.midiPitch <= 36;
    final bool isCymbal = event.midiPitch >= 42 && event.midiPitch <= 59;

    for (int s = 0; s < activeLength; s++) {
      final double t = s / sampleRate;
      final double sample;
      if (isKick) {
        final double freq = 45.0 + 95.0 * math.exp(-t / 0.035);
        final double env = math.exp(-t / 0.09);
        sample = math.sin(2.0 * math.pi * freq * t) * env;
      } else if (isCymbal) {
        final double env = math.exp(-t / 0.045);
        final double noise = rng.nextDouble() * 2.0 - 1.0;
        final double metallic =
            0.5 * math.sin(2.0 * math.pi * 3400.0 * t) +
            0.5 * math.sin(2.0 * math.pi * 5210.0 * t);
        sample = (0.7 * noise + 0.3 * metallic) * env;
      } else {
        final double env = math.exp(-t / 0.065);
        final double noise = rng.nextDouble() * 2.0 - 1.0;
        final double body = math.sin(2.0 * math.pi * 185.0 * t);
        sample = (0.55 * noise + 0.45 * body) * env;
      }
      buffer[startSample + s] += sample * velScale * 22000.0;
    }
  }

  static void _mixAdditiveEvent(
    Float64List buffer,
    OfflineNoteEvent event,
    int sampleRate,
    double a4Ref,
  ) {
    final frequency = PitchConverter.midiToFrequency(
      event.midiPitch,
      a4: (a4Ref > 0.0 && a4Ref.isFinite) ? a4Ref : 440.0,
    );
    final startSample = (event.startSeconds * sampleRate).round();
    final noteTotalSamples = (event.durationSeconds * sampleRate).round();
    final endSample = math.min(buffer.length, startSample + noteTotalSamples);

    if (startSample < 0 ||
        startSample >= buffer.length ||
        endSample <= startSample) {
      return;
    }

    final activeLength = endSample - startSample;
    final attackSamples = math.min(
      (sampleRate * 0.015).round(),
      (activeLength * 0.15).round(),
    );
    final releaseSamples = math.min(
      (sampleRate * 0.025).round(),
      (activeLength * 0.20).round(),
    );
    final releaseStartIndex = math.max(0, activeLength - releaseSamples);
    final velScale = (event.velocity / 127.0).clamp(0.1, 1.0);

    for (int s = 0; s < activeLength; s++) {
      final int sampleIndex = startSample + s;
      final double t = s / sampleRate;

      double envelope = 0.85;
      if (s < attackSamples && attackSamples > 0) {
        envelope = (s / attackSamples) * 0.85;
      } else if (s >= releaseStartIndex && releaseSamples > 0) {
        envelope = 0.85 * (1.0 - (s - releaseStartIndex) / releaseSamples);
      }

      final double signal =
          0.75 * math.sin(2.0 * math.pi * frequency * t) +
          0.18 * math.sin(4.0 * math.pi * frequency * t) +
          0.07 * math.sin(6.0 * math.pi * frequency * t);

      buffer[sampleIndex] += signal * envelope * velScale * 24000.0;
    }
  }
}

class _ScheduledVoiceAction {
  final int sampleIndex;
  final bool isNoteOn;
  final int midiPitch;
  final double velocity;
  final int bank;
  final int preset;

  const _ScheduledVoiceAction({
    required this.sampleIndex,
    required this.isNoteOn,
    required this.midiPitch,
    required this.velocity,
    this.bank = 0,
    this.preset = 0,
  });
}
