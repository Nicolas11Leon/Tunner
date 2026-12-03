import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/audio/domain/audio_resampler.dart';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/offline_master_limiter.dart';
import '../../../core/domain/theory/theory.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import '../../practice_recorder/domain/practice_recording_entity.dart';
import '../../universal_importer/domain/canonical_midi_exporter.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import 'offline_score_wav_renderer.dart';
import 'pcm_wav_synthesizer.dart';
import 'polyphonic/polyphonic_voice_pool.dart';
import 'sf2/i_soundfont_synthesizer_service.dart';
import 'stem_export_entity.dart';

/// Motor matemático en Pure Dart para la síntesis de pistas de audio (stems),
/// mezcla multicanal con limitación analógica suave y exportación MIDI.
class StemAudioSynthesizer {
  final OfflineScoreWavRenderer _scoreRenderer;

  const StemAudioSynthesizer({
    OfflineScoreWavRenderer scoreRenderer = const OfflineScoreWavRenderer(),
  }) : _scoreRenderer = scoreRenderer;

  /// Frecuencia de muestreo estándar para masterización digital (44100 Hz).
  static const int defaultSampleRate = 44100;

  /// Ticks de Tunner por negra (4 ticks = 1 beat).
  static const int ticksPerBeat = 4;

  /// Calcula la duración total en segundos de una partitura jerárquica a un tempo dado.
  double calculateScoreDurationSeconds({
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
    for (final m in score.measures) {
      totalTicks960 += m.timeSignature.totalTicks960;
    }
    return math.max(1.0, ticksToMs(totalTicks960, effectiveTempoMap) / 1000.0);
  }

  /// Convierte un número de nota MIDI a su frecuencia fundamental $f_0$ en Hz (con referencia A4 configurable, por defecto 440 Hz).
  static double midiPitchToFrequency(
    int midiPitch, {
    double referencePitchHz = 440.0,
  }) {
    final safeRef = (referencePitchHz > 0.0 && referencePitchHz.isFinite)
        ? referencePitchHz
        : 440.0;
    return PitchConverter.midiToFrequency(midiPitch, a4: safeRef);
  }

  /// Sintetiza el stem de la melodía de la partitura como arreglo PCM Float64.
  /// Soporta calibracion [a4Ref] configurable, banco SF2 opcional y pool polifonico
  /// con fallback aditivo limpio cuando no hay SF2 cargado.
  Float64List synthesizeMelodySamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    if (score.measures.isEmpty) return Float64List(totalSamples);

    if (soundFontService != null || polyphonicPool != null) {
      return _scoreRenderer.renderScoreSamples(
        score: score,
        bpm: bpm,
        sampleRate: sampleRate,
        totalSamples: totalSamples,
        a4Ref: a4Ref,
        soundFontService: soundFontService,
        sf2Patch: sf2Patch,
        polyphonicPool: polyphonicPool,
      );
    }

    final buffer = Float64List(totalSamples);
    final safeBpm = bpm.clamp(20, 300);
    final effectiveTempoMap = (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());

    int currentMeasureStartTick960 = 0;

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
            note.noteName == "--" ||
            note.noteName.toLowerCase() == "rest" ||
            note.noteName.isEmpty;

        if (!isRest) {
          final midiPitch = CanonicalMidiExporter.noteNameToMidiPitch(
            note.noteName,
          );
          final frequency = midiPitchToFrequency(
            midiPitch,
            referencePitchHz: a4Ref,
          );

          final absStart960 =
              currentMeasureStartTick960 + (note.startTick * measureScale);
          final absEnd960 = absStart960 + (note.durationTicks * measureScale);
          final noteStartSeconds =
              ticksToMs(absStart960, effectiveTempoMap) / 1000.0;
          final noteDurationSeconds =
              (ticksToMs(absEnd960, effectiveTempoMap) -
                  ticksToMs(absStart960, effectiveTempoMap)) /
              1000.0;

          final startSample = (noteStartSeconds * sampleRate).round();
          final noteTotalSamples = (noteDurationSeconds * sampleRate).round();
          final endSample = math.min(
            totalSamples,
            startSample + noteTotalSamples,
          );

          if (startSample < totalSamples && endSample > startSample) {
            final activeLength = endSample - startSample;
            // Generar envolvente ADSR suave para evitar clics
            final attackSamples = math.min(
              (sampleRate * 0.015).round(),
              (activeLength * 0.15).round(),
            );
            final releaseSamples = math.min(
              (sampleRate * 0.025).round(),
              (activeLength * 0.20).round(),
            );
            final releaseStartIndex = math.max(
              0,
              activeLength - releaseSamples,
            );

            for (int s = 0; s < activeLength; s++) {
              final int sampleIndex = startSample + s;
              if (sampleIndex >= totalSamples) break;

              final double t = s / sampleRate;

              double envelope = 0.85;
              if (s < attackSamples && attackSamples > 0) {
                envelope = s / attackSamples;
              } else if (s >= releaseStartIndex && releaseSamples > 0) {
                envelope =
                    0.85 * (1.0 - (s - releaseStartIndex) / releaseSamples);
              }

              // Síntesis aditiva (armónicos ricos para timbre de viento/cuerda)
              final double signal =
                  0.75 * math.sin(2.0 * math.pi * frequency * t) +
                  0.18 * math.sin(4.0 * math.pi * frequency * t) +
                  0.07 * math.sin(6.0 * math.pi * frequency * t);

              buffer[sampleIndex] += signal * envelope * 24000.0;
            }
          }
        }
      }
      currentMeasureStartTick960 += measure.timeSignature.totalTicks960;
    }

    return buffer;
  }

  /// Sintetiza el stem de clics métricos del metrónomo como arreglo PCM.
  Float64List synthesizeMetronomeSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = defaultSampleRate,
    required int totalSamples,
  }) {
    final buffer = Float64List(totalSamples);
    if (score.measures.isEmpty) return buffer;

    final safeBpm = bpm.clamp(20, 300);
    final effectiveTempoMap = (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());

    int currentMeasureStartTick960 = 0;

    for (final measure in score.measures) {
      final beatOffsets = measure.timeSignature.toTheory().beatStartTicks;

      for (int b = 0; b < beatOffsets.length; b++) {
        final beatTick960 = currentMeasureStartTick960 + beatOffsets[b];
        final beatStartSec = ticksToMs(beatTick960, effectiveTempoMap) / 1000.0;
        final beatStartSample = (beatStartSec * sampleRate).round();
        if (beatStartSample >= totalSamples) break;

        final isDownbeat = (b == 0);
        final clickBytes = PcmWavSynthesizer.generateMetronomeClickWav(
          isDownbeat: isDownbeat,
          sampleRate: sampleRate,
        );

        // Extraer muestras PCM de los datos del WAV (después de la cabecera de 44 bytes)
        final pcmData = ByteData.sublistView(clickBytes, 44);
        final clickSampleCount = pcmData.lengthInBytes ~/ 2;

        for (int c = 0; c < clickSampleCount; c++) {
          final targetIndex = beatStartSample + c;
          if (targetIndex >= totalSamples) break;
          final sampleVal = pcmData.getInt16(c * 2, Endian.little);
          buffer[targetIndex] += sampleVal.toDouble();
        }
      }

      currentMeasureStartTick960 += measure.timeSignature.totalTicks960;
    }

    return buffer;
  }

  /// Sintetiza el stem de acompañamiento armónico (pads/acordes de fondo).
  Float64List synthesizeAccompanimentSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? sf2Patch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final buffer = Float64List(totalSamples);
    if (score.measures.isEmpty) return buffer;

    final safeBpm = bpm.clamp(20, 300);
    final effectiveTempoMap = (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());
    int currentMeasureStartTick960 = 0;

    if (soundFontService != null || polyphonicPool != null) {
      final chordEvents = <OfflineNoteEvent>[];
      for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
        final measure = score.measures[mIdx];
        final measureTicks960 = measure.timeSignature.totalTicks960;
        final measureStartSec =
            ticksToMs(currentMeasureStartTick960, effectiveTempoMap) / 1000.0;
        final measureEndSec =
            ticksToMs(
              currentMeasureStartTick960 + measureTicks960,
              effectiveTempoMap,
            ) /
            1000.0;
        final measureDuration = measureEndSec - measureStartSec;

        int rootMidi = 48; // C3
        if (measure.notes.isNotEmpty) {
          final firstNote = measure.notes.firstWhere(
            (n) => !n.isRest && n.noteName != "--" && n.noteName.isNotEmpty,
            orElse: () => measure.notes.first,
          );
          if (!firstNote.isRest &&
              firstNote.noteName != "--" &&
              firstNote.noteName.isNotEmpty) {
            rootMidi =
                CanonicalMidiExporter.noteNameToMidiPitch(firstNote.noteName) -
                12;
            if (rootMidi < 36) rootMidi += 12;
          }
        }

        for (final interval in const [0, 4, 7]) {
          chordEvents.add(
            OfflineNoteEvent(
              startSeconds: measureStartSec,
              durationSeconds: measureDuration,
              midiPitch: (rootMidi + interval).clamp(21, 108),
              velocity: 72,
              patch: sf2Patch,
            ),
          );
        }

        currentMeasureStartTick960 += measureTicks960;
      }

      return _scoreRenderer.renderEventsSamples(
        events: chordEvents,
        totalSamples: totalSamples,
        sampleRate: sampleRate,
        a4Ref: a4Ref,
        soundFontService: soundFontService,
        sf2Patch: sf2Patch,
        polyphonicPool: polyphonicPool,
      );
    }

    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      final measureTicks960 = measure.timeSignature.totalTicks960;
      final measureStartSec =
          ticksToMs(currentMeasureStartTick960, effectiveTempoMap) / 1000.0;
      final measureEndSec =
          ticksToMs(
            currentMeasureStartTick960 + measureTicks960,
            effectiveTempoMap,
          ) /
          1000.0;
      final measureDuration = measureEndSec - measureStartSec;
      final startSample = (measureStartSec * sampleRate).round();
      final measureSamples = (measureDuration * sampleRate).round();
      final endSample = math.min(totalSamples, startSample + measureSamples);

      // Determinar nota tónica aproximada para el acorde
      int rootMidi = 48; // C3
      if (measure.notes.isNotEmpty) {
        final firstNote = measure.notes.firstWhere(
          (n) => n.noteName != "--" && n.noteName.isNotEmpty,
          orElse: () => measure.notes.first,
        );
        if (firstNote.noteName != "--" && firstNote.noteName.isNotEmpty) {
          rootMidi =
              CanonicalMidiExporter.noteNameToMidiPitch(firstNote.noteName) -
              12;
          if (rootMidi < 36) rootMidi += 12;
        }
      }

      final fRoot = midiPitchToFrequency(rootMidi, referencePitchHz: a4Ref);
      final fThird = midiPitchToFrequency(
        rootMidi + 4,
        referencePitchHz: a4Ref,
      ); // Tercera mayor
      final fFifth = midiPitchToFrequency(
        rootMidi + 7,
        referencePitchHz: a4Ref,
      ); // Quinta justa

      final attackSamples = (sampleRate * 0.050).round();
      final releaseSamples = (sampleRate * 0.080).round();
      final activeLength = endSample - startSample;
      final releaseStartIndex = math.max(0, activeLength - releaseSamples);

      for (int s = 0; s < activeLength; s++) {
        final targetIndex = startSample + s;
        if (targetIndex >= totalSamples) break;

        final double t = s / sampleRate;

        double envelope = 0.60;
        if (s < attackSamples && attackSamples > 0) {
          envelope = (s / attackSamples) * 0.60;
        } else if (s >= releaseStartIndex && releaseSamples > 0) {
          envelope = 0.60 * (1.0 - (s - releaseStartIndex) / releaseSamples);
        }

        final double signal =
            0.50 * math.sin(2.0 * math.pi * fRoot * t) +
            0.30 * math.sin(2.0 * math.pi * fThird * t) +
            0.20 * math.sin(2.0 * math.pi * fFifth * t);

        buffer[targetIndex] += signal * envelope * 16000.0;
      }

      currentMeasureStartTick960 += measureTicks960;
    }

    return buffer;
  }

  /// Sintetiza un stem de audio adaptado al rol tímbrico e instrumentación de la pista [track].
  Float64List synthesizeTrackSamples({
    required AudioTrack track,
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = defaultSampleRate,
    required int totalSamples,
    double a4Ref = 440.0,
  }) {
    final buffer = Float64List(totalSamples);
    if (score.measures.isEmpty) return buffer;

    // Multiplicador armónico adaptativo según el icono o id del instrumento
    double freqMultiplier = 1.0;
    final icon = track.instrumentIcon.toLowerCase();
    final id = track.id.toLowerCase();

    if (icon == 'bass' || id.contains('bass') || id.contains('bajo')) {
      freqMultiplier = 0.5; // Octava grave
    } else if (icon == 'flute' ||
        id.contains('flute') ||
        id.contains('flauta')) {
      freqMultiplier = 2.0; // Octava aguda
    } else if (icon == 'guitar' ||
        id.contains('guitar') ||
        id.contains('guitarra')) {
      freqMultiplier =
          1.5; // Quinta justa armonica (neutral entre mayor y menor)
    } else {
      freqMultiplier = 1.0; // Registro unisono seguro sin disonancias modales
    }

    final safeBpm = bpm.clamp(20, 300);
    final effectiveTempoMap = (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());
    int currentMeasureStartTick960 = 0;

    for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
      final measure = score.measures[mIdx];
      final measureScale = measure.ticksPerQuarter == ppq
          ? 1
          : (ppq ~/
                (measure.ticksPerQuarter > 0
                    ? measure.ticksPerQuarter
                    : score.ticksPerQuarter));
      for (final note in measure.notes) {
        if (note.isRest || note.noteName.isEmpty || note.noteName == "--") {
          continue;
        }

        final double baseFreq = NoteEntity.frequencyForNote(
          note.noteName,
          a4Ref: a4Ref,
        );
        if (baseFreq <= 20.0) continue;
        final double noteFreq = (baseFreq * freqMultiplier).clamp(30.0, 4200.0);

        final startTickGlobal960 =
            currentMeasureStartTick960 + (note.startTick * measureScale);
        final endTickGlobal960 =
            startTickGlobal960 + (note.durationTicks * measureScale);
        final noteStartSec =
            ticksToMs(startTickGlobal960, effectiveTempoMap) / 1000.0;
        final noteEndSec =
            ticksToMs(endTickGlobal960, effectiveTempoMap) / 1000.0;
        final startSample = (noteStartSec * sampleRate).round();
        final noteSamples = ((noteEndSec - noteStartSec) * sampleRate).round();
        final endSample = math.min(totalSamples, startSample + noteSamples);
        final activeLength = endSample - startSample;

        final attackSamples = (sampleRate * 0.015).round();
        final releaseSamples = (sampleRate * 0.030).round();
        final releaseStartIndex = math.max(0, activeLength - releaseSamples);

        for (int s = 0; s < activeLength; s++) {
          final targetIndex = startSample + s;
          if (targetIndex >= totalSamples) break;

          final double t = s / sampleRate;

          double envelope = 0.85;
          if (s < attackSamples && attackSamples > 0) {
            envelope = (s / attackSamples) * 0.85;
          } else if (s >= releaseStartIndex && releaseSamples > 0) {
            envelope = 0.85 * (1.0 - (s - releaseStartIndex) / releaseSamples);
          }

          final double sampleValue =
              (math.sin(2.0 * math.pi * noteFreq * t) +
                  0.35 * math.sin(4.0 * math.pi * noteFreq * t)) *
              envelope *
              22000.0;

          buffer[targetIndex] += sampleValue;
        }
      }
      currentMeasureStartTick960 += measure.timeSignature.totalTicks960;
    }

    return buffer;
  }

  /// Convierte un búfer de muestras en punto flotante (escala PCM 16-bit) a un archivo canónico WAV mono.
  Uint8List floatBufferToWav({
    required Float64List buffer,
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
      inputScale: 32768.0,
    );
  }

  /// Convierte dos búferes de muestras (Izquierda y Derecha, escala PCM 16-bit) a un archivo canónico WAV estéreo (2 canales).
  Uint8List floatStereoBufferToWav({
    required Float64List leftBuffer,
    required Float64List rightBuffer,
    int sampleRate = defaultSampleRate,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    return CanonicalWavCodec.encodeStereo(
      left: leftBuffer,
      right: rightBuffer,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
      inputScale: 32768.0,
    );
  }

  static String _sanitizeFileSlug(String raw, {String fallback = 'track'}) {
    final slug = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_\-]'), '_');
    return slug.isEmpty ? fallback : slug;
  }

  static bool _hasRiffWaveHeader(Uint8List bytes) {
    if (bytes.length < CanonicalWavCodec.standardHeaderBytes) return false;
    return bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45;
  }

  static ({Float64List left, Float64List right, int frameCount})?
  _decodeAndResampleRecordedTake(
    Uint8List? recordedBytes, {
    required int targetSampleRate,
    ResampleQuality quality = ResampleQuality.windowedSinc,
  }) {
    if (recordedBytes == null || recordedBytes.isEmpty) return null;

    if (_hasRiffWaveHeader(recordedBytes)) {
      final decoded = CanonicalWavCodec.decode(recordedBytes);
      if (decoded.frameCount == 0) return null;
      final Float64List srcL =
          decoded.channels >= 2 && decoded.channelSamples.length >= 2
          ? decoded.channelSamples[0]
          : decoded.samples;
      final Float64List srcR =
          decoded.channels >= 2 && decoded.channelSamples.length >= 2
          ? decoded.channelSamples[1]
          : decoded.samples;
      final resampled = AudioResampler.resampleStereo(
        left: srcL,
        right: srcR,
        sourceRate: decoded.sampleRate,
        targetRate: targetSampleRate,
        quality: quality,
      );
      final frames = math.min(resampled.left.length, resampled.right.length);
      if (frames <= 0) return null;
      return (left: resampled.left, right: resampled.right, frameCount: frames);
    }

    // Compatibilidad retroactiva para buffers PCM16 crudos sin cabecera RIFF.
    final int sampleCount = recordedBytes.lengthInBytes ~/ 2;
    if (sampleCount <= 0) return null;
    final view = ByteData.sublistView(recordedBytes);
    final mono = Float64List(sampleCount);
    for (int i = 0; i < sampleCount; i++) {
      mono[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return (left: mono, right: mono, frameCount: sampleCount);
  }

  /// Exporta stems estereo independientes por cada [Part] real de un [FullSongScore],
  /// respetando programa GM real, banco real (incluido banco 128 de percusion) y paneo real,
  /// ademas del master mixdown estereo, toma del usuario opcional y archivo MIDI Format 1.
  ExportBundleResult exportFullSongStemsAndMidi({
    required FullSongScore score,
    int? bpm,
    String? trackTitle,
    MixerConsoleEntity? mixerConsole,
    StemExportConfig config = const StemExportConfig(),
    PracticeRecordingEntity? recordedTake,
    Uint8List? recordedPcmBytes,
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final files = <ExportedStemFile>[];
    final int sampleRate = config.sampleRate;
    final int resolvedBpm = (bpm ?? score.metadata.initialTempo.round()).clamp(
      20,
      300,
    );
    final String resolvedTitle =
        (trackTitle != null && trackTitle.trim().isNotEmpty)
        ? trackTitle.trim()
        : score.metadata.title;
    final String titleSlug = _sanitizeFileSlug(resolvedTitle, fallback: 'song');

    final renderResult = _scoreRenderer.renderFullSong(
      score: score,
      bpm: resolvedBpm,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      soundFontService: soundFontService,
      polyphonicPool: polyphonicPool,
      format: config.sampleFormat,
      enableTpdfDither: config.enableTpdfDither,
    );

    final decodedTake = config.includeRecordedTake
        ? _decodeAndResampleRecordedTake(
            recordedPcmBytes,
            targetSampleRate: sampleRate,
            quality: resampleQuality,
          )
        : null;

    final duration = Duration(
      milliseconds: (renderResult.durationSeconds * 1000.0).round(),
    );
    final int totalFrames = renderResult.masterStereo.frameCount;
    final int mixTotalFrames = decodedTake != null
        ? math.max(totalFrames, decodedTake.frameCount)
        : totalFrames;

    if (config.includeMasterMixdown) {
      final Uint8List masterBytes;
      if (mixerConsole != null || decodedTake != null) {
        final masterL = Float64List(mixTotalFrames);
        final masterR = Float64List(mixTotalFrames);
        if (mixerConsole != null) {
          for (final stem in renderResult.partStems) {
            final hasMatch = mixerConsole.stems.any(
              (t) => t.id == stem.part.id,
            );
            final double gain = hasMatch
                ? mixerConsole.getEffectiveGain(stem.part.id)
                : 1.0;
            if (gain <= 0.0) continue;
            for (int i = 0; i < totalFrames; i++) {
              masterL[i] += stem.stereo.left[i] * gain;
              masterR[i] += stem.stereo.right[i] * gain;
            }
          }
        } else {
          for (int i = 0; i < totalFrames; i++) {
            masterL[i] = renderResult.masterStereo.left[i];
            masterR[i] = renderResult.masterStereo.right[i];
          }
        }
        if (decodedTake != null) {
          final hasTakeTrack =
              mixerConsole != null &&
              mixerConsole.stems.any((t) => t.id == 'recorded_take');
          final double takeGain = hasTakeTrack
              ? mixerConsole.getEffectiveGain('recorded_take')
              : 1.0;
          if (takeGain > 0.0) {
            for (int i = 0; i < decodedTake.frameCount; i++) {
              masterL[i] += decodedTake.left[i] * takeGain;
              masterR[i] += decodedTake.right[i] * takeGain;
            }
          }
          OfflineMasterLimiter.processStereoInPlace(
            left: masterL,
            right: masterR,
            sampleRate: sampleRate,
          );
        }
        masterBytes = CanonicalWavCodec.encodeStereo(
          left: masterL,
          right: masterR,
          sampleRate: sampleRate,
          format: config.sampleFormat,
          enableTpdfDither: config.enableTpdfDither,
          applySoftLimiter: config.sampleFormat != WavSampleFormat.ieeeFloat32,
        );
      } else {
        masterBytes = renderResult.masterWavBytes;
      }

      files.add(
        ExportedStemFile(
          fileName: '${titleSlug}_master_mixdown.wav',
          bytes: masterBytes,
          mimeType: 'audio/wav',
          duration: Duration(
            milliseconds: ((mixTotalFrames / sampleRate) * 1000.0).round(),
          ),
          description:
              'Master Mixdown WAV Estereo 2 Canales ${config.sampleFormat.label} ${(sampleRate / 1000).toStringAsFixed(1)} kHz',
        ),
      );
    }

    if (config.includeIndividualStems) {
      for (int i = 0; i < renderResult.partStems.length; i++) {
        final stem = renderResult.partStems[i];
        final numStr = (i + 1).toString().padLeft(2, '0');
        final partSlug = _sanitizeFileSlug(
          stem.part.id.isNotEmpty ? stem.part.id : stem.part.instrumentId,
          fallback: 'part_$numStr',
        );
        files.add(
          ExportedStemFile(
            fileName: 'stem_${numStr}_$partSlug.wav',
            bytes: stem.wavBytes,
            mimeType: 'audio/wav',
            duration: duration,
            description:
                'Stem estereo de ${stem.part.instrumentId} (GM ${stem.part.gmProgram}, banco ${stem.part.effectiveBank}, ${config.sampleFormat.label})',
          ),
        );
      }

      if (decodedTake != null) {
        final takeWav = CanonicalWavCodec.encodeStereo(
          left: decodedTake.left,
          right: decodedTake.right,
          sampleRate: sampleRate,
          format: config.sampleFormat,
          enableTpdfDither: config.enableTpdfDither,
          applySoftLimiter: config.sampleFormat != WavSampleFormat.ieeeFloat32,
        );
        final numStr = (renderResult.partStems.length + 1).toString().padLeft(
          2,
          '0',
        );
        files.add(
          ExportedStemFile(
            fileName: 'stem_${numStr}_user_recorded_take.wav',
            bytes: takeWav,
            mimeType: 'audio/wav',
            duration:
                recordedTake?.duration ??
                Duration(
                  milliseconds: ((decodedTake.frameCount / sampleRate) * 1000.0)
                      .round(),
                ),
            description:
                'Toma acustica grabada por el microfono (${config.sampleFormat.label}, ${(sampleRate / 1000).toStringAsFixed(1)} kHz)',
          ),
        );
      }
    }

    if (config.includeMidiFile) {
      const midiExporter = CanonicalMidiExporter();
      final midiBytes = midiExporter.exportFullSong(
        score: score,
        bpm: resolvedBpm,
        trackName: resolvedTitle,
      );
      files.add(
        ExportedStemFile(
          fileName: '$titleSlug.mid',
          bytes: midiBytes,
          mimeType: 'audio/midi',
          duration: duration,
          description:
              'Secuencia Standard MIDI File multiparte (SMF Format 1, 960 PPQN)',
        ),
      );
    }

    return ExportBundleResult(files: files, createdAt: DateTime.now());
  }

  /// Ejecuta la síntesis completa de stems individuales, master mixdown y archivo MIDI.
  ExportBundleResult exportStemsAndMidi({
    required HierarchicalScore score,
    required MixerConsoleEntity mixerConsole,
    required int bpm,
    required String trackTitle,
    StemExportConfig config = const StemExportConfig(),
    PracticeRecordingEntity? recordedTake,
    Uint8List? recordedPcmBytes,
    ResampleQuality resampleQuality = ResampleQuality.windowedSinc,
    double a4Ref = 440.0,
    ISoundFontSynthesizerService? soundFontService,
    int? melodyPatch,
    int? accompanimentPatch,
    PolyphonicVoicePool? polyphonicPool,
  }) {
    final files = <ExportedStemFile>[];
    final sampleRate = config.sampleRate;

    final durationSeconds = calculateScoreDurationSeconds(
      score: score,
      bpm: bpm,
    );
    final totalSamples = (durationSeconds * sampleRate).round();
    final duration = Duration(milliseconds: (durationSeconds * 1000).round());

    final decodedTake = config.includeRecordedTake
        ? _decodeAndResampleRecordedTake(
            recordedPcmBytes,
            targetSampleRate: sampleRate,
            quality: resampleQuality,
          )
        : null;

    // 1. Sintetizar las capas individuales de audio respetando includeMelodyTrack / includeAccompanimentTrack
    final Float64List? melodySamples = config.includeMelodyTrack
        ? synthesizeMelodySamples(
            score: score,
            bpm: bpm,
            sampleRate: sampleRate,
            totalSamples: totalSamples,
            a4Ref: a4Ref,
            soundFontService: soundFontService,
            sf2Patch: melodyPatch,
            polyphonicPool: polyphonicPool,
          )
        : null;

    final Float64List? metronomeSamples = config.includeMetronomeTrack
        ? synthesizeMetronomeSamples(
            score: score,
            bpm: bpm,
            sampleRate: sampleRate,
            totalSamples: totalSamples,
          )
        : null;

    final Float64List? accompanimentSamples = config.includeAccompanimentTrack
        ? synthesizeAccompanimentSamples(
            score: score,
            bpm: bpm,
            sampleRate: sampleRate,
            totalSamples: totalSamples,
            a4Ref: a4Ref,
            soundFontService: soundFontService,
            sf2Patch: accompanimentPatch,
            polyphonicPool: polyphonicPool,
          )
        : null;

    // Mapeo dinámico de todas las pistas presentes en la consola del mezclador
    final Map<String, Float64List> synthesizedStems = {};

    for (int i = 0; i < mixerConsole.stems.length; i++) {
      final track = mixerConsole.stems[i];
      if (i == 0) {
        if (melodySamples != null) {
          synthesizedStems[track.id] = melodySamples;
        }
      } else if (i == 1) {
        if (accompanimentSamples != null) {
          synthesizedStems[track.id] = accompanimentSamples;
        }
      } else if (soundFontService != null || polyphonicPool != null) {
        synthesizedStems[track.id] = _scoreRenderer.renderScoreSamples(
          score: score,
          bpm: bpm,
          sampleRate: sampleRate,
          totalSamples: totalSamples,
          a4Ref: a4Ref,
          soundFontService: soundFontService,
          sf2Patch: melodyPatch,
          polyphonicPool: polyphonicPool,
        );
      } else {
        synthesizedStems[track.id] = synthesizeTrackSamples(
          track: track,
          score: score,
          bpm: bpm,
          sampleRate: sampleRate,
          totalSamples: totalSamples,
          a4Ref: a4Ref,
        );
      }
    }

    // 2. Generar Master Mixdown Estéreo (2 canales) si está solicitado
    if (config.includeMasterMixdown) {
      final mixTotalSamples = decodedTake != null
          ? math.max(totalSamples, decodedTake.frameCount)
          : totalSamples;
      final masterLeft = Float64List(mixTotalSamples);
      final masterRight = Float64List(mixTotalSamples);

      for (int i = 0; i < mixerConsole.stems.length; i++) {
        final track = mixerConsole.stems[i];
        final stemSamples = synthesizedStems[track.id];
        if (stemSamples == null) continue;

        final double panL;
        final double panR;
        if (track.pan != 0.0) {
          final gains = OfflineScoreWavRenderer.equalPowerPanGains(track.pan);
          panL = gains.leftGain;
          panR = gains.rightGain;
        } else if (i == 1) {
          panL = 1.0;
          panR = 0.8;
        } else if (i == 2) {
          panL = 0.75;
          panR = 1.0;
        } else if (i > 2) {
          if (i % 2 == 1) {
            panL = 1.0;
            panR = 0.65;
          } else {
            panL = 0.65;
            panR = 1.0;
          }
        } else {
          panL = 1.0;
          panR = 1.0;
        }

        final stemGain = mixerConsole.getEffectiveGain(track.id);
        final effL = stemGain * panL;
        final effR = stemGain * panR;

        for (int s = 0; s < totalSamples; s++) {
          masterLeft[s] += stemSamples[s] * effL;
          masterRight[s] += stemSamples[s] * effR;
        }
      }

      if (config.includeMetronomeTrack && metronomeSamples != null) {
        final double metroGain = mixerConsole.getEffectiveGain("metronome");
        for (int s = 0; s < totalSamples; s++) {
          masterLeft[s] += metronomeSamples[s] * metroGain;
          masterRight[s] += metronomeSamples[s] * metroGain;
        }
      }

      if (decodedTake != null) {
        final hasTakeTrack = mixerConsole.stems.any(
          (t) => t.id == 'recorded_take',
        );
        final double takeGain = hasTakeTrack
            ? mixerConsole.getEffectiveGain('recorded_take')
            : 1.0;
        if (takeGain > 0.0) {
          const double legacyPcmScale = 32768.0;
          final double scale = takeGain * legacyPcmScale;
          for (int s = 0; s < decodedTake.frameCount; s++) {
            masterLeft[s] += decodedTake.left[s] * scale;
            masterRight[s] += decodedTake.right[s] * scale;
          }
        }
      }

      final masterWavBytes = floatStereoBufferToWav(
        leftBuffer: masterLeft,
        rightBuffer: masterRight,
        sampleRate: sampleRate,
        format: config.sampleFormat,
        enableTpdfDither: config.enableTpdfDither,
      );
      files.add(
        ExportedStemFile(
          fileName:
              "${trackTitle.toLowerCase().replaceAll(' ', '_')}_master_mixdown.wav",
          bytes: masterWavBytes,
          mimeType: "audio/wav",
          duration: Duration(
            milliseconds: ((mixTotalSamples / sampleRate) * 1000.0).round(),
          ),
          description:
              "Master Mixdown WAV Estéreo 2 Canales ${config.sampleFormat.label} ${(sampleRate / 1000).toStringAsFixed(1)} kHz con balance del mezclador",
        ),
      );
    }

    // 3. Generar Stems individuales estéreo si está solicitado
    if (config.includeIndividualStems) {
      for (int i = 0; i < mixerConsole.stems.length; i++) {
        final track = mixerConsole.stems[i];
        final stemSamples = synthesizedStems[track.id];
        if (stemSamples != null) {
          final gains = OfflineScoreWavRenderer.equalPowerPanGains(track.pan);
          final stemL = Float64List(totalSamples);
          final stemR = Float64List(totalSamples);
          for (int s = 0; s < totalSamples; s++) {
            stemL[s] = stemSamples[s] * gains.leftGain;
            stemR[s] = stemSamples[s] * gains.rightGain;
          }
          final wavBytes = floatStereoBufferToWav(
            leftBuffer: stemL,
            rightBuffer: stemR,
            sampleRate: sampleRate,
            format: config.sampleFormat,
            enableTpdfDither: config.enableTpdfDither,
          );
          final numStr = (i + 1).toString().padLeft(2, '0');
          files.add(
            ExportedStemFile(
              fileName:
                  "stem_${numStr}_${track.id.toLowerCase().replaceAll(' ', '_')}.wav",
              bytes: wavBytes,
              mimeType: "audio/wav",
              duration: duration,
              description: "Pista individual estéreo de ${track.title} (WAV)",
            ),
          );
        }
      }

      if (config.includeMetronomeTrack && metronomeSamples != null) {
        final metroWavBytes = floatStereoBufferToWav(
          leftBuffer: metronomeSamples,
          rightBuffer: metronomeSamples,
          sampleRate: sampleRate,
          format: config.sampleFormat,
          enableTpdfDither: config.enableTpdfDither,
        );
        final numStr = (mixerConsole.stems.length + 1).toString().padLeft(
          2,
          '0',
        );
        files.add(
          ExportedStemFile(
            fileName: "stem_${numStr}_metronome_click.wav",
            bytes: metroWavBytes,
            mimeType: "audio/wav",
            duration: duration,
            description:
                "Pista individual estéreo de Metrónomo Percusivo Clic (WAV)",
          ),
        );
      }

      if (decodedTake != null) {
        final takeWav = CanonicalWavCodec.encodeStereo(
          left: decodedTake.left,
          right: decodedTake.right,
          sampleRate: sampleRate,
          format: config.sampleFormat,
          enableTpdfDither: config.enableTpdfDither,
          applySoftLimiter: config.sampleFormat != WavSampleFormat.ieeeFloat32,
        );

        final numStr = (mixerConsole.stems.length + 2).toString().padLeft(
          2,
          '0',
        );
        files.add(
          ExportedStemFile(
            fileName: "stem_${numStr}_user_recorded_take.wav",
            bytes: takeWav,
            mimeType: "audio/wav",
            duration:
                recordedTake?.duration ??
                Duration(
                  milliseconds: ((decodedTake.frameCount / sampleRate) * 1000.0)
                      .round(),
                ),
            description:
                "Toma acústica grabada por el micrófono durante el ensayo (${config.sampleFormat.label}, ${(sampleRate / 1000).toStringAsFixed(1)} kHz)",
          ),
        );
      }
    }

    // 5. Generar archivo Standard MIDI File si está solicitado
    if (config.includeMidiFile) {
      const midiExporter = CanonicalMidiExporter();
      final midiBytes = midiExporter.exportScore(
        score: score,
        bpm: bpm,
        trackName: trackTitle,
      );

      files.add(
        ExportedStemFile(
          fileName: "${trackTitle.toLowerCase().replaceAll(' ', '_')}.mid",
          bytes: midiBytes,
          mimeType: "audio/midi",
          duration: duration,
          description:
              "Secuencia Standard MIDI File (SMF Formato 0 con 480 PPQN)",
        ),
      );
    }

    return ExportBundleResult(files: files, createdAt: DateTime.now());
  }
}
