import 'dart:typed_data';
import '../../../features/metronome/domain/tap_tempo_engine.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../../../features/vocal_autotune/domain/autotune_config_entity.dart';
import '../../../features/vocal_autotune/domain/scale_quantizer.dart';
import '../../../features/vocal_autotune/domain/vocal_autotune_processor.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'autotune_metronome_context.dart';

class AutotuneMetronomeMcpHandlers {
  final AutotuneMetronomeMcpContext ctx;

  const AutotuneMetronomeMcpHandlers(this.ctx);

  Future<McpToolResult> handleVocalAutotuneWav(
    Map<String, dynamic> args,
  ) async {
    final inputWavPath = AutotuneMetronomeMcpContext.requireString(
      args,
      'inputWavPath',
    );
    final inputFile = ctx.facade.pathGuard.resolveFile(inputWavPath);
    if (!await inputFile.exists()) {
      throw McpException.fileNotFound(
        'Input WAV file not found: $inputWavPath',
      );
    }

    final rawOutputPath =
        AutotuneMetronomeMcpContext.optionalString(args, 'outputWavPath') ??
        AutotuneMetronomeMcpContext.deriveAutotunedOutputPath(inputWavPath);
    final outputFile = ctx.facade.pathGuard.resolveFile(rawOutputPath);

    final config = buildAutoTuneConfig(args);
    final windowSize =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'windowSize') ?? 4096)
            .clamp(256, 16384);
    final hopSize =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'hopSize') ?? 1024)
            .clamp(64, 8192);
    final crossfadeMs =
        (AutotuneMetronomeMcpContext.optionalDouble(args, 'crossfadeMs') ?? 8.0)
            .clamp(0.0, 40.0);

    final inputBytes = await inputFile.readAsBytes();
    final beforeContour = ctx.facade.offlinePitchContourAnalyzer
        .analyzeWavBytes(
          inputBytes,
          windowSize: windowSize,
          hopSize: hopSize,
          a4Ref: config.a4Reference,
        );

    final processor = VocalAutoTuneProcessor(config: config);
    final Uint8List outputBytes;
    try {
      outputBytes = processor.processWavBytes(
        wavBytes: inputBytes,
        customConfig: config,
        windowSize: windowSize,
        hopSize: hopSize,
        crossfadeMs: crossfadeMs,
      );
    } catch (e) {
      throw McpException.acousticError(
        'Failed to process vocal autotune WAV: $e',
      );
    }

    await AutotuneMetronomeMcpContext.writeBytesEnsuringParent(
      outputFile,
      outputBytes,
    );

    final afterContour = ctx.facade.offlinePitchContourAnalyzer.analyzeWavBytes(
      outputBytes,
      windowSize: windowSize,
      hopSize: hopSize,
      a4Ref: config.a4Reference,
    );

    return McpToolResult.json({
      'inputWavPath': inputFile.path,
      'outputWavPath': outputFile.path,
      'sizeBytes': outputBytes.lengthInBytes,
      'voicedFramesBefore': beforeContour.voicedFrameCount,
      'voicedFramesAfter': afterContour.voicedFrameCount,
      'averageCentsBefore': beforeContour.averageAbsoluteCentsDeviation,
      'averageCentsAfter': afterContour.averageAbsoluteCentsDeviation,
      'medianPitchBeforeHz': beforeContour.medianPitchHz,
      'medianPitchAfterHz': afterContour.medianPitchHz,
      'config': config.toJson(),
    });
  }

  Future<McpToolResult> handleVocalQuantizePitch(
    Map<String, dynamic> args,
  ) async {
    final detectedPitchHz = AutotuneMetronomeMcpContext.requireDouble(
      args,
      'detectedPitchHz',
    );
    final rawConfig = args['config'];
    if (rawConfig is! Map<String, dynamic>) {
      throw const McpException.invalidParams(
        'Parameter "config" must be a JSON object.',
      );
    }
    final deltaSeconds =
        (AutotuneMetronomeMcpContext.optionalDouble(args, 'deltaSeconds') ??
                0.02)
            .clamp(0.001, 1.0);

    final configMap = Map<String, dynamic>.from(rawConfig);
    configMap.putIfAbsent('isEnabled', () => true);
    final config = AutoTuneConfigEntity.fromJson(configMap);

    final quantizer = ScaleQuantizer();
    final result = quantizer.quantize(
      detectedPitchHz: detectedPitchHz,
      config: config,
      deltaSeconds: deltaSeconds,
    );
    return McpToolResult.json(result.toJson());
  }

  Future<McpToolResult> handleVocalWavToScore(Map<String, dynamic> args) async {
    final inputWavPath = AutotuneMetronomeMcpContext.requireString(
      args,
      'inputWavPath',
    );
    final inputFile = ctx.facade.pathGuard.resolveFile(inputWavPath);
    if (!await inputFile.exists()) {
      throw McpException.fileNotFound(
        'Input WAV file not found: $inputWavPath',
      );
    }

    final bpm = AutotuneMetronomeMcpContext.requireInt(
      args,
      'bpm',
    ).clamp(30, 300);
    final title =
        AutotuneMetronomeMcpContext.optionalString(args, 'title') ??
        'Vocal Transcription';
    final num =
        (AutotuneMetronomeMcpContext.optionalInt(
                  args,
                  'timeSignatureNumerator',
                ) ??
                4)
            .clamp(1, 16);
    final den =
        (AutotuneMetronomeMcpContext.optionalInt(
                  args,
                  'timeSignatureDenominator',
                ) ??
                4)
            .clamp(1, 16);
    final setAsActiveScore =
        AutotuneMetronomeMcpContext.optionalBool(args, 'setAsActiveScore') ??
        false;

    final wavBytes = await inputFile.readAsBytes();
    final conversion = ctx.vocalScoreConverter.convertWavBytesToScore(
      wavBytes: wavBytes,
      title: title,
      bpm: bpm,
      timeSignature: TimeSignature(num, den),
    );

    SongPackage finalPackage = conversion.package;
    final rawSnap = args['snapToScale'];
    if (rawSnap != null) {
      if (rawSnap is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'Parameter "snapToScale" must be a JSON object.',
        );
      }
      final rootKey = AutotuneMetronomeMcpContext.requireInt(
        rawSnap,
        'rootKey',
      ).clamp(0, 11);
      final scaleType = AutotuneMetronomeMcpContext.parseScaleType(
        AutotuneMetronomeMcpContext.requireString(rawSnap, 'scaleType'),
      );
      finalPackage = ctx.vocalScoreConverter.snapToScale(
        package: finalPackage,
        rootKey: rootKey,
        scaleType: scaleType,
      );
    }

    if (setAsActiveScore) {
      ctx.facade.setActiveScore(
        finalPackage.score,
        scoreId: finalPackage.id,
        composer: finalPackage.composer,
        songPackage: finalPackage,
        transitionLabel: 'tunner_vocal_wav_to_score',
      );
    }

    return McpToolResult.json({
      'title': finalPackage.title,
      'bpm': finalPackage.defaultBpm,
      'totalNotes': conversion.totalNotes,
      'measureCount': finalPackage.score.measures.length,
      'averageCentsError': conversion.averageCentsError,
      'autoTunedNotesCount': conversion.autoTunedNotesCount,
      'score': finalPackage.score.toMap(),
      'package': finalPackage.toMap(),
    });
  }

  Future<McpToolResult> handleVocalSnapScoreToScale(
    Map<String, dynamic> args,
  ) async {
    final rawPackage = args['scorePackageJson'];
    if (rawPackage is! Map<String, dynamic>) {
      throw const McpException.invalidParams(
        'Parameter "scorePackageJson" must be a JSON object.',
      );
    }
    final rootKey = AutotuneMetronomeMcpContext.requireInt(
      args,
      'rootKey',
    ).clamp(0, 11);
    final scaleType = AutotuneMetronomeMcpContext.parseScaleType(
      AutotuneMetronomeMcpContext.requireString(args, 'scaleType'),
    );

    final SongPackage original = SongPackage.fromMap(rawPackage);
    final SongPackage snapped = ctx.vocalScoreConverter.snapToScale(
      package: original,
      rootKey: rootKey,
      scaleType: scaleType,
    );

    int modifiedCount = 0;
    for (
      int m = 0;
      m < original.score.measures.length && m < snapped.score.measures.length;
      m++
    ) {
      final origNotes = original.score.measures[m].notes;
      final newNotes = snapped.score.measures[m].notes;
      for (int n = 0; n < origNotes.length && n < newNotes.length; n++) {
        if (origNotes[n].noteName != newNotes[n].noteName) {
          modifiedCount++;
        }
      }
    }

    return McpToolResult.json({
      'updatedPackage': snapped.toMap(),
      'modifiedNotesCount': modifiedCount,
    });
  }

  Future<McpToolResult> handleMetronomeGenerateClickWav(
    Map<String, dynamic> args,
  ) async {
    final bpm = AutotuneMetronomeMcpContext.requireInt(
      args,
      'bpm',
    ).clamp(20, 300);
    final numerator =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'numerator') ?? 4).clamp(
          1,
          32,
        );
    final denominator =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'denominator') ?? 4)
            .clamp(1, 16);
    final bars = AutotuneMetronomeMcpContext.requireInt(
      args,
      'bars',
    ).clamp(1, 256);
    final countInBars =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'countInBars') ?? 0)
            .clamp(0, 16);
    final subdivision =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'subdivision') ?? 1)
            .clamp(1, 4);
    final sampleRate =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'sampleRate') ?? 44100)
            .clamp(8000, 96000);
    final outputPath = AutotuneMetronomeMcpContext.requireString(
      args,
      'outputPath',
    );

    final result = ctx.metronomeGenerator.generateTrack(
      bpm: bpm,
      numerator: numerator,
      denominator: denominator,
      bars: bars,
      countInBars: countInBars,
      subdivision: subdivision,
      sampleRate: sampleRate,
    );

    final outFile = ctx.facade.pathGuard.resolveFile(outputPath);
    await AutotuneMetronomeMcpContext.writeBytesEnsuringParent(
      outFile,
      result.wavBytes,
    );

    return McpToolResult.json({'outputPath': outFile.path, ...result.toJson()});
  }

  Future<McpToolResult> handleMetronomeAnalyzeTapTempo(
    Map<String, dynamic> args,
  ) async {
    final rawTimestamps = args['timestampsMs'];
    if (rawTimestamps is! List || rawTimestamps.isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "timestampsMs" must be a non-empty array of integers.',
      );
    }

    final timestamps = <int>[];
    for (final item in rawTimestamps) {
      if (item is! num) {
        throw const McpException.invalidParams(
          'All entries in "timestampsMs" must be integers.',
        );
      }
      timestamps.add(item.toInt());
    }

    final minBpm =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'minBpm') ?? 20).clamp(
          20,
          250,
        );
    final maxBpm =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'maxBpm') ?? 300).clamp(
          40,
          300,
        );
    final timeoutMs =
        (AutotuneMetronomeMcpContext.optionalInt(args, 'inactivityTimeoutMs') ??
                3200)
            .clamp(500, 10000);

    final engine = TapTempoEngine(
      minBpm: minBpm,
      maxBpm: maxBpm,
      inactivityTimeoutMs: timeoutMs,
    );
    final result = engine.analyzeTimestamps(timestamps);

    return McpToolResult.json(result.toJson());
  }

  AutoTuneConfigEntity buildAutoTuneConfig(Map<String, dynamic> args) {
    final presetName = AutotuneMetronomeMcpContext.optionalString(
      args,
      'preset',
    );
    AutoTuneConfigEntity base;
    switch (presetName) {
      case 'naturalStudio':
        base = AutoTuneConfigEntity.naturalStudio();
      case 'smoothPop':
        base = AutoTuneConfigEntity.smoothPop();
      case 'hardTuneUrban':
        base = AutoTuneConfigEntity.hardTuneUrban();
      case 'vocalDoubler':
        base = AutoTuneConfigEntity.vocalDoubler();
      case null:
        base = const AutoTuneConfigEntity(isEnabled: true);
      default:
        throw McpException.invalidParams(
          'Invalid preset "$presetName". Expected naturalStudio, smoothPop, hardTuneUrban, or vocalDoubler.',
        );
    }

    final rawScaleType = AutotuneMetronomeMcpContext.optionalString(
      args,
      'scaleType',
    );
    return base.copyWith(
      isEnabled: true,
      scaleRoot: AutotuneMetronomeMcpContext.optionalInt(
        args,
        'scaleRoot',
      )?.clamp(0, 11),
      scaleType: rawScaleType != null
          ? AutotuneMetronomeMcpContext.parseScaleType(rawScaleType)
          : null,
      retuneSpeedMs: AutotuneMetronomeMcpContext.optionalDouble(
        args,
        'retuneSpeedMs',
      )?.clamp(0.0, 500.0),
      correctionAmount: AutotuneMetronomeMcpContext.optionalDouble(
        args,
        'correctionAmount',
      )?.clamp(0.0, 1.0),
      formantPreservation: AutotuneMetronomeMcpContext.optionalBool(
        args,
        'formantPreservation',
      ),
      leadVocalMix: AutotuneMetronomeMcpContext.optionalDouble(
        args,
        'leadVocalMix',
      )?.clamp(0.0, 1.0),
      a4Reference: AutotuneMetronomeMcpContext.optionalDouble(
        args,
        'a4Reference',
      ),
    );
  }
}
