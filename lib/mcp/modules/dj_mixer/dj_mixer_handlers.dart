import 'dart:io';
import 'dart:typed_data';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../features/dj_console/domain/dj_audio_processor.dart';
import '../../../features/dj_console/domain/dj_harmonic_camelot_engine.dart';
import '../../../features/dj_console/domain/dj_stem_isolation_entity.dart';
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'dj_mixer_context.dart';

class DjMixerMcpHandlers {
  final DjMixerMcpContext ctx;

  const DjMixerMcpHandlers(this.ctx);

  Future<McpToolResult> handleAnalyzeTrack(Map<String, dynamic> args) async {
    final rawPath = DjMixerMcpContext.requireNonEmptyString(args, 'file_path');
    final deckId = DjMixerMcpContext.optionalDeckId(args, 'deck_id') ?? 'A';
    final buckets =
        DjMixerMcpContext.optionalInt(
          args,
          'waveform_buckets',
        )?.clamp(8, 512) ??
        64;

    final resolvedPath = ctx.facade.pathGuard.resolvePath(rawPath);
    final file = File(resolvedPath);
    if (!file.existsSync()) {
      throw McpException.fileNotFound('WAV file not found: $rawPath');
    }

    try {
      final bytes = file.readAsBytesSync();
      final result = ctx.facade.djController.analyzeWavBytes(
        bytes,
        deckId: deckId,
        title: DjMixerMcpContext.extractBaseName(resolvedPath),
        waveformBuckets: buckets,
      );
      return McpToolResult.json(result.toJson());
    } on FormatException catch (e) {
      throw McpException.acousticError('Invalid WAV format: ${e.message}');
    }
  }

  Future<McpToolResult> handleCheckHarmonicCompatibility(
    Map<String, dynamic> args,
  ) async {
    final sourceKeyRaw = DjMixerMcpContext.requireNonEmptyString(
      args,
      'source_key',
    );
    final targetKeyRaw = DjMixerMcpContext.requireNonEmptyString(
      args,
      'target_key',
    );

    final sourceKey = DjHarmonicCamelotEngine.findByCode(sourceKeyRaw);
    final targetKey = DjHarmonicCamelotEngine.findByCode(targetKeyRaw);
    final compatibility = DjHarmonicCamelotEngine.analyzeCompatibility(
      sourceKey.code,
      targetKey.code,
    );
    final optimalShift = DjHarmonicCamelotEngine.calculateOptimalSemitoneShift(
      sourceKey.code,
      targetKey.code,
    );
    final transposed = DjHarmonicCamelotEngine.transpose(
      sourceKey.code,
      optimalShift,
    );

    return McpToolResult.json({
      'sourceKey': sourceKey.code,
      'sourceMusicalName': sourceKey.musicalName,
      'targetKey': targetKey.code,
      'targetMusicalName': targetKey.musicalName,
      'compatibilityCode': compatibility.name,
      'compatibility': compatibility.label,
      'optimalSemitoneShift': optimalShift,
      'transposedKey': transposed.code,
      'transposedMusicalName': transposed.musicalName,
    });
  }

  Future<McpToolResult> handleLoadDeck(Map<String, dynamic> args) async {
    final deckId = DjMixerMcpContext.requireDeckId(args, 'deck_id');
    final rawPath = DjMixerMcpContext.requireNonEmptyString(args, 'file_path');
    final title = DjMixerMcpContext.optionalString(args, 'title');
    final artist = DjMixerMcpContext.optionalString(args, 'artist');
    final autoAnalyze =
        DjMixerMcpContext.optionalBool(args, 'auto_analyze') ?? true;

    final resolvedPath = ctx.facade.pathGuard.resolvePath(rawPath);
    final file = File(resolvedPath);
    if (!file.existsSync()) {
      throw McpException.fileNotFound('WAV file not found: $rawPath');
    }

    try {
      final derivedTitle =
          title ?? resolvedPath.split(Platform.pathSeparator).last;
      final result = ctx.facade.djController.loadWavBytes(
        deckId,
        file.readAsBytesSync(),
        title: derivedTitle,
        artist: artist ?? 'Local File',
        audioPath: resolvedPath,
        autoAnalyze: autoAnalyze,
      );
      ctx.facade.emitIpcEvent('dj.deck.loaded', result.toJson());
      return McpToolResult.json(result.toJson());
    } on FormatException catch (e) {
      throw McpException.acousticError(
        'Failed to decode WAV file: ${e.message}',
      );
    }
  }

  Future<McpToolResult> handleConfigureDeckDsp(
    Map<String, dynamic> args,
  ) async {
    final deckId = DjMixerMcpContext.requireDeckId(args, 'deck_id');
    final ctrl = ctx.facade.djController;

    final volume = DjMixerMcpContext.optionalDouble(args, 'volume');
    if (volume != null) ctrl.setDeckVolume(deckId, volume);

    final trim = DjMixerMcpContext.optionalDouble(args, 'trim');
    if (trim != null) ctrl.setTrim(deckId, trim);

    final eqLow = DjMixerMcpContext.optionalDouble(args, 'eq_low');
    final eqMid = DjMixerMcpContext.optionalDouble(args, 'eq_mid');
    final eqHigh = DjMixerMcpContext.optionalDouble(args, 'eq_high');
    if (eqLow != null || eqMid != null || eqHigh != null) {
      ctrl.setEqGains(deckId, low: eqLow, mid: eqMid, high: eqHigh);
    }

    final toggleKillBand = DjMixerMcpContext.optionalString(
      args,
      'toggle_kill_band',
    );
    if (toggleKillBand != null) {
      ctrl.toggleEqKill(deckId, toggleKillBand.toLowerCase());
    }

    final filter = DjMixerMcpContext.optionalDouble(args, 'filter');
    if (filter != null) ctrl.setChannelFilter(deckId, filter);

    final delayActive = DjMixerMcpContext.optionalBool(args, 'delay_active');
    if (delayActive != null) {
      final currentFx = deckId == 'A' ? ctrl.fxA : ctrl.fxB;
      if (currentFx.isDelayActive != delayActive) {
        ctrl.toggleChannelDelay(deckId);
      }
    }

    final delayDivRaw = DjMixerMcpContext.optionalString(
      args,
      'delay_division',
    );
    if (delayDivRaw != null) {
      ctrl.setChannelDelayDivision(
        deckId,
        DjMixerMcpContext.parseDelayDivision(delayDivRaw),
      );
    }

    final delayFeedback = DjMixerMcpContext.optionalDouble(
      args,
      'delay_feedback',
    );
    final delayDryWet = DjMixerMcpContext.optionalDouble(args, 'delay_dry_wet');
    if (delayFeedback != null || delayDryWet != null) {
      ctrl.setChannelDelayParams(
        deckId,
        feedback: delayFeedback,
        dryWet: delayDryWet,
      );
    }

    final stemPreset = DjMixerMcpContext.optionalString(args, 'stem_preset');
    if (stemPreset != null) {
      ctrl.applyStemPreset(deckId, stemPreset.toLowerCase());
    }

    final snapshot = ctrl.toJson();
    final deckSnapshot =
        (deckId == 'A' ? snapshot['deckA'] : snapshot['deckB'])
            as Map<String, dynamic>;
    return McpToolResult.json(deckSnapshot);
  }

  Future<McpToolResult> handleControlMixerAndLoops(
    Map<String, dynamic> args,
  ) async {
    final ctrl = ctx.facade.djController;

    final xfPos = DjMixerMcpContext.optionalDouble(args, 'crossfader_position');
    if (xfPos != null) ctrl.setCrossfaderPosition(xfPos);

    final xfCurveRaw = DjMixerMcpContext.optionalString(
      args,
      'crossfader_curve',
    );
    if (xfCurveRaw != null) {
      ctrl.setCrossfaderCurve(
        DjMixerMcpContext.parseCrossfaderCurve(xfCurveRaw),
      );
    }

    final masterVol = DjMixerMcpContext.optionalDouble(args, 'master_volume');
    if (masterVol != null) ctrl.setMasterVolume(masterVol);

    final deckId = DjMixerMcpContext.optionalDeckId(args, 'deck_id');
    final loopAction = DjMixerMcpContext.optionalString(args, 'loop_action');
    final beatJump = DjMixerMcpContext.optionalDouble(args, 'beat_jump');
    final toggleSlip =
        DjMixerMcpContext.optionalBool(args, 'toggle_slip_mode') ?? false;
    final hotCueTrigger = DjMixerMcpContext.optionalInt(
      args,
      'hot_cue_trigger',
    );
    final hotCueClear = DjMixerMcpContext.optionalInt(args, 'hot_cue_clear');

    if (loopAction != null ||
        beatJump != null ||
        toggleSlip ||
        hotCueTrigger != null ||
        hotCueClear != null) {
      if (deckId == null) {
        throw const McpException.invalidParams(
          'Parameter "deck_id" is required when performing loop, beat jump, slip mode, or hot cue actions.',
        );
      }
      if (loopAction != null) {
        switch (loopAction.toLowerCase()) {
          case 'engage':
            final beats =
                DjMixerMcpContext.optionalDouble(args, 'loop_beats') ?? 4.0;
            ctrl.engageAutoLoop(deckId, beats);
          case 'toggle':
            ctrl.toggleLoop(deckId);
          case 'exit':
            ctrl.exitLoop(deckId);
          case 'halve':
            ctrl.halveLoop(deckId);
          case 'double':
            ctrl.doubleLoop(deckId);
          default:
            throw McpException.invalidParams(
              'Invalid loop_action "$loopAction". Expected engage, toggle, exit, halve, or double.',
            );
        }
      }
      if (beatJump != null) ctrl.beatJump(deckId, beatJump);
      if (toggleSlip) ctrl.toggleSlipMode(deckId);
      if (hotCueTrigger != null) ctrl.triggerHotCue(deckId, hotCueTrigger);
      if (hotCueClear != null) ctrl.clearHotCue(deckId, hotCueClear);
    }

    return McpToolResult.json(ctrl.toJson());
  }

  Future<McpToolResult> handleSyncDecks(Map<String, dynamic> args) async {
    final targetDeckId = DjMixerMcpContext.requireDeckId(
      args,
      'target_deck_id',
    );
    final syncBpm = DjMixerMcpContext.optionalBool(args, 'sync_bpm') ?? true;
    final syncKey = DjMixerMcpContext.optionalBool(args, 'sync_key') ?? true;

    final ctrl = ctx.facade.djController;
    if (syncBpm) ctrl.syncBpm(targetDeckId);
    if (syncKey) ctrl.syncKey(targetDeckId);

    final deck = targetDeckId == 'A' ? ctrl.deckA : ctrl.deckB;
    return McpToolResult.json({
      'targetDeckId': targetDeckId,
      'effectiveBpm': deck.effectiveBpm,
      'effectiveCamelotKey': deck.effectiveCamelotKey.code,
      'pitchSemitonesShift': deck.pitchSemitonesShift,
      'harmonicCompatibility': ctrl.harmonicCompatibility.label,
    });
  }

  Future<McpToolResult> handleRenderTransitionWav(
    Map<String, dynamic> args,
  ) async {
    final rawOutputPath = DjMixerMcpContext.requireNonEmptyString(
      args,
      'output_path',
    );
    final outputPath = ctx.facade.pathGuard.resolvePath(rawOutputPath);

    Uint8List? deckABytes;
    final rawDeckAPath = DjMixerMcpContext.optionalString(args, 'deck_a_path');
    if (rawDeckAPath != null) {
      final pathA = ctx.facade.pathGuard.resolvePath(rawDeckAPath);
      final fileA = File(pathA);
      if (!fileA.existsSync()) {
        throw McpException.fileNotFound(
          'Deck A WAV file not found: $rawDeckAPath',
        );
      }
      deckABytes = fileA.readAsBytesSync();
    }

    Uint8List? deckBBytes;
    final rawDeckBPath = DjMixerMcpContext.optionalString(args, 'deck_b_path');
    if (rawDeckBPath != null) {
      final pathB = ctx.facade.pathGuard.resolvePath(rawDeckBPath);
      final fileB = File(pathB);
      if (!fileB.existsSync()) {
        throw McpException.fileNotFound(
          'Deck B WAV file not found: $rawDeckBPath',
        );
      }
      deckBBytes = fileB.readAsBytesSync();
    }

    final directionRaw =
        DjMixerMcpContext.optionalString(args, 'direction') ?? 'deckAToDeckB';
    final direction = DjMixerMcpContext.parseAutomixDirection(directionRaw);
    final durationBars =
        DjMixerMcpContext.optionalInt(args, 'duration_bars') ?? 8;
    final enableBassSwap =
        DjMixerMcpContext.optionalBool(args, 'enable_bass_swap') ?? true;
    final curveRaw = DjMixerMcpContext.optionalString(args, 'crossfader_curve');
    final curve = curveRaw != null
        ? DjMixerMcpContext.parseCrossfaderCurve(curveRaw)
        : null;
    final referenceBpm = DjMixerMcpContext.optionalDouble(
      args,
      'reference_bpm',
    );
    final sampleRate =
        DjMixerMcpContext.optionalInt(args, 'sample_rate') ?? 44100;

    try {
      final result = ctx.facade.djController.renderAutomixTransition(
        direction: direction,
        durationBars: durationBars,
        enableBassSwap: enableBassSwap,
        crossfaderCurve: curve,
        referenceBpm: referenceBpm,
        sampleRate: sampleRate,
        deckAWavBytes: deckABytes,
        deckBWavBytes: deckBBytes,
      );

      final outFile = File(outputPath);
      if (!outFile.parent.existsSync()) {
        outFile.parent.createSync(recursive: true);
      }
      outFile.writeAsBytesSync(result.wavBytes, flush: true);

      return McpToolResult.json({'outputPath': outputPath, ...result.toJson()});
    } on StateError catch (e) {
      throw McpException.acousticError(e.message);
    } on FormatException catch (e) {
      throw McpException.acousticError('Invalid WAV input: ${e.message}');
    }
  }

  Future<McpToolResult> handleExtractStemWav(Map<String, dynamic> args) async {
    final rawInputPath = DjMixerMcpContext.requireNonEmptyString(
      args,
      'input_path',
    );
    final rawOutputPath = DjMixerMcpContext.requireNonEmptyString(
      args,
      'output_path',
    );
    final preset = DjMixerMcpContext.requireNonEmptyString(
      args,
      'preset',
    ).toLowerCase();

    final inputPath = ctx.facade.pathGuard.resolvePath(rawInputPath);
    final outputPath = ctx.facade.pathGuard.resolvePath(rawOutputPath);

    final inFile = File(inputPath);
    if (!inFile.existsSync()) {
      throw McpException.fileNotFound(
        'Input WAV file not found: $rawInputPath',
      );
    }

    DjStemIsolationEntity stems;
    switch (preset) {
      case 'acapella':
        stems = const DjStemIsolationEntity().isolateAcapella();
      case 'instrumental':
        stems = const DjStemIsolationEntity().isolateInstrumental();
      case 'rhythm':
        stems = const DjStemIsolationEntity().isolateRhythm();
      case 'custom':
        final gainsMap = args['gains'];
        if (gainsMap is! Map<String, dynamic>) {
          throw const McpException.invalidParams(
            'Parameter "gains" object is required when preset is "custom".',
          );
        }
        stems = DjStemIsolationEntity(
          vocalGain:
              (DjMixerMcpContext.optionalDouble(gainsMap, 'vocals') ?? 1.0)
                  .clamp(0.0, 1.0),
          drumsGain:
              (DjMixerMcpContext.optionalDouble(gainsMap, 'drums') ?? 1.0)
                  .clamp(0.0, 1.0),
          bassGain: (DjMixerMcpContext.optionalDouble(gainsMap, 'bass') ?? 1.0)
              .clamp(0.0, 1.0),
          melodyGain:
              (DjMixerMcpContext.optionalDouble(gainsMap, 'melody') ?? 1.0)
                  .clamp(0.0, 1.0),
        );
      default:
        throw McpException.invalidParams(
          'Invalid stem preset "$preset". Expected acapella, instrumental, rhythm, or custom.',
        );
    }

    try {
      final decoded = OfflineWavDecoder.decode(inFile.readAsBytesSync());
      final float32 = Float32List(decoded.samples.length);
      for (int i = 0; i < decoded.samples.length; i++) {
        float32[i] = decoded.samples[i];
      }

      final processor = DjAudioProcessor(sampleRate: decoded.sampleRate);
      final isolated = processor.applyStemIsolation(float32, stems);
      final wavBytes = CanonicalWavCodec.encodeInterleaved(
        samples: isolated,
        sampleRate: decoded.sampleRate,
        numChannels: 1,
      );

      final outFile = File(outputPath);
      if (!outFile.parent.existsSync()) {
        outFile.parent.createSync(recursive: true);
      }
      outFile.writeAsBytesSync(wavBytes, flush: true);

      return McpToolResult.json({
        'outputPath': outputPath,
        'preset': preset,
        'sampleRate': decoded.sampleRate,
        'durationMs': (decoded.durationSeconds * 1000.0).round(),
        'bytesWritten': wavBytes.length,
      });
    } on FormatException catch (e) {
      throw McpException.acousticError(
        'Failed to decode WAV input: ${e.message}',
      );
    }
  }

  Future<McpToolResult> handleMixerConfigureTrack(
    Map<String, dynamic> args,
  ) async {
    final trackId = DjMixerMcpContext.requireNonEmptyString(args, 'track_id');
    final title = DjMixerMcpContext.optionalString(args, 'title');
    final volume = DjMixerMcpContext.optionalDouble(args, 'volume');
    final pan = DjMixerMcpContext.optionalDouble(args, 'pan');
    final isMuted = DjMixerMcpContext.optionalBool(args, 'is_muted');
    final isSolo = DjMixerMcpContext.optionalBool(args, 'is_solo');
    final addIfMissing =
        DjMixerMcpContext.optionalBool(args, 'add_if_missing') ?? false;

    final exists =
        trackId == ctx.mixerConsole.metronomeTrack.id ||
        ctx.mixerConsole.stems.any((t) => t.id == trackId);

    if (!exists) {
      if (!addIfMissing) {
        throw McpException.invalidParams(
          'Mixer track not found: "$trackId". Set add_if_missing=true to create it.',
        );
      }
      ctx.mixerConsole = ctx.mixerConsole.addStem(
        AudioTrack(
          id: trackId,
          title: title ?? trackId,
          instrumentIcon: 'music_note',
          volume: (volume ?? 0.8).clamp(0.0, 1.0),
          pan: (pan ?? 0.0).clamp(-1.0, 1.0),
          isMuted: isMuted ?? false,
          isSolo: isSolo ?? false,
        ),
      );
    } else {
      if (volume != null) {
        ctx.mixerConsole = ctx.mixerConsole.copyWithTrackVolume(
          trackId,
          volume,
        );
      }
      if (pan != null) {
        ctx.mixerConsole = ctx.mixerConsole.copyWithTrackPan(trackId, pan);
      }
      if (isMuted != null) {
        ctx.mixerConsole = ctx.mixerConsole.setTrackMute(trackId, isMuted);
      }
      if (isSolo != null) {
        ctx.mixerConsole = ctx.mixerConsole.setTrackSolo(trackId, isSolo);
      }
    }

    return McpToolResult.json(mixerStateToJson(ctx.mixerConsole));
  }

  Future<McpToolResult> handleMixerRenderStemsWav(
    Map<String, dynamic> args,
  ) async {
    final rawStems = args['stems'];
    if (rawStems is! List || rawStems.isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "stems" must be a non-empty array of stem definitions.',
      );
    }

    final rawOutputPath = DjMixerMcpContext.requireNonEmptyString(
      args,
      'output_path',
    );
    final outputPath = ctx.facade.pathGuard.resolvePath(rawOutputPath);
    final sampleRate =
        DjMixerMcpContext.optionalInt(args, 'sample_rate') ?? 44100;
    final masterGain =
        DjMixerMcpContext.optionalDouble(args, 'master_gain') ?? 1.0;

    final trackWavBytes = <String, Uint8List>{};
    var renderConsole = ctx.mixerConsole;

    for (final entry in rawStems) {
      if (entry is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'Each item in "stems" must be a JSON object.',
        );
      }
      final trackId = DjMixerMcpContext.requireNonEmptyString(
        entry,
        'track_id',
      );
      final rawFilePath = DjMixerMcpContext.requireNonEmptyString(
        entry,
        'file_path',
      );
      final resolvedPath = ctx.facade.pathGuard.resolvePath(rawFilePath);

      final file = File(resolvedPath);
      if (!file.existsSync()) {
        throw McpException.fileNotFound(
          'Stem WAV file not found: $rawFilePath',
        );
      }
      trackWavBytes[trackId] = file.readAsBytesSync();

      final title = DjMixerMcpContext.optionalString(entry, 'title') ?? trackId;
      final volume = DjMixerMcpContext.optionalDouble(entry, 'volume');
      final pan = DjMixerMcpContext.optionalDouble(entry, 'pan');
      final isMuted = DjMixerMcpContext.optionalBool(entry, 'is_muted');
      final isSolo = DjMixerMcpContext.optionalBool(entry, 'is_solo');

      final exists =
          trackId == renderConsole.metronomeTrack.id ||
          renderConsole.stems.any((t) => t.id == trackId);
      if (!exists) {
        renderConsole = renderConsole.addStem(
          AudioTrack(
            id: trackId,
            title: title,
            instrumentIcon: 'music_note',
            volume: (volume ?? 0.8).clamp(0.0, 1.0),
            pan: (pan ?? 0.0).clamp(-1.0, 1.0),
            isMuted: isMuted ?? false,
            isSolo: isSolo ?? false,
          ),
        );
      } else {
        if (volume != null) {
          renderConsole = renderConsole.copyWithTrackVolume(trackId, volume);
        }
        if (pan != null) {
          renderConsole = renderConsole.copyWithTrackPan(trackId, pan);
        }
        if (isMuted != null) {
          renderConsole = renderConsole.setTrackMute(trackId, isMuted);
        }
        if (isSolo != null) {
          renderConsole = renderConsole.setTrackSolo(trackId, isSolo);
        }
      }
    }

    try {
      final result = ctx.facade.mixerAudioRenderer.renderWavTracks(
        console: renderConsole,
        trackWavBytes: trackWavBytes,
        sampleRate: sampleRate,
        masterGain: masterGain,
      );
      ctx.mixerConsole = renderConsole;

      final outFile = File(outputPath);
      if (!outFile.parent.existsSync()) {
        outFile.parent.createSync(recursive: true);
      }
      outFile.writeAsBytesSync(result.wavBytes, flush: true);

      return McpToolResult.json({'outputPath': outputPath, ...result.toJson()});
    } on FormatException catch (e) {
      throw McpException.acousticError('Invalid stem WAV format: ${e.message}');
    }
  }

  Map<String, dynamic> mixerStateToJson(MixerConsoleEntity console) {
    final hasAnySolo = console.hasAnySolo;
    Map<String, dynamic> trackJson(AudioTrack t) => {
      ...t.toMap(),
      'effectiveGain': t.getEffectiveGain(hasAnySolo: hasAnySolo),
    };
    return {
      'hasAnySolo': hasAnySolo,
      'metronomeTrack': trackJson(console.metronomeTrack),
      'stems': console.stems.map(trackJson).toList(growable: false),
    };
  }
}
