import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/offline_wav_decoder.dart';
import '../../../core/domain/theory/theory.dart'
    show
        TempoMap,
        legacyTickToPpq960Factor,
        legacyTicksPerQuarter,
        msToTicks,
        ppq;
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/mcleod_pitch_method.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import 'live_transcription_engine.dart';
import 'onset_detector.dart';

/// Perfil de fuente acústica para ajustar rango de frecuencias, umbrales de
/// claridad/silencio y tolerancia de confianza sin duplicar lógica en el pipeline.
enum TranscriptionSourceMode { voice, hum, whistle, instrument }

/// Parámetros acústicos inmutables asociados a un [TranscriptionSourceMode].
class TranscriptionSourceProfile {
  final TranscriptionSourceMode mode;
  final double minFreqHz;
  final double maxFreqHz;
  final double minClarity;
  final double silenceRms;
  final double minNoteDurationMs;
  final double confidenceThreshold;

  const TranscriptionSourceProfile({
    required this.mode,
    required this.minFreqHz,
    required this.maxFreqHz,
    required this.minClarity,
    required this.silenceRms,
    required this.minNoteDurationMs,
    required this.confidenceThreshold,
  });

  /// Tabla canónica de perfiles por modo de entrada.
  static const Map<TranscriptionSourceMode, TranscriptionSourceProfile>
  profiles = {
    TranscriptionSourceMode.voice: TranscriptionSourceProfile(
      mode: TranscriptionSourceMode.voice,
      minFreqHz: 75.0,
      maxFreqHz: 1300.0,
      minClarity: 0.42,
      silenceRms: 0.008,
      minNoteDurationMs: 60.0,
      confidenceThreshold: 0.60,
    ),
    TranscriptionSourceMode.hum: TranscriptionSourceProfile(
      mode: TranscriptionSourceMode.hum,
      minFreqHz: 65.0,
      maxFreqHz: 750.0,
      minClarity: 0.35,
      silenceRms: 0.004,
      minNoteDurationMs: 65.0,
      confidenceThreshold: 0.55,
    ),
    TranscriptionSourceMode.whistle: TranscriptionSourceProfile(
      mode: TranscriptionSourceMode.whistle,
      minFreqHz: 450.0,
      maxFreqHz: 3800.0,
      minClarity: 0.50,
      silenceRms: 0.004,
      minNoteDurationMs: 50.0,
      confidenceThreshold: 0.65,
    ),
    TranscriptionSourceMode.instrument: TranscriptionSourceProfile(
      mode: TranscriptionSourceMode.instrument,
      minFreqHz: 25.0,
      maxFreqHz: 4500.0,
      minClarity: 0.40,
      silenceRms: 0.005,
      minNoteDurationMs: 50.0,
      confidenceThreshold: 0.60,
    ),
  };

  static TranscriptionSourceProfile of(TranscriptionSourceMode mode) =>
      profiles[mode]!;

  /// Parsea un modo desde texto (`'voice'`, `'hum'`, `'whistle'`, `'instrument'`).
  static TranscriptionSourceMode? tryParse(String? raw) {
    if (raw == null) return null;
    switch (raw.trim().toLowerCase()) {
      case 'voice':
        return TranscriptionSourceMode.voice;
      case 'hum':
        return TranscriptionSourceMode.hum;
      case 'whistle':
        return TranscriptionSourceMode.whistle;
      case 'instrument':
        return TranscriptionSourceMode.instrument;
      default:
        return null;
    }
  }
}

/// Tramo de nota con baja confianza que requiere confirmación del usuario o agente.
class UncertainTranscriptionSpan {
  final int noteIndex;
  final String noteName;
  final int startMs;
  final int endMs;
  final double durationMs;
  final double confidence;
  final String reason;

  const UncertainTranscriptionSpan({
    required this.noteIndex,
    required this.noteName,
    required this.startMs,
    required this.endMs,
    required this.durationMs,
    required this.confidence,
    required this.reason,
  });

  Map<String, dynamic> toMap() => {
    'noteIndex': noteIndex,
    'noteName': noteName,
    'startMs': startMs,
    'endMs': endMs,
    'durationMs': durationMs.round(),
    'confidence': double.parse(confidence.toStringAsFixed(3)),
    'reason': reason,
  };
}

/// Frame de análisis unificado (tono + energía + señal de onset) para
/// segmentación y cuantización rítmica determinista.
class UnifiedPitchFrame {
  final int timeMs;
  final double durationMs;
  final bool isPitched;
  final int midiNumber;
  final String noteName;
  final double pitchHz;
  final double centsDeviation;
  final double energyRms;
  final double clarity;
  final bool isOnset;
  final bool isAutoTuned;

  const UnifiedPitchFrame({
    required this.timeMs,
    required this.durationMs,
    required this.isPitched,
    required this.midiNumber,
    required this.noteName,
    required this.pitchHz,
    this.centsDeviation = 0.0,
    this.energyRms = 0.0,
    this.clarity = 1.0,
    this.isOnset = false,
    this.isAutoTuned = false,
  });
}

/// Segmento continuo de nota o silencio resultante de la segmentación con onsets.
class UnifiedTranscriptionSegment {
  final bool isPitched;
  final int midiNumber;
  final String noteName;
  final double pitchHz;
  final int startMs;
  final int endMs;
  final double durationMs;
  final double averageAbsCents;
  final bool hasAutoTuneData;
  final double confidence;
  final bool isUncertain;
  final String? uncertaintyReason;

  const UnifiedTranscriptionSegment({
    required this.isPitched,
    required this.midiNumber,
    required this.noteName,
    required this.pitchHz,
    required this.startMs,
    required this.endMs,
    required this.durationMs,
    this.averageAbsCents = 0.0,
    this.hasAutoTuneData = false,
    this.confidence = 1.0,
    this.isUncertain = false,
    this.uncertaintyReason,
  });
}

/// Resultado unificado de transcripción con partitura, tempo/tonalidad estimados
/// y métricas de afinación y confianza por nota.
class UnifiedTranscriptionResult {
  final HierarchicalScore score;
  final List<UnifiedTranscriptionSegment> segments;
  final OnsetDetectionResult onsetResult;
  final int totalNotes;
  final double averageCentsError;
  final int autoTunedNotesCount;
  final int estimatedBpm;
  final String? estimatedKey;
  final double averageConfidence;
  final List<UncertainTranscriptionSpan> uncertainSpans;
  final TranscriptionSourceMode mode;
  final String summary;

  const UnifiedTranscriptionResult({
    required this.score,
    required this.segments,
    required this.onsetResult,
    required this.totalNotes,
    required this.averageCentsError,
    required this.autoTunedNotesCount,
    this.estimatedBpm = 120,
    this.estimatedKey,
    this.averageConfidence = 1.0,
    this.uncertainSpans = const [],
    this.mode = TranscriptionSourceMode.instrument,
    this.summary = '',
  });
}

/// Pipeline único de transcripción monofónica y vocal en Pure Dart.
///
/// Unifica la extracción de tono ([McleodPitchMethod]), detección de onsets por
/// *Spectral Flux* y caída de energía ([OnsetDetector]), segmentación con
/// re-articulación de notas repetidas y cuantización rítmica ([RhythmicQuantizer]).
class UnifiedTranscriptionPipeline {
  /// Duración mínima (ms) para aceptar una nota audible y evitar transitorios espurios.
  static const double minNoteDurationMs = 50.0;

  /// Claridad NSDF mínima canónica para extracción unificada.
  static const double defaultMinClarity = 0.40;

  /// Tamaño de ventana MPM primario (46.4 ms a 44.1 kHz) para evitar difuminar
  /// notas cortas (~75 ms). Si una ventana activa no detecta tono (p. ej. graves
  /// sub-55 Hz como $A_0 = 27.5\text{ Hz}$), se evalúa respaldo de 4096 muestras.
  static const int defaultWindowSize = 2048;

  /// Tamaño de ventana extendido para graves profundos ($A_0 = 27.5\text{ Hz}$).
  static const int lowFreqWindowSize = 4096;

  /// Salto entre ventanas MPM por defecto ($11.61\text{ ms}$ a $44.1\text{ kHz}$).
  static const int defaultHopSize = 512;

  /// Techo determinista de frames MPM por archivo para acotar latencia en canciones largas.
  static const int maxAnalysisFrames = 960;

  static const int _minDecimatedSampleRate = 8820;
  static const int _minDecimatedWindowSize = 640;

  final int windowSize;
  final int hopSize;
  final double minClarity;
  final double silenceRms;
  final OnsetDetector onsetDetector;
  final bool allowTriplets;
  final int ticksPerQuarter;

  const UnifiedTranscriptionPipeline({
    this.windowSize = defaultWindowSize,
    this.hopSize = defaultHopSize,
    this.minClarity = defaultMinClarity,
    this.silenceRms = 0.005,
    this.onsetDetector = const OnsetDetector(),
    this.allowTriplets = false,
    this.ticksPerQuarter = ppq,
  });

  /// Transcribe un buffer WAV completo mediante análisis MPM + detección de onsets.
  ///
  /// Si [bpm] se omite (`null`), estima automáticamente el tempo a partir de los
  /// intervalos inter-onset (IOI). Si [mode] se especifica, aplica los umbrales y
  /// banda de frecuencias de [TranscriptionSourceProfile].
  UnifiedTranscriptionResult transcribeWavBytes({
    required Uint8List wavBytes,
    String title = 'Transcripción de Audio',
    int? bpm,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    double a4Ref = 440.0,
    TranscriptionSourceMode? mode,
    double? confidenceThreshold,
    int? maxAnalysisFrames,
  }) {
    final effectiveMode = mode ?? TranscriptionSourceMode.instrument;
    if (wavBytes.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: (bpm ?? 120).clamp(20, 320),
        timeSignature: timeSignature,
        mode: effectiveMode,
      );
    }

    final decoded = OfflineWavDecoder.decode(wavBytes);
    return transcribeSamples(
      samples: decoded.samples,
      sampleRate: decoded.sampleRate,
      title: title,
      bpm: bpm,
      timeSignature: timeSignature,
      a4Ref: a4Ref,
      mode: mode,
      confidenceThreshold: confidenceThreshold,
      maxAnalysisFrames: maxAnalysisFrames,
    );
  }

  /// Transcribe muestras PCM monofónicas normalizadas `[-1.0, 1.0]`.
  UnifiedTranscriptionResult transcribeSamples({
    required Float64List samples,
    required int sampleRate,
    String title = 'Transcripción de Audio',
    int? bpm,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    double a4Ref = 440.0,
    TranscriptionSourceMode? mode,
    double? confidenceThreshold,
    int? maxAnalysisFrames,
  }) {
    final effectiveMode = mode ?? TranscriptionSourceMode.instrument;
    final profile = TranscriptionSourceProfile.of(effectiveMode);
    final double effectiveMinClarity = mode != null
        ? profile.minClarity
        : minClarity;
    final double effectiveSilenceRms = mode != null
        ? profile.silenceRms
        : silenceRms;
    final double effectiveMinNoteDurationMs = mode != null
        ? profile.minNoteDurationMs
        : minNoteDurationMs;
    final double effectiveConfidenceThreshold =
        (confidenceThreshold ?? profile.confidenceThreshold).clamp(0.0, 1.0);
    final safeSr = sampleRate > 0 ? sampleRate : 44100;

    if (samples.length < math.min(64, windowSize)) {
      return _emptyResult(
        title: title,
        bpm: (bpm ?? 120).clamp(20, 320),
        timeSignature: timeSignature,
        mode: effectiveMode,
      );
    }

    final effectiveWindow = math.min(windowSize, samples.length);
    final availableSpan = samples.length - effectiveWindow;
    final rawTotalFrames = availableSpan <= 0
        ? 1
        : (availableSpan ~/ hopSize) + 1;
    final int? capFrames = (maxAnalysisFrames != null && maxAnalysisFrames > 0)
        ? maxAnalysisFrames
        : null;
    final int effectiveHop = (capFrames != null && rawTotalFrames > capFrames)
        ? math.max(hopSize, availableSpan ~/ capFrames)
        : hopSize;
    final int totalFrames = availableSpan <= 0
        ? 1
        : (capFrames != null && rawTotalFrames > capFrames
              ? math.min(capFrames, (availableSpan ~/ effectiveHop) + 1)
              : rawTotalFrames);

    // 1. Detección de onsets por Spectral Flux + caída de energía en resolución completa
    final effectiveOnsetDetector = OnsetDetector(
      config: OnsetDetectionConfig(
        fftSize: onsetDetector.config.fftSize,
        hopSize: math.min(onsetDetector.config.hopSize, effectiveHop),
        fluxWindowRadius: onsetDetector.config.fluxWindowRadius,
        fluxSensitivity: onsetDetector.config.fluxSensitivity,
        minFluxThreshold: onsetDetector.config.minFluxThreshold,
        energyDropRatio: onsetDetector.config.energyDropRatio,
        energyRiseRatio: onsetDetector.config.energyRiseRatio,
        peakDecayFactor: onsetDetector.config.peakDecayFactor,
        minOnsetIntervalMs: onsetDetector.config.minOnsetIntervalMs,
        silenceRms: effectiveSilenceRms,
      ),
    );
    final onsetResult = effectiveOnsetDetector.detectFromSamples(
      samples,
      sampleRate: safeSr,
    );
    final onsetTimes = onsetResult.onsetTimesMs;
    int onsetCursor = 0;

    // 2. Extracción de pitch MPM con diezmado anti-aliasing preservando A0-C8
    final int maxDecimationBySr = safeSr ~/ _minDecimatedSampleRate;
    final int maxDecimationByWin = effectiveWindow ~/ _minDecimatedWindowSize;
    final int decimation = math.max(
      1,
      math.min(maxDecimationBySr, maxDecimationByWin),
    );
    final int decimatedWindowSize = effectiveWindow ~/ decimation;
    final int mpmSampleRate = math.max(1000, (safeSr / decimation).round());
    final Float64List? decimatedWindow = decimation > 1
        ? Float64List(decimatedWindowSize)
        : null;

    final int lowFreqWindow = math.min(lowFreqWindowSize, samples.length);
    final int lowFreqDecimation = math.max(
      1,
      math.min(
        safeSr ~/ _minDecimatedSampleRate,
        lowFreqWindow ~/ _minDecimatedWindowSize,
      ),
    );
    final int lowFreqDecimatedSize = lowFreqWindow ~/ lowFreqDecimation;
    final int lowFreqMpmSr = math.max(
      1000,
      (safeSr / lowFreqDecimation).round(),
    );
    final Float64List? lowFreqDecimatedBuf = lowFreqDecimation > 1
        ? Float64List(lowFreqDecimatedSize)
        : null;

    final mpm = McleodPitchMethod(
      minClarity: effectiveMinClarity,
      silenceThreshold: effectiveSilenceRms,
    );
    final double frameDurationMs = (effectiveHop * 1000.0) / safeSr;
    final double halfHopMs = frameDurationMs * 0.5;

    final frames = <UnifiedPitchFrame>[];
    for (int f = 0; f < totalFrames; f++) {
      final int start = math.min(
        f * effectiveHop,
        samples.length - effectiveWindow,
      );
      final window = Float64List.sublistView(
        samples,
        start,
        start + effectiveWindow,
      );

      double sumSq = 0.0;
      for (int i = 0; i < window.length; i++) {
        final v = window[i];
        sumSq += v * v;
      }
      final double rms = math.sqrt(sumSq / window.length);
      final int timeMs = f == 0
          ? 0
          : ((start + effectiveWindow * 0.5) * 1000.0 / safeSr).round();
      double currentFrameDurMs = frameDurationMs;
      if (f == 0 && totalFrames > 1) {
        currentFrameDurMs += (effectiveWindow * 0.5) * 1000.0 / safeSr;
      }
      if (f == totalFrames - 1) {
        final double remainingMs =
            ((samples.length - start) -
                (f == 0 ? 0.0 : effectiveWindow * 0.5)) *
            1000.0 /
            safeSr;
        currentFrameDurMs = math.max(currentFrameDurMs, remainingMs);
      }

      bool isOnset = false;
      while (onsetCursor < onsetTimes.length &&
          onsetTimes[onsetCursor] <= timeMs + halfHopMs) {
        isOnset = true;
        onsetCursor++;
      }

      final Float64List mpmWindow;
      if (decimatedWindow != null) {
        final double invDec = 1.0 / decimation;
        for (int i = 0; i < decimatedWindowSize; i++) {
          final int base = i * decimation;
          double acc = 0.0;
          for (int k = 0; k < decimation; k++) {
            final int pos = base + k;
            double sum = 0.0;
            double wSum = 0.0;
            for (int tap = -2; tap <= 2; tap++) {
              final idx = pos + tap;
              if (idx >= 0 && idx < window.length) {
                final w = tap == 0 ? 0.4 : (tap.abs() == 1 ? 0.25 : 0.05);
                sum += window[idx] * w;
                wSum += w;
              }
            }
            acc += wSum > 0 ? sum / wSum : window[pos];
          }
          decimatedWindow[i] = acc * invDec;
        }
        mpmWindow = decimatedWindow;
      } else {
        mpmWindow = window;
      }

      var detection = mpm.estimatePitch(mpmWindow, sampleRate: mpmSampleRate);

      // Respaldo de ventana larga (4096) para fundamentales graves (< 55 Hz, ej. A0 = 27.5 Hz)
      if ((!detection.pitched || detection.clarity < effectiveMinClarity) &&
          rms > effectiveSilenceRms * 2.0 &&
          lowFreqWindow > effectiveWindow &&
          profile.minFreqHz < 65.0) {
        final int lfStart = (start + (effectiveWindow - lowFreqWindow) ~/ 2)
            .clamp(0, samples.length - lowFreqWindow);
        final lfWin = Float64List.sublistView(
          samples,
          lfStart,
          lfStart + lowFreqWindow,
        );
        final Float64List lfMpmWin;
        if (lowFreqDecimatedBuf != null) {
          final double invDec = 1.0 / lowFreqDecimation;
          for (int i = 0; i < lowFreqDecimatedSize; i++) {
            final int base = i * lowFreqDecimation;
            double acc = 0.0;
            for (int k = 0; k < lowFreqDecimation; k++) {
              acc += lfWin[base + k];
            }
            lowFreqDecimatedBuf[i] = acc * invDec;
          }
          lfMpmWin = lowFreqDecimatedBuf;
        } else {
          lfMpmWin = lfWin;
        }
        final lfDetection = mpm.estimatePitch(
          lfMpmWin,
          sampleRate: lowFreqMpmSr,
        );
        if (lfDetection.pitched &&
            lfDetection.clarity >= effectiveMinClarity &&
            lfDetection.pitchHz >= profile.minFreqHz &&
            lfDetection.pitchHz <= profile.maxFreqHz) {
          detection = lfDetection;
        }
      }
      final bool inBand =
          detection.pitchHz >= profile.minFreqHz &&
          detection.pitchHz <= profile.maxFreqHz;
      if (detection.pitched &&
          detection.clarity >= effectiveMinClarity &&
          inBand) {
        final note = NoteEntity.fromFrequency(detection.pitchHz, a4Ref: a4Ref);
        frames.add(
          UnifiedPitchFrame(
            timeMs: timeMs,
            durationMs: currentFrameDurMs,
            isPitched: true,
            midiNumber: note.midiNumber,
            noteName: note.name,
            pitchHz: detection.pitchHz,
            centsDeviation: note.cents,
            energyRms: rms,
            clarity: detection.clarity,
            isOnset: isOnset,
          ),
        );
      } else {
        frames.add(
          UnifiedPitchFrame(
            timeMs: timeMs,
            durationMs: currentFrameDurMs,
            isPitched: false,
            midiNumber: 0,
            noteName: '--',
            pitchHz: 0.0,
            energyRms: rms,
            clarity: detection.clarity,
            isOnset: isOnset,
          ),
        );
      }
    }

    return transcribeFrames(
      frames: frames,
      onsetResult: onsetResult,
      title: title,
      bpm: bpm,
      timeSignature: timeSignature,
      a4Ref: a4Ref,
      mode: effectiveMode,
      minNoteDurationOverrideMs: effectiveMinNoteDurationMs,
      silenceRmsOverride: effectiveSilenceRms,
      confidenceThreshold: effectiveConfidenceThreshold,
    );
  }

  /// Convierte una lista de [TimedPitchSample] en un resultado unificado.
  UnifiedTranscriptionResult transcribePitchTrack({
    required List<TimedPitchSample> pitchTrack,
    String title = 'Transcripción de Audio',
    int? bpm,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    bool preferCorrectedPitch = false,
    TranscriptionSourceMode mode = TranscriptionSourceMode.instrument,
  }) {
    if (pitchTrack.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: (bpm ?? 120).clamp(20, 320),
        timeSignature: timeSignature,
        mode: mode,
      );
    }

    // Estimar duración por muestra a partir de diferencias temporales consecutivas
    double defaultStepMs = 20.0;
    if (pitchTrack.length >= 2) {
      final diffs = <int>[];
      for (int i = 1; i < pitchTrack.length; i++) {
        final d = pitchTrack[i].timeMs - pitchTrack[i - 1].timeMs;
        if (d > 0 && d <= 200) diffs.add(d);
      }
      if (diffs.isNotEmpty) {
        diffs.sort();
        defaultStepMs = diffs[diffs.length ~/ 2].toDouble();
      }
    }

    final bool hasExplicitOnsets = pitchTrack.any((s) => s.isOnset);
    final tracker = StreamingEnergyOnsetTracker(silenceRms: silenceRms);

    final frames = <UnifiedPitchFrame>[];
    for (int i = 0; i < pitchTrack.length; i++) {
      final s = pitchTrack[i];
      final int rawStepMs = (i + 1 < pitchTrack.length)
          ? (pitchTrack[i + 1].timeMs - s.timeMs)
          : defaultStepMs.round();
      final double dtMs =
          (rawStepMs > 0 && rawStepMs <= (defaultStepMs * 2.5).round())
          ? rawStepMs.toDouble()
          : defaultStepMs;

      final double freq =
          (preferCorrectedPitch &&
              s.correctedPitchHz != null &&
              s.correctedPitchHz! > 20.0)
          ? s.correctedPitchHz!
          : s.frequencyHz;
      final bool pitched = !s.isSilent && freq > 20.0;
      final note = pitched ? NoteEntity.fromFrequency(freq) : null;
      final bool validNote = note != null && note.name != '--';

      bool onset = s.isOnset;
      if (!hasExplicitOnsets && s.energyRms > 0.0) {
        if (tracker.processFrame(rmsEnergy: s.energyRms, dtMs: dtMs)) {
          onset = true;
        }
      }

      frames.add(
        UnifiedPitchFrame(
          timeMs: s.timeMs,
          durationMs: dtMs,
          isPitched: validNote,
          midiNumber: validNote ? note.midiNumber : 0,
          noteName: validNote ? note.name : '--',
          pitchHz: validNote ? freq : 0.0,
          centsDeviation: s.centsDeviation,
          energyRms: s.energyRms,
          isOnset: onset,
          isAutoTuned: s.isAutoTuned && s.correctedPitchHz != null,
        ),
      );
    }

    return transcribeFrames(
      frames: frames,
      onsetResult: OnsetDetectionResult.empty,
      title: title,
      bpm: bpm,
      timeSignature: timeSignature,
      mode: mode,
    );
  }

  /// Segmenta y cuantiza una secuencia de [UnifiedPitchFrame] a [HierarchicalScore].
  UnifiedTranscriptionResult transcribeFrames({
    required List<UnifiedPitchFrame> frames,
    OnsetDetectionResult onsetResult = OnsetDetectionResult.empty,
    String title = 'Transcripción de Audio',
    int? bpm,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    double a4Ref = 440.0,
    TranscriptionSourceMode mode = TranscriptionSourceMode.instrument,
    double minNoteDurationOverrideMs = minNoteDurationMs,
    double? silenceRmsOverride,
    double confidenceThreshold = 0.60,
  }) {
    final int? forcedBpm = bpm?.clamp(20, 320);
    if (frames.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: forcedBpm ?? 120,
        timeSignature: timeSignature,
        mode: mode,
      );
    }

    final segments = segmentFrames(
      frames,
      minNoteDurationOverrideMs: minNoteDurationOverrideMs,
      silenceRmsOverride: silenceRmsOverride,
      confidenceThreshold: confidenceThreshold,
      a4Ref: a4Ref,
    );
    final pitchedSegments = segments.where((s) => s.isPitched).toList();

    if (pitchedSegments.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: forcedBpm ?? 120,
        timeSignature: timeSignature,
        onsetResult: onsetResult,
        mode: mode,
      );
    }

    final int estimatedBpm = estimateTempoBpm(
      onsetResult: onsetResult,
      segments: pitchedSegments,
      fallbackBpm: forcedBpm ?? 120,
    );
    final int effectiveBpm = forcedBpm ?? estimatedBpm;
    final String? estimatedKey = estimateKeyKrumhanslSchmuckler(
      pitchedSegments,
    );

    final measures = quantizeSegmentsToMeasures960(
      segments: segments
          .map(
            (s) => (
              isPitched: s.isPitched,
              noteName: s.noteName,
              startMs: s.startMs,
              endMs: s.endMs,
            ),
          )
          .toList(),
      bpm: effectiveBpm,
      timeSignature: timeSignature,
      allowTriplets: allowTriplets,
      ticksPerQuarter: ticksPerQuarter,
    );

    int totalNotes = 0;
    double centsSum = 0.0;
    double confidenceSum = 0.0;
    int autoTunedCount = 0;
    final uncertainSpans = <UncertainTranscriptionSpan>[];

    for (final seg in pitchedSegments) {
      final int noteIdx = totalNotes;
      totalNotes++;
      centsSum += seg.averageAbsCents;
      confidenceSum += seg.confidence;
      if (seg.hasAutoTuneData) autoTunedCount++;
      if (seg.isUncertain) {
        uncertainSpans.add(
          UncertainTranscriptionSpan(
            noteIndex: noteIdx,
            noteName: seg.noteName,
            startMs: seg.startMs,
            endMs: seg.endMs,
            durationMs: seg.durationMs,
            confidence: seg.confidence,
            reason: seg.uncertaintyReason ?? 'low_confidence',
          ),
        );
      }
    }

    final double avgConfidence = totalNotes > 0
        ? confidenceSum / totalNotes
        : 0.0;
    final String summary = _buildSummary(
      mode: mode,
      estimatedBpm: estimatedBpm,
      effectiveBpm: effectiveBpm,
      estimatedKey: estimatedKey,
      totalNotes: totalNotes,
      averageConfidence: avgConfidence,
      uncertainCount: uncertainSpans.length,
    );

    return UnifiedTranscriptionResult(
      score: HierarchicalScore(
        title: title,
        baseBpm: effectiveBpm,
        schemaVersion: ticksPerQuarter == ppq
            ? HierarchicalScore.currentSchemaVersion
            : HierarchicalScore.legacySchemaVersion,
        ticksPerQuarter: ticksPerQuarter,
        measures: measures,
      ),
      segments: segments,
      onsetResult: onsetResult,
      totalNotes: totalNotes,
      averageCentsError: totalNotes > 0 ? centsSum / totalNotes : 0.0,
      autoTunedNotesCount: autoTunedCount,
      estimatedBpm: estimatedBpm,
      estimatedKey: estimatedKey,
      averageConfidence: avgConfidence,
      uncertainSpans: List.unmodifiable(uncertainSpans),
      mode: mode,
      summary: summary,
    );
  }

  /// Segmenta [frames] dividiendo en cambios de altura, silencios o eventos de
  /// re-articulación (`isOnset`), absorbiendo transitorios de frontera y
  /// descartando ráfagas de ruido aisladas. Calcula la confianza por nota.
  List<UnifiedTranscriptionSegment> segmentFrames(
    List<UnifiedPitchFrame> frames, {
    double minNoteDurationOverrideMs = minNoteDurationMs,
    double? silenceRmsOverride,
    double confidenceThreshold = 0.60,
    double a4Ref = 440.0,
  }) {
    if (frames.isEmpty) return const [];
    final double effectiveMinDur = minNoteDurationOverrideMs;
    final double effectiveSilence = silenceRmsOverride ?? silenceRms;

    // 1. Agrupación inicial por estado (silencio/altura/onset/brecha temporal)
    final rawGroups = <List<UnifiedPitchFrame>>[];
    var current = <UnifiedPitchFrame>[frames.first];
    double currentDurationMs = frames.first.durationMs;

    for (int i = 1; i < frames.length; i++) {
      final f = frames[i];
      final prev = current.last;
      final int gapMs = f.timeMs - prev.timeMs;

      final bool stateChanged =
          (f.isPitched != prev.isPitched) ||
          (f.isPitched && prev.isPitched && f.midiNumber != prev.midiNumber);
      final bool timeGapSplit = f.isPitched && prev.isPitched && gapMs > 60;
      final bool onsetSplit =
          f.isOnset &&
          f.isPitched &&
          prev.isPitched &&
          currentDurationMs >= 45.0;

      if (stateChanged || timeGapSplit || onsetSplit) {
        rawGroups.add(current);
        current = [f];
        currentDurationMs = f.durationMs;
      } else {
        current.add(f);
        currentDurationMs += f.durationMs;
      }
    }
    rawGroups.add(current);

    // 2. Absorber micro-transitorios de frontera (< effectiveMinDur) adyacentes
    // a notas reales (por ejemplo 1 frame de transición Do#4 entre Do4 y Re4).
    final consolidated = <List<UnifiedPitchFrame>>[];
    for (int i = 0; i < rawGroups.length; i++) {
      final group = rawGroups[i];
      final bool isPitched = group.first.isPitched;
      final double durMs = _groupDurationMs(group);

      if (!isPitched || durMs >= effectiveMinDur) {
        consolidated.add(group);
        continue;
      }

      final bool hasNextPitched =
          i + 1 < rawGroups.length &&
          rawGroups[i + 1].first.isPitched &&
          _groupDurationMs(rawGroups[i + 1]) >= effectiveMinDur;
      final bool hasPrevPitched =
          consolidated.isNotEmpty && consolidated.last.first.isPitched;

      if (hasNextPitched && !rawGroups[i + 1].first.isOnset) {
        final next = rawGroups[i + 1];
        final extraFirst = UnifiedPitchFrame(
          timeMs: group.first.timeMs,
          durationMs: durMs + next.first.durationMs,
          isPitched: next.first.isPitched,
          midiNumber: next.first.midiNumber,
          noteName: next.first.noteName,
          pitchHz: next.first.pitchHz,
          centsDeviation: next.first.centsDeviation,
          energyRms: next.first.energyRms,
          clarity: next.first.clarity,
          isOnset: group.first.isOnset || next.first.isOnset,
          isAutoTuned: next.first.isAutoTuned,
        );
        rawGroups[i + 1] = [extraFirst, ...next.sublist(1)];
      } else if (hasPrevPitched && !group.first.isOnset) {
        final prev = consolidated.last;
        final last = prev.last;
        prev[prev.length - 1] = UnifiedPitchFrame(
          timeMs: last.timeMs,
          durationMs: last.durationMs + durMs,
          isPitched: last.isPitched,
          midiNumber: last.midiNumber,
          noteName: last.noteName,
          pitchHz: last.pitchHz,
          centsDeviation: last.centsDeviation,
          energyRms: last.energyRms,
          clarity: last.clarity,
          isOnset: last.isOnset,
          isAutoTuned: last.isAutoTuned,
        );
      }
    }

    // 3. Construir segmentos finales fusionando silencios contiguos resultantes
    final segments = <UnifiedTranscriptionSegment>[];
    for (final group in consolidated) {
      final bool isPitched = group.first.isPitched;
      final int startMs = group.first.timeMs;
      final double durMs = _groupDurationMs(group);
      final int endMs = startMs + durMs.round();

      if (!isPitched) {
        if (segments.isNotEmpty && !segments.last.isPitched) {
          final prev = segments.removeLast();
          segments.add(
            UnifiedTranscriptionSegment(
              isPitched: false,
              midiNumber: 0,
              noteName: '--',
              pitchHz: 0.0,
              startMs: prev.startMs,
              endMs: endMs,
              durationMs: prev.durationMs + durMs,
            ),
          );
        } else {
          segments.add(
            UnifiedTranscriptionSegment(
              isPitched: false,
              midiNumber: 0,
              noteName: '--',
              pitchHz: 0.0,
              startMs: startMs,
              endMs: endMs,
              durationMs: durMs,
            ),
          );
        }
        continue;
      }

      // Calcular frecuencia, cents promedio, claridad y energía del grupo
      double freqSum = 0.0;
      double absCentsSum = 0.0;
      double centsSum = 0.0;
      double claritySum = 0.0;
      double rmsSum = 0.0;
      bool anyAutoTuned = false;
      for (final f in group) {
        freqSum += f.pitchHz;
        absCentsSum += f.centsDeviation.abs();
        centsSum += f.centsDeviation;
        claritySum += f.clarity;
        rmsSum += f.energyRms;
        if (f.isAutoTuned) anyAutoTuned = true;
      }
      final int n = group.length;
      final double avgHz = freqSum / n;
      final double avgAbsCents = absCentsSum / n;
      final double meanCents = centsSum / n;
      final double avgClarity = (claritySum / n).clamp(0.0, 1.0);
      final double avgRms = rmsSum / n;

      double centsVar = 0.0;
      for (final f in group) {
        final d = f.centsDeviation - meanCents;
        centsVar += d * d;
      }
      final double centsStdDev = n > 1 ? math.sqrt(centsVar / n) : 0.0;

      final double snrFactor = effectiveSilence > 0 && avgRms > 0
          ? (avgRms / (effectiveSilence * 4.0)).clamp(0.35, 1.0)
          : 1.0;
      final double clarityScore = (avgClarity * (0.75 + 0.25 * snrFactor))
          .clamp(0.0, 1.0);
      final double centsPenalty = (avgAbsCents / 45.0).clamp(0.0, 1.0);
      final double jitterPenalty = (centsStdDev / 35.0).clamp(0.0, 0.5);
      final double stabilityScore =
          (1.0 - centsPenalty * 0.85 - jitterPenalty * 0.15).clamp(0.0, 1.0);
      final double durationScore = (durMs / 150.0).clamp(0.25, 1.0);

      final double confidence =
          (0.40 * clarityScore + 0.45 * stabilityScore + 0.15 * durationScore)
              .clamp(0.0, 1.0);
      final bool isUncertain = confidence < confidenceThreshold;
      String? uncertaintyReason;
      if (isUncertain) {
        if (clarityScore <= stabilityScore && clarityScore <= durationScore) {
          uncertaintyReason = 'low_clarity';
        } else if (stabilityScore <= durationScore) {
          uncertaintyReason = 'unstable_pitch';
        } else {
          uncertaintyReason = 'short_duration';
        }
      }

      final note = NoteEntity.fromFrequency(avgHz, a4Ref: a4Ref);

      segments.add(
        UnifiedTranscriptionSegment(
          isPitched: true,
          midiNumber: note.midiNumber,
          noteName: note.name,
          pitchHz: avgHz,
          startMs: startMs,
          endMs: endMs,
          durationMs: durMs,
          averageAbsCents: avgAbsCents,
          hasAutoTuneData: anyAutoTuned,
          confidence: confidence,
          isUncertain: isUncertain,
          uncertaintyReason: uncertaintyReason,
        ),
      );
    }

    return segments;
  }

  double _groupDurationMs(List<UnifiedPitchFrame> group) {
    double total = 0.0;
    for (final f in group) {
      total += f.durationMs;
    }
    if (group.length > 1) {
      final span =
          (group.last.timeMs - group.first.timeMs) + group.last.durationMs;
      return math.max(total, span);
    }
    return total;
  }

  /// Cuantiza segmentos con marcas temporales absolutas (`startMs`, `endMs`) sobre
  /// la rejilla canonica `PPQ = 960` sin deriva acumulada, soportando figuras
  /// mayores a 16 semicorcheas con ligaduras (`isTied` / `tieStop`) y tresillos opcionales.
  static List<MeasureEntity> quantizeSegmentsToMeasures960({
    required List<({bool isPitched, String noteName, int startMs, int endMs})>
    segments,
    required int bpm,
    required TimeSignature timeSignature,
    bool allowTriplets = false,
    int ticksPerQuarter = ppq,
  }) {
    final bool isLegacy = ticksPerQuarter == legacyTicksPerQuarter;
    final int totalTicksInMeasure = timeSignature.totalTicksForPpq(
      ticksPerQuarter,
    );
    final tempoMap = TempoMap.constant(bpm.toDouble());
    final int minGridStep960 = isLegacy
        ? legacyTickToPpq960Factor
        : (allowTriplets ? 160 : 240);

    final parsedEvents =
        <({String noteName, bool isRest, int durationTicks960})>[];
    int timelineCursor960 = 0;

    for (final seg in segments) {
      if (!seg.isPitched) {
        continue;
      }

      final int rawStart960 = msToTicks(seg.startMs.toDouble(), tempoMap);
      final int rawEnd960 = msToTicks(seg.endMs.toDouble(), tempoMap);
      final int qStart960 = RhythmicQuantizer.quantizeAbsoluteTick960(
        rawStart960,
        allowTriplets: allowTriplets,
      );
      final int qEnd960 = RhythmicQuantizer.quantizeAbsoluteTick960(
        rawEnd960,
        allowTriplets: allowTriplets,
      );

      final int effectiveStart960 = math.max(timelineCursor960, qStart960);
      if (effectiveStart960 > timelineCursor960) {
        final int restGap960 = effectiveStart960 - timelineCursor960;
        if (restGap960 >= minGridStep960) {
          parsedEvents.add((
            noteName: '',
            isRest: true,
            durationTicks960: restGap960,
          ));
          timelineCursor960 = effectiveStart960;
        }
      }

      final int noteDur960 = math.max(
        minGridStep960,
        qEnd960 - timelineCursor960,
      );
      parsedEvents.add((
        noteName: seg.noteName,
        isRest: false,
        durationTicks960: noteDur960,
      ));
      timelineCursor960 += noteDur960;
    }

    final measures = <MeasureEntity>[];
    int measureIndex = 0;
    var currentMeasureNotes = <HierarchicalNote>[];
    int currentTickInMeasure = 0;

    for (final event in parsedEvents) {
      int remainingTicks = isLegacy
          ? math.max(
              1,
              (event.durationTicks960 / legacyTickToPpq960Factor).round(),
            )
          : event.durationTicks960;
      bool continuingTie = false;

      while (remainingTicks > 0) {
        final spaceInMeasure = totalTicksInMeasure - currentTickInMeasure;
        final ticksToFit = math.min(remainingTicks, spaceInMeasure);
        final bool hasMoreAfterThis = (remainingTicks - ticksToFit) > 0;

        if (event.isRest) {
          currentMeasureNotes.add(
            HierarchicalNote.rest(
              startTick: currentTickInMeasure,
              durationTicks: ticksToFit,
            ),
          );
        } else if (isLegacy) {
          currentMeasureNotes.add(
            HierarchicalNote.note(
              startTick: currentTickInMeasure,
              durationTicks: ticksToFit,
              noteName: event.noteName,
              isTied: hasMoreAfterThis,
              tieStop: continuingTie,
            ),
          );
        } else {
          final parts = RhythmicQuantizer.decomposeDuration960(
            ticksToFit,
            allowTriplets: allowTriplets,
          );
          int localCursor = currentTickInMeasure;
          for (int pIdx = 0; pIdx < parts.length; pIdx++) {
            final partDur = parts[pIdx];
            final bool isLastPartInMeasure = pIdx == parts.length - 1;
            final bool tieStartFlag = !isLastPartInMeasure || hasMoreAfterThis;
            final bool tieStopFlag = continuingTie || pIdx > 0;
            currentMeasureNotes.add(
              HierarchicalNote.note(
                startTick: localCursor,
                durationTicks: partDur,
                noteName: event.noteName,
                isTied: tieStartFlag,
                tieStop: tieStopFlag,
              ),
            );
            localCursor += partDur;
          }
        }

        continuingTie = !event.isRest && hasMoreAfterThis;
        currentTickInMeasure += ticksToFit;
        remainingTicks -= ticksToFit;

        if (currentTickInMeasure >= totalTicksInMeasure) {
          measures.add(
            MeasureEntity(
              index: measureIndex++,
              timeSignature: timeSignature,
              ticksPerQuarter: ticksPerQuarter,
              notes: List.unmodifiable(currentMeasureNotes),
            ),
          );
          currentMeasureNotes = [];
          currentTickInMeasure = 0;
        }
      }
    }

    if (currentMeasureNotes.isNotEmpty) {
      if (currentTickInMeasure < totalTicksInMeasure) {
        currentMeasureNotes.add(
          HierarchicalNote.rest(
            startTick: currentTickInMeasure,
            durationTicks: totalTicksInMeasure - currentTickInMeasure,
          ),
        );
      }
      measures.add(
        MeasureEntity(
          index: measureIndex,
          timeSignature: timeSignature,
          ticksPerQuarter: ticksPerQuarter,
          notes: List.unmodifiable(currentMeasureNotes),
        ),
      );
    }

    // Recortar compases iniciales 100% silencio si existen compases posteriores con notas
    if (measures.length > 1 &&
        measures.any((m) => m.notes.any((n) => !n.isRest))) {
      while (measures.length > 1 &&
          measures.first.notes.every((n) => n.isRest)) {
        measures.removeAt(0);
      }
      for (int i = 0; i < measures.length; i++) {
        if (measures[i].index != i) {
          measures[i] = MeasureEntity(
            index: i,
            timeSignature: measures[i].timeSignature,
            ticksPerQuarter: measures[i].ticksPerQuarter,
            notes: measures[i].notes,
          );
        }
      }
    }

    if (measures.isEmpty) {
      measures.add(
        MeasureEntity(
          index: 0,
          timeSignature: timeSignature,
          ticksPerQuarter: ticksPerQuarter,
          notes: [
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: totalTicksInMeasure,
            ),
          ],
        ),
      );
    }

    return measures;
  }

  /// Estima el tempo en BPM a partir de intervalos inter-onset (IOI) combinados
  /// de [onsetResult] y los inicios de [segments] con tono.
  static int estimateTempoBpm({
    required OnsetDetectionResult onsetResult,
    required List<UnifiedTranscriptionSegment> segments,
    int fallbackBpm = 120,
  }) {
    final rawTimes = <int>[
      ...onsetResult.onsetTimesMs,
      for (final seg in segments)
        if (seg.isPitched) seg.startMs,
    ]..sort();

    if (rawTimes.length < 2) return fallbackBpm.clamp(40, 240);

    // Deduplicar eventos dentro de 40 ms para evitar doble conteo onset+segmento
    final events = <int>[rawTimes.first];
    for (int i = 1; i < rawTimes.length; i++) {
      if (rawTimes[i] - events.last >= 40) {
        events.add(rawTimes[i]);
      }
    }
    if (events.length < 2) return fallbackBpm.clamp(40, 240);

    final candidates = <({double bpm, double weight})>[];
    for (int i = 1; i < events.length; i++) {
      final int dtMs = events[i] - events[i - 1];
      if (dtMs < 120 || dtMs > 2500) continue;
      double bpm = 60000.0 / dtMs;
      double weight = 1.0;
      while (bpm < 60.0) {
        bpm *= 2.0;
        weight = 0.85;
      }
      while (bpm > 180.0) {
        bpm *= 0.5;
        weight = 0.85;
      }
      candidates.add((bpm: bpm, weight: weight));
    }
    if (candidates.isEmpty) return fallbackBpm.clamp(40, 240);

    // Histograma suavizado triangular (radio 4 BPM) sobre [40, 240]
    const int minBpm = 40;
    const int maxBpm = 240;
    final scores = List<double>.filled(maxBpm - minBpm + 1, 0.0);
    for (final c in candidates) {
      final int center = c.bpm.round().clamp(minBpm, maxBpm);
      for (
        int b = math.max(minBpm, center - 4);
        b <= math.min(maxBpm, center + 4);
        b++
      ) {
        final double dist = (b - c.bpm).abs();
        final double kernel = math.max(0.0, 1.0 - dist / 5.0);
        scores[b - minBpm] += c.weight * kernel;
      }
    }

    int bestBin = 0;
    double bestScore = -1.0;
    for (int i = 0; i < scores.length; i++) {
      if (scores[i] > bestScore) {
        bestScore = scores[i];
        bestBin = i;
      }
    }
    final int peakBpm = minBpm + bestBin;

    double num = 0.0;
    double den = 0.0;
    for (final c in candidates) {
      if ((c.bpm - peakBpm).abs() <= 5.0) {
        num += c.bpm * c.weight;
        den += c.weight;
      }
    }
    if (den <= 0.0) return peakBpm;
    return num ~/ den == 0
        ? peakBpm
        : (num / den).round().clamp(minBpm, maxBpm);
  }

  /// Estima la tonalidad musical mediante correlación de Pearson contra los 24
  /// perfiles tonales de Krumhansl-Schmuckler ponderados por duración y confianza.
  static String? estimateKeyKrumhanslSchmuckler(
    List<UnifiedTranscriptionSegment> segments,
  ) {
    final chroma = List<double>.filled(12, 0.0);
    double totalWeight = 0.0;
    for (final seg in segments) {
      if (!seg.isPitched) continue;
      final int pc = ((seg.midiNumber % 12) + 12) % 12;
      final double w = seg.durationMs * (0.5 + 0.5 * seg.confidence);
      chroma[pc] += w;
      totalWeight += w;
    }
    if (totalWeight <= 0.0) return null;

    const majorProfile = [
      6.35,
      2.23,
      3.48,
      2.33,
      4.38,
      4.09,
      2.52,
      5.19,
      2.39,
      3.66,
      2.29,
      2.88,
    ];
    const minorProfile = [
      6.33,
      2.68,
      3.52,
      5.38,
      2.60,
      3.53,
      2.54,
      4.75,
      3.98,
      2.69,
      3.34,
      3.17,
    ];
    const pitchNames = [
      'C',
      'C#',
      'D',
      'Eb',
      'E',
      'F',
      'F#',
      'G',
      'Ab',
      'A',
      'Bb',
      'B',
    ];

    int bestPc = 0;
    bool bestIsMinor = false;
    double bestCorr = double.negativeInfinity;

    for (int tonic = 0; tonic < 12; tonic++) {
      final majCorr = _pearsonCorrelation(chroma, majorProfile, tonic);
      if (majCorr > bestCorr) {
        bestCorr = majCorr;
        bestPc = tonic;
        bestIsMinor = false;
      }
      final minCorr = _pearsonCorrelation(chroma, minorProfile, tonic);
      if (minCorr > bestCorr) {
        bestCorr = minCorr;
        bestPc = tonic;
        bestIsMinor = true;
      }
    }

    return '${pitchNames[bestPc]} ${bestIsMinor ? 'minor' : 'major'}';
  }

  static double _pearsonCorrelation(
    List<double> chroma,
    List<double> profile,
    int shift,
  ) {
    double sumX = 0.0;
    double sumY = 0.0;
    for (int i = 0; i < 12; i++) {
      sumX += chroma[(i + shift) % 12];
      sumY += profile[i];
    }
    final double meanX = sumX / 12.0;
    final double meanY = sumY / 12.0;

    double num = 0.0;
    double denX = 0.0;
    double denY = 0.0;
    for (int i = 0; i < 12; i++) {
      final double dx = chroma[(i + shift) % 12] - meanX;
      final double dy = profile[i] - meanY;
      num += dx * dy;
      denX += dx * dx;
      denY += dy * dy;
    }
    final double den = math.sqrt(denX * denY);
    return den > 0.0 ? num / den : 0.0;
  }

  static String _buildSummary({
    required TranscriptionSourceMode mode,
    required int estimatedBpm,
    required int effectiveBpm,
    required String? estimatedKey,
    required int totalNotes,
    required double averageConfidence,
    required int uncertainCount,
  }) {
    final keyPart = estimatedKey ?? 'Unknown';
    final confPct = (averageConfidence * 100.0).round();
    final bpmPart = estimatedBpm == effectiveBpm
        ? '$effectiveBpm BPM'
        : '$effectiveBpm BPM (estimated $estimatedBpm BPM)';
    return 'Mode: ${mode.name} | Tempo: $bpmPart | Key: $keyPart | '
        'Notes: $totalNotes | Avg confidence: $confPct% | '
        'Uncertain spans: $uncertainCount';
  }

  UnifiedTranscriptionResult _emptyResult({
    required String title,
    required int bpm,
    required TimeSignature timeSignature,
    OnsetDetectionResult onsetResult = OnsetDetectionResult.empty,
    TranscriptionSourceMode mode = TranscriptionSourceMode.instrument,
  }) {
    return UnifiedTranscriptionResult(
      score: HierarchicalScore(
        title: title,
        baseBpm: bpm,
        schemaVersion: ticksPerQuarter == ppq
            ? HierarchicalScore.currentSchemaVersion
            : HierarchicalScore.legacySchemaVersion,
        ticksPerQuarter: ticksPerQuarter,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: timeSignature,
            ticksPerQuarter: ticksPerQuarter,
            notes: [
              HierarchicalNote.rest(
                startTick: 0,
                durationTicks: timeSignature.totalTicksForPpq(ticksPerQuarter),
              ),
            ],
          ),
        ],
      ),
      segments: const [],
      onsetResult: onsetResult,
      totalNotes: 0,
      averageCentsError: 0.0,
      autoTunedNotesCount: 0,
      estimatedBpm: bpm,
      estimatedKey: null,
      averageConfidence: 0.0,
      uncertainSpans: const [],
      mode: mode,
      summary: 'Mode: ${mode.name} | No pitched notes detected.',
    );
  }
}
