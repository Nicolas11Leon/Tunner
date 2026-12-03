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
import '../../sheet_music/domain/score_tree.dart';
import '../../tuner/domain/mcleod_pitch_method.dart';
import '../../tuner/domain/note_entity.dart';
import 'live_transcription_engine.dart';
import 'onset_detector.dart';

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
  });
}

/// Resultado unificado de transcripción con partitura y métricas de afinación.
class UnifiedTranscriptionResult {
  final HierarchicalScore score;
  final List<UnifiedTranscriptionSegment> segments;
  final OnsetDetectionResult onsetResult;
  final int totalNotes;
  final double averageCentsError;
  final int autoTunedNotesCount;

  const UnifiedTranscriptionResult({
    required this.score,
    required this.segments,
    required this.onsetResult,
    required this.totalNotes,
    required this.averageCentsError,
    required this.autoTunedNotesCount,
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
  UnifiedTranscriptionResult transcribeWavBytes({
    required Uint8List wavBytes,
    String title = 'Transcripción de Audio',
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    double a4Ref = 440.0,
  }) {
    final safeBpm = bpm.clamp(20, 320);
    if (wavBytes.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: safeBpm,
        timeSignature: timeSignature,
      );
    }

    final decoded = OfflineWavDecoder.decode(wavBytes);
    return transcribeSamples(
      samples: decoded.samples,
      sampleRate: decoded.sampleRate,
      title: title,
      bpm: safeBpm,
      timeSignature: timeSignature,
      a4Ref: a4Ref,
    );
  }

  /// Transcribe muestras PCM monofónicas normalizadas `[-1.0, 1.0]`.
  UnifiedTranscriptionResult transcribeSamples({
    required Float64List samples,
    required int sampleRate,
    String title = 'Transcripción de Audio',
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    double a4Ref = 440.0,
  }) {
    final safeBpm = bpm.clamp(20, 320);
    final safeSr = sampleRate > 0 ? sampleRate : 44100;

    if (samples.length < math.min(64, windowSize)) {
      return _emptyResult(
        title: title,
        bpm: safeBpm,
        timeSignature: timeSignature,
      );
    }

    final effectiveWindow = math.min(windowSize, samples.length);
    final availableSpan = samples.length - effectiveWindow;
    final rawTotalFrames = availableSpan <= 0
        ? 1
        : (availableSpan ~/ hopSize) + 1;
    final int effectiveHop = rawTotalFrames > maxAnalysisFrames
        ? math.max(hopSize, availableSpan ~/ maxAnalysisFrames)
        : hopSize;
    final int totalFrames = availableSpan <= 0
        ? 1
        : (rawTotalFrames > maxAnalysisFrames
              ? math.min(maxAnalysisFrames, (availableSpan ~/ effectiveHop) + 1)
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
        silenceRms: silenceRms,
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
      minClarity: minClarity,
      silenceThreshold: silenceRms,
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
            acc += window[base + k];
          }
          decimatedWindow[i] = acc * invDec;
        }
        mpmWindow = decimatedWindow;
      } else {
        mpmWindow = window;
      }

      var detection = mpm.estimatePitch(mpmWindow, sampleRate: mpmSampleRate);

      // Respaldo de ventana larga (4096) para fundamentales graves (< 55 Hz, ej. A0 = 27.5 Hz)
      if ((!detection.pitched || detection.clarity < minClarity) &&
          rms > silenceRms * 2.0 &&
          lowFreqWindow > effectiveWindow) {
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
            lfDetection.clarity >= minClarity &&
            lfDetection.pitchHz >= 25.0) {
          detection = lfDetection;
        }
      }
      if (detection.pitched &&
          detection.clarity >= minClarity &&
          detection.pitchHz >= 25.0) {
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
            isOnset: isOnset,
          ),
        );
      }
    }

    return transcribeFrames(
      frames: frames,
      onsetResult: onsetResult,
      title: title,
      bpm: safeBpm,
      timeSignature: timeSignature,
    );
  }

  /// Convierte una lista de [TimedPitchSample] en un resultado unificado.
  UnifiedTranscriptionResult transcribePitchTrack({
    required List<TimedPitchSample> pitchTrack,
    String title = 'Transcripción de Audio',
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    bool preferCorrectedPitch = false,
  }) {
    final safeBpm = bpm.clamp(20, 320);
    if (pitchTrack.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: safeBpm,
        timeSignature: timeSignature,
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
      bpm: safeBpm,
      timeSignature: timeSignature,
    );
  }

  /// Segmenta y cuantiza una secuencia de [UnifiedPitchFrame] a [HierarchicalScore].
  UnifiedTranscriptionResult transcribeFrames({
    required List<UnifiedPitchFrame> frames,
    OnsetDetectionResult onsetResult = OnsetDetectionResult.empty,
    String title = 'Transcripción de Audio',
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    final safeBpm = bpm.clamp(20, 320);
    if (frames.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: safeBpm,
        timeSignature: timeSignature,
      );
    }

    final segments = segmentFrames(frames);
    final pitchedSegments = segments.where((s) => s.isPitched).toList();

    if (pitchedSegments.isEmpty) {
      return _emptyResult(
        title: title,
        bpm: safeBpm,
        timeSignature: timeSignature,
        onsetResult: onsetResult,
      );
    }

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
      bpm: safeBpm,
      timeSignature: timeSignature,
      allowTriplets: allowTriplets,
      ticksPerQuarter: ticksPerQuarter,
    );

    int totalNotes = 0;
    double centsSum = 0.0;
    int autoTunedCount = 0;
    for (final seg in pitchedSegments) {
      totalNotes++;
      centsSum += seg.averageAbsCents;
      if (seg.hasAutoTuneData) autoTunedCount++;
    }

    return UnifiedTranscriptionResult(
      score: HierarchicalScore(
        title: title,
        baseBpm: safeBpm,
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
    );
  }

  /// Segmenta [frames] dividiendo en cambios de altura, silencios o eventos de
  /// re-articulación (`isOnset`), absorbiendo transitorios de frontera < 45 ms
  /// y descartando ráfagas de ruido aisladas < 50 ms.
  List<UnifiedTranscriptionSegment> segmentFrames(
    List<UnifiedPitchFrame> frames,
  ) {
    if (frames.isEmpty) return const [];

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

    // 2. Absorber micro-transitorios de frontera (< minNoteDurationMs) adyacentes
    // a notas reales (por ejemplo 1 frame de transición Do#4 entre Do4 y Re4).
    final consolidated = <List<UnifiedPitchFrame>>[];
    for (int i = 0; i < rawGroups.length; i++) {
      final group = rawGroups[i];
      final bool isPitched = group.first.isPitched;
      final double durMs = _groupDurationMs(group);

      if (!isPitched || durMs >= minNoteDurationMs) {
        consolidated.add(group);
        continue;
      }

      // Micro-grupo con tono (< 50 ms): si el siguiente grupo también tiene tono
      // y es válido, absorber la duración en el siguiente grupo (o en el anterior
      // si hay un onset en el siguiente).
      final bool hasNextPitched =
          i + 1 < rawGroups.length &&
          rawGroups[i + 1].first.isPitched &&
          _groupDurationMs(rawGroups[i + 1]) >= minNoteDurationMs;
      final bool hasPrevPitched =
          consolidated.isNotEmpty && consolidated.last.first.isPitched;

      if (hasNextPitched && !rawGroups[i + 1].first.isOnset) {
        // Extender duración al siguiente grupo sin contaminar su pitch dominante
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
          isOnset: last.isOnset,
          isAutoTuned: last.isAutoTuned,
        );
      }
      // Si está rodeado de silencio (transitorio aislado < 50 ms), se descarta.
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

      // Calcular frecuencia y cents promedio del grupo
      double freqSum = 0.0;
      double absCentsSum = 0.0;
      bool anyAutoTuned = false;
      for (final f in group) {
        freqSum += f.pitchHz;
        absCentsSum += f.centsDeviation.abs();
        if (f.isAutoTuned) anyAutoTuned = true;
      }
      final double avgHz = freqSum / group.length;
      final note = NoteEntity.fromFrequency(avgHz);

      segments.add(
        UnifiedTranscriptionSegment(
          isPitched: true,
          midiNumber: note.midiNumber,
          noteName: note.name,
          pitchHz: avgHz,
          startMs: startMs,
          endMs: endMs,
          durationMs: durMs,
          averageAbsCents: absCentsSum / group.length,
          hasAutoTuneData: anyAutoTuned,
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

  UnifiedTranscriptionResult _emptyResult({
    required String title,
    required int bpm,
    required TimeSignature timeSignature,
    OnsetDetectionResult onsetResult = OnsetDetectionResult.empty,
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
    );
  }
}
