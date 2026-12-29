import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import 'offline_score_renderer_constants.dart';
import '../../../core/domain/theory/theory.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../universal_importer/domain/canonical_midi_exporter.dart';
import 'polyphonic/polyphonic_voice_pool.dart';
import 'sf2/i_soundfont_synthesizer_service.dart';
import 'sf2/sf2_models.dart';
import 'sf2/sf2_wavetable_oscillator.dart';

part 'offline_score_sample_rendering_operations.dart';
part 'offline_score_stereo_rendering_operations.dart';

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
class OfflineScoreWavRenderer
    with _OfflineSampleRenderingOperations, _OfflineStereoRenderingOperations {
  static const int defaultSampleRate = 44100;
  static const int ticksPerBeat = 4;
  static const double _legacyScale = 32768.0;

  @override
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
    int transpositionSemitones = 0,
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

        // En percusión la altura es el instrumento: no se transpone.
        final explicitPitch = bank == 128 ? note.midiPitch : null;
        var midiPitch =
            explicitPitch ??
            CanonicalMidiExporter.noteNameToMidiPitch(note.noteName);
        if (bank != 128 && transpositionSemitones != 0) {
          midiPitch = (midiPitch + transpositionSemitones).clamp(0, 127);
        }
        final absStart960 =
            (currentMeasureStartTick * scale) + (note.startTick * measureScale);
        final absEnd960 = absStart960 + (note.durationTicks * measureScale);
        final startSec = ticksToMs(absStart960, effectiveTempoMap) / 1000.0;
        final endSec = ticksToMs(absEnd960, effectiveTempoMap) / 1000.0;
        final durationSec = math.max(
          OfflineScoreRendererConstants.minimumEventDurationSeconds,
          endSec - startSec,
        );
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
                  durationSeconds:
                      OfflineScoreRendererConstants.graceNoteDurationSeconds,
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
          final double durationSec = math.max(
            OfflineScoreRendererConstants.minimumEventDurationSeconds,
            endSec - startSec,
          );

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
}

List<OfflineNoteEvent> _extractScoreEventsImpl({
  required HierarchicalScore score,
  required int bpm,
  int velocity = 100,
  int? patch,
  int bank = 0,
  double pan = 0.0,
  TempoMap? tempoMap,
}) => OfflineScoreWavRenderer.extractScoreEvents(
  score: score,
  bpm: bpm,
  velocity: velocity,
  patch: patch,
  bank: bank,
  pan: pan,
  tempoMap: tempoMap,
);

List<OfflineNoteEvent> _extractPartEventsImpl({
  required FullSongScore score,
  required Part part,
  int? bpm,
  TempoMap? tempoMap,
}) => OfflineScoreWavRenderer.extractPartEvents(
  score: score,
  part: part,
  bpm: bpm,
  tempoMap: tempoMap,
);

double _calculateScoreDurationSecondsImpl({
  required HierarchicalScore score,
  required int bpm,
  TempoMap? tempoMap,
}) => OfflineScoreWavRenderer.calculateScoreDurationSeconds(
  score: score,
  bpm: bpm,
  tempoMap: tempoMap,
);

double _calculateFullSongDurationSecondsImpl({
  required FullSongScore score,
  int? bpm,
  TempoMap? tempoMap,
}) => OfflineScoreWavRenderer.calculateFullSongDurationSeconds(
  score: score,
  bpm: bpm,
  tempoMap: tempoMap,
);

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
