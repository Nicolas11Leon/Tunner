import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/audio/domain/offline_wav_decoder.dart';
import '../../../features/acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../features/tuner/domain/acoustic_echo_suppressor.dart';
import '../../../features/tuner/domain/acoustic_rigor_profile.dart';
import '../../../features/tuner/domain/mcleod_pitch_method.dart';
import '../../../features/tuner/domain/note_entity.dart';
import '../../../features/tuner/domain/offline_pitch_contour_analyzer.dart';
import '../../../features/tuner/domain/signal_conditioning_filter.dart';
import '../../../features/tuner/domain/temperament_engine.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'tuner_acoustic_context.dart';

class TunerAcousticMcpHandlers {
  final TunerAcousticMcpContext ctx;

  const TunerAcousticMcpHandlers(this.ctx);

  Future<McpToolResult> handleDetectPitchWav(Map<String, dynamic> args) async {
    final wavFilePath = TunerAcousticMcpContext.requireString(
      args,
      'wavFilePath',
    );
    final file = ctx.facade.pathGuard.resolveFile(wavFilePath);
    if (!await file.exists()) {
      throw McpException.fileNotFound('WAV file not found: $wavFilePath');
    }

    final windowSize = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'windowSize') ?? 4096,
      256,
      16384,
      'windowSize',
    );
    final hopSize = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'hopSize') ?? 1024,
      64,
      8192,
      'hopSize',
    );
    final a4Ref = TunerAcousticMcpContext.requireValidA4Ref(
      TunerAcousticMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0,
    );
    final temperamentId = TunerAcousticMcpContext.optionalString(
      args,
      'temperamentId',
    );
    final rootKey = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'rootKey') ?? 0,
      0,
      11,
      'rootKey',
    );
    final anchorA4 =
        TunerAcousticMcpContext.optionalBool(args, 'anchorA4') ?? true;
    final applyDcBlocker =
        TunerAcousticMcpContext.optionalBool(args, 'applyDcBlocker') ?? false;
    final rawRigor = TunerAcousticMcpContext.optionalString(
      args,
      'rigorPreset',
    );
    final customMinClarity = TunerAcousticMcpContext.optionalDouble(
      args,
      'minClarity',
    );
    final customSilence = TunerAcousticMcpContext.optionalDouble(
      args,
      'silenceThreshold',
    );
    final maxFrames = TunerAcousticMcpContext.optionalInt(args, 'maxFrames');
    if (maxFrames != null) {
      TunerAcousticMcpContext.requireIntInRange(
        maxFrames,
        1,
        5000,
        'maxFrames',
      );
    }

    final MusicalTemperament? temperament = temperamentId != null
        ? TunerAcousticMcpContext.requireTemperament(temperamentId)
        : null;

    OfflinePitchContourAnalyzer analyzer =
        ctx.facade.offlinePitchContourAnalyzer;
    if (rawRigor != null || customMinClarity != null || customSilence != null) {
      double minClarity = 0.40;
      double silenceThreshold = 0.005;
      if (rawRigor != null) {
        final preset = TunerAcousticMcpContext.parseRigorPreset(rawRigor);
        final profile = AcousticRigorProfile.fromPreset(preset);
        minClarity = profile.minClarity;
        silenceThreshold = profile.noiseGateThreshold;
      }
      if (customMinClarity != null) {
        minClarity = TunerAcousticMcpContext.requireDoubleInRange(
          customMinClarity,
          0.05,
          0.99,
          'minClarity',
        );
      }
      if (customSilence != null) {
        silenceThreshold = TunerAcousticMcpContext.requireDoubleInRange(
          customSilence,
          0.0001,
          0.5,
          'silenceThreshold',
        );
      }
      analyzer = OfflinePitchContourAnalyzer(
        pitchDetector: McleodPitchMethod(
          minClarity: minClarity,
          silenceThreshold: silenceThreshold,
        ),
        temperamentEngine: ctx.temperamentEngine,
      );
    }

    final wavBytes = await file.readAsBytes();
    final OfflinePitchContourResult result;
    try {
      result = analyzer.analyzeWavBytes(
        wavBytes,
        windowSize: windowSize,
        hopSize: hopSize,
        a4Ref: a4Ref,
        temperament: temperament,
        rootKey: rootKey,
        anchorA4: anchorA4,
        applyDcBlocker: applyDcBlocker,
      );
    } catch (e) {
      throw McpException.acousticError('Failed to decode or analyze WAV: $e');
    }

    final framesSource =
        (maxFrames != null && result.samples.length > maxFrames)
        ? result.samples.sublist(0, maxFrames)
        : result.samples;

    final frames = framesSource
        .map(
          (s) => {
            'timeMs': s.timeMs,
            'pitched': !s.isSilent && s.frequencyHz > 20.0,
            'pitchHz': s.frequencyHz,
            'noteName': s.targetNoteName,
            'cents': s.centsDeviation,
          },
        )
        .toList(growable: false);

    return McpToolResult.json({
      'wavFilePath': file.path,
      'sampleRate': result.sampleRate,
      'durationSeconds': result.durationSeconds,
      'totalFrameCount': result.samples.length,
      'voicedFrameCount': result.voicedFrameCount,
      'medianPitchHz': result.medianPitchHz,
      'meanPitchHz': result.meanPitchHz,
      'averageAbsoluteCentsDeviation': result.averageAbsoluteCentsDeviation,
      'temperamentId': temperament?.id ?? 'equal',
      'a4Ref': a4Ref,
      if (result.dominantNote != null)
        'dominantNote': result.dominantNote!.toJson(),
      'frames': frames,
    });
  }

  Future<McpToolResult> handleFrequencyToNote(Map<String, dynamic> args) async {
    final a4Ref = TunerAcousticMcpContext.requireValidA4Ref(
      TunerAcousticMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0,
    );
    final temperamentId =
        TunerAcousticMcpContext.optionalString(args, 'temperamentId') ??
        'equal';
    final rootKey = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'rootKey') ?? 0,
      0,
      11,
      'rootKey',
    );
    final anchorA4 =
        TunerAcousticMcpContext.optionalBool(args, 'anchorA4') ?? true;

    double? freq = TunerAcousticMcpContext.optionalDouble(args, 'frequencyHz');
    final noteName = TunerAcousticMcpContext.optionalString(args, 'noteName');
    if (freq == null && noteName != null) {
      freq = NoteEntity.frequencyForNote(noteName, a4Ref: a4Ref);
      if (freq <= 0.0 || !freq.isFinite) {
        throw McpException.invalidMusicTheory(
          'Unable to parse note name "$noteName".',
        );
      }
    }
    if (freq == null) {
      throw const McpException.invalidParams(
        'Provide a valid "frequencyHz" in [27.5, 4186.01] Hz or a valid "noteName".',
      );
    }
    TunerAcousticMcpContext.requireValidFrequencyHz(freq, 'frequencyHz');

    final note = NoteEntity.fromFrequency(freq, a4Ref: a4Ref);
    final temperament = TunerAcousticMcpContext.requireTemperament(
      temperamentId,
    );
    final targetHz = ctx.temperamentEngine.getTargetFrequency(
      midiNumber: note.midiNumber,
      temperament: temperament,
      a4Ref: a4Ref,
      rootKey: rootKey,
      anchorA4: anchorA4,
    );
    final centsDeviation = ctx.temperamentEngine.calculateCentsDeviation(
      detectedFrequency: freq,
      targetFrequency: targetHz,
    );

    return McpToolResult.json({
      'inputFrequencyHz': freq,
      'solfegeName': note.toSolfegeName(),
      'englishName': note.toEnglishName(),
      'midiNumber': note.midiNumber,
      'targetFrequencyHz': targetHz,
      'centsDeviation': centsDeviation,
      'temperamentId': temperament.id,
      'a4Ref': a4Ref,
    });
  }

  Future<McpToolResult> handleTemperamentTable(
    Map<String, dynamic> args,
  ) async {
    final temperamentId = TunerAcousticMcpContext.requireString(
      args,
      'temperamentId',
    );
    final rootKey = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'rootKey') ?? 0,
      0,
      11,
      'rootKey',
    );
    final octave = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'octave') ?? 4,
      0,
      8,
      'octave',
    );
    final a4Ref = TunerAcousticMcpContext.requireValidA4Ref(
      TunerAcousticMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0,
    );
    final anchorA4 =
        TunerAcousticMcpContext.optionalBool(args, 'anchorA4') ?? true;

    final temperament = TunerAcousticMcpContext.requireTemperament(
      temperamentId,
    );
    final baseMidi = (octave + 1) * 12;
    final notes = <Map<String, dynamic>>[];

    for (int degree = 0; degree < 12; degree++) {
      final midi = baseMidi + degree;
      final centsOffset = ctx.temperamentEngine.getCentsOffset(
        noteIndex: degree,
        temperament: temperament,
        rootKey: rootKey,
      );
      final freqHz = ctx.temperamentEngine.getTargetFrequency(
        midiNumber: midi,
        temperament: temperament,
        a4Ref: a4Ref,
        rootKey: rootKey,
        anchorA4: anchorA4,
      );
      notes.add({
        'degree': degree,
        'solfege': '${TemperamentEngine.chromaticNoteNames[degree]}$octave',
        'english':
            '${TemperamentEngine.chromaticNoteNamesEnglish[degree]}$octave',
        'midi': midi,
        'centsOffset': centsOffset,
        'frequencyHz': freqHz,
      });
    }

    return McpToolResult.json({
      'temperamentId': temperament.id,
      'temperamentName': temperament.name,
      'rootKey': rootKey,
      'octave': octave,
      'a4Ref': a4Ref,
      'anchorA4': anchorA4,
      'notes': notes,
    });
  }

  Future<McpToolResult> handleAnalyzeHarmonicsWav(
    Map<String, dynamic> args,
  ) async {
    final wavFilePath = TunerAcousticMcpContext.requireString(
      args,
      'wavFilePath',
    );
    final file = ctx.facade.pathGuard.resolveFile(wavFilePath);
    if (!await file.exists()) {
      throw McpException.fileNotFound('WAV file not found: $wavFilePath');
    }

    final fundamentalHz = TunerAcousticMcpContext.optionalDouble(
      args,
      'fundamentalHz',
    );
    if (fundamentalHz != null) {
      TunerAcousticMcpContext.requireValidFrequencyHz(
        fundamentalHz,
        'fundamentalHz',
      );
    }
    final startTimeMs = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'startTimeMs') ?? 0,
      0,
      1 << 30,
      'startTimeMs',
    );
    final windowSize = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'windowSize') ?? 4096,
      256,
      16384,
      'windowSize',
    );
    final maxHarmonics = TunerAcousticMcpContext.requireIntInRange(
      TunerAcousticMcpContext.optionalInt(args, 'maxHarmonics') ?? 8,
      1,
      24,
      'maxHarmonics',
    );

    final wavBytes = await file.readAsBytes();
    final analyzer = HarmonicSeriesAnalyzer(maxHarmonics: maxHarmonics);
    final TimbreAnalysisResult analysis;
    try {
      analysis = analyzer.analyzeWavBytes(
        wavBytes,
        fundamentalHz: fundamentalHz,
        windowSize: windowSize,
        startTimeMs: startTimeMs,
      );
    } catch (e) {
      throw McpException.acousticError('Failed to analyze WAV harmonics: $e');
    }

    return McpToolResult.json({'wavFilePath': file.path, ...analysis.toJson()});
  }

  Future<McpToolResult> handleAnalyzeNoiseFloorWav(
    Map<String, dynamic> args,
  ) async {
    final wavFilePath = TunerAcousticMcpContext.requireString(
      args,
      'wavFilePath',
    );
    final file = ctx.facade.pathGuard.resolveFile(wavFilePath);
    if (!await file.exists()) {
      throw McpException.fileNotFound('WAV file not found: $wavFilePath');
    }

    final frameSize =
        (TunerAcousticMcpContext.optionalInt(args, 'frameSize') ?? 2048).clamp(
          128,
          16384,
        );
    final wavBytes = await file.readAsBytes();
    final DecodedWavAudio decoded;
    try {
      decoded = OfflineWavDecoder.decode(wavBytes);
    } catch (e) {
      throw McpException.acousticError('Failed to decode WAV file: $e');
    }

    final frames = <Float64List>[];
    final samples = decoded.samples;
    for (int offset = 0; offset < samples.length; offset += frameSize) {
      final end = math.min(offset + frameSize, samples.length);
      if (end - offset >= 64) {
        frames.add(Float64List.sublistView(samples, offset, end));
      }
    }

    final report = SignalConditioningFilter.analyzeNoiseFrames(frames);
    return McpToolResult.json({
      'wavFilePath': file.path,
      'sampleRate': decoded.sampleRate,
      'meanRms': report.meanRms,
      'peakRms': report.peakRms,
      'recommendedNoiseGate': report.recommendedNoiseGate,
      'detectedDcOffset': report.detectedDcOffset,
      'totalFramesAnalyzed': report.totalFramesAnalyzed,
    });
  }

  Future<McpToolResult> handleSimulateEchoSuppression(
    Map<String, dynamic> args,
  ) async {
    final rawClicks = args['clickTimestampsMs'];
    final rawPitches = args['pitchEvents'];
    if (rawClicks is! List) {
      throw const McpException.invalidParams(
        'Parameter "clickTimestampsMs" must be an array of integers.',
      );
    }
    if (rawPitches is! List) {
      throw const McpException.invalidParams(
        'Parameter "pitchEvents" must be an array of pitch event objects.',
      );
    }

    final blankingDurationMs =
        (TunerAcousticMcpContext.optionalInt(args, 'blankingDurationMs') ?? 70)
            .clamp(1, 500);

    final timeline = <EchoSimEvent>[];
    for (final c in rawClicks) {
      if (c is! num) {
        throw const McpException.invalidParams(
          'All entries in "clickTimestampsMs" must be integers.',
        );
      }
      timeline.add(
        EchoSimEvent(timeMs: c.toInt(), isClick: true, pitchHz: 0.0),
      );
    }

    for (final p in rawPitches) {
      if (p is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'All entries in "pitchEvents" must be JSON objects.',
        );
      }
      final timeMs = TunerAcousticMcpContext.requireInt(p, 'timeMs');
      final pitchHz = TunerAcousticMcpContext.requireDouble(p, 'pitchHz');
      if (pitchHz != 0.0) {
        TunerAcousticMcpContext.requireValidFrequencyHz(pitchHz, 'pitchHz');
      }
      timeline.add(
        EchoSimEvent(timeMs: timeMs, isClick: false, pitchHz: pitchHz),
      );
    }

    timeline.sort((a, b) {
      final cmp = a.timeMs.compareTo(b.timeMs);
      if (cmp != 0) return cmp;
      // Process clicks before pitch events at the exact same timestamp.
      if (a.isClick == b.isClick) return 0;
      return a.isClick ? -1 : 1;
    });

    final suppressor = AcousticEchoSuppressor(
      blankingDurationMs: blankingDurationMs,
    );
    final results = <Map<String, dynamic>>[];

    for (final event in timeline) {
      if (event.isClick) {
        suppressor.notifyClickEmitted(timestampMs: event.timeMs);
      } else {
        final suppressed = suppressor.shouldSuppressPitch(
          event.pitchHz,
          timestampMs: event.timeMs,
        );
        results.add({
          'timeMs': event.timeMs,
          'pitchHz': event.pitchHz,
          'suppressed': suppressed,
        });
      }
    }

    return McpToolResult.json({
      'blankingDurationMs': blankingDurationMs,
      'results': results,
    });
  }
}
