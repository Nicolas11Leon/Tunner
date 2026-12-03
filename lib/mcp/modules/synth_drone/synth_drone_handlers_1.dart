import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart';
import '../../../features/audio_synthesizer/domain/offline_score_wav_renderer.dart';
import '../../../features/audio_synthesizer/domain/pcm_wav_synthesizer.dart';
import '../../../features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'synth_drone_context.dart';

class SynthDroneMcpHandlers1 {
  final SynthDroneMcpContext ctx;

  const SynthDroneMcpHandlers1(this.ctx);

  Future<McpToolResult> handleSynthToneWav(Map<String, dynamic> args) async {
    final type = SynthDroneMcpContext.requireString(args, 'type');
    final sampleRate =
        (SynthDroneMcpContext.optionalInt(args, 'sampleRate') ?? 44100).clamp(
          8000,
          96000,
        );
    final frequencyHz =
        SynthDroneMcpContext.optionalDouble(args, 'frequencyHz') ?? 440.0;
    final durationSeconds =
        (SynthDroneMcpContext.optionalDouble(args, 'durationSeconds') ?? 1.0)
            .clamp(0.02, 30.0);
    final isDownbeat =
        SynthDroneMcpContext.optionalBool(args, 'isDownbeat') ?? true;
    final seamlessLoop =
        SynthDroneMcpContext.optionalBool(args, 'seamlessLoop') ?? true;
    final rawOutputPath =
        SynthDroneMcpContext.optionalString(args, 'outputPath') ??
        'synth_$type.wav';

    if (frequencyHz <= 0.0 || !frequencyHz.isFinite) {
      throw const McpException.invalidParams(
        'Parameter "frequencyHz" must be a positive finite number.',
      );
    }

    final Uint8List wavBytes;
    final double actualDuration;
    switch (type) {
      case 'sine':
        wavBytes = PcmWavSynthesizer.generateSineToneWav(
          frequency: frequencyHz,
          durationSeconds: durationSeconds,
          sampleRate: sampleRate,
          seamlessLoop: seamlessLoop,
        );
        actualDuration = math.max(0, wavBytes.length - 44) / (2.0 * sampleRate);
      case 'musical_note':
        final durationMs = (durationSeconds * 1000.0).round().clamp(20, 30000);
        wavBytes = PcmWavSynthesizer.generateMusicalNoteWav(
          frequency: frequencyHz,
          durationMs: durationMs,
          sampleRate: sampleRate,
        );
        actualDuration = durationMs / 1000.0;
      case 'metronome_click':
        wavBytes = PcmWavSynthesizer.generateMetronomeClickWav(
          isDownbeat: isDownbeat,
          sampleRate: sampleRate,
        );
        actualDuration = math.max(0, wavBytes.length - 44) / (2.0 * sampleRate);
      default:
        throw McpException.invalidParams(
          'Invalid tone type "$type". Expected sine, musical_note, or metronome_click.',
        );
    }

    final outFile = ctx.facade.pathGuard.resolveFile(rawOutputPath);
    await SynthDroneMcpContext.writeBytesEnsuringParent(outFile, wavBytes);

    return McpToolResult.json({
      'outputPath': outFile.path,
      'type': type,
      'sizeBytes': wavBytes.lengthInBytes,
      'durationSeconds': actualDuration,
      'sampleRate': sampleRate,
      'channels': 1,
      'bitsPerSample': 16,
    });
  }

  Future<McpToolResult> handleSynthScoreWav(Map<String, dynamic> args) {
    return handleSynthScoreWavAdvanced(args);
  }

  Future<McpToolResult> handleSynthScoreWavAdvanced(
    Map<String, dynamic> args, {
    CancelToken? cancelToken,
    void Function(double progress, double total)? onProgress,
  }) async {
    final outputPath = SynthDroneMcpContext.requireString(args, 'outputPath');
    final sampleRate =
        (SynthDroneMcpContext.optionalInt(args, 'sampleRate') ?? 44100).clamp(
          8000,
          96000,
        );
    final rawFormat = SynthDroneMcpContext.optionalString(args, 'sampleFormat');
    final sampleFormat = SynthDroneMcpContext.parseSampleFormat(rawFormat);
    final enableTpdfDither =
        SynthDroneMcpContext.optionalBool(args, 'enableTpdfDither') ?? true;
    final a4Ref = SynthDroneMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0;
    final rawEngine = SynthDroneMcpContext.optionalString(args, 'engine');
    final sf2Patch = SynthDroneMcpContext.optionalInt(args, 'sf2Patch');

    if (a4Ref <= 20.0 || !a4Ref.isFinite) {
      throw const McpException.invalidParams(
        'Parameter "a4Ref" must be greater than 20 Hz.',
      );
    }

    final rawNotes = args['notes'];
    final rawFullScoreJson = args['fullScoreJson'];
    final rawScoreJson = args['scoreJson'];
    final bool isScoreJsonFullSong =
        rawScoreJson is Map<String, dynamic> &&
        rawScoreJson.containsKey('parts') &&
        rawScoreJson['parts'] is List;
    final bool hasFullSong = rawFullScoreJson != null || isScoreJsonFullSong;

    final String engine =
        rawEngine ??
        ((hasFullSong && ctx.soundFontService.isUsingNativeTinySoundFont)
            ? 'sf2'
            : 'additive');

    if (engine != 'additive' && engine != 'sf2' && engine != 'polyphonic') {
      throw McpException.invalidParams(
        'Invalid engine "$engine". Expected additive, sf2, or polyphonic.',
      );
    }

    final bool useNativeSf2 =
        engine == 'sf2' && ctx.soundFontService.isUsingNativeTinySoundFont;
    final String? nativeSf2Path = useNativeSf2
        ? ctx.soundFontService.nativeSourceFilePath
        : null;
    final Uint8List? nativeSf2Bytes = useNativeSf2
        ? ctx.soundFontService.nativeSourceBytes
        : null;
    final String? nativeSf2CustomLib = useNativeSf2
        ? ctx.soundFontService.nativeCustomLibraryPath
        : null;
    final sf2Snapshot = (engine == 'sf2' && !useNativeSf2)
        ? ctx.soundFontService.activeSoundFont
        : null;
    final activeSf2Patch = ctx.soundFontService.activePatch;
    final polyWaveform = ctx.voicePool.waveform;
    final polyPulseWidth = ctx.voicePool.pulseWidth;
    final polyMasterGain = ctx.voicePool.masterGain;
    final polyAttack = ctx.voicePool.attackSeconds;
    final polyDecay = ctx.voicePool.decaySeconds;
    final polySustain = ctx.voicePool.sustainLevel;
    final polyRelease = ctx.voicePool.releaseSeconds;

    final Uint8List wavBytes;
    final int renderedEventCount;
    final double durationSeconds;
    final String sourceMode;
    int outputChannels = 1;

    onProgress?.call(0.0, 2.0);
    if (cancelToken?.isCancelled ?? false) {
      throw const McpException.internalError('Task cancelled by client.');
    }

    if (rawNotes != null) {
      if (rawNotes is! List || rawNotes.isEmpty) {
        throw const McpException.invalidParams(
          'Parameter "notes" must be a non-empty array of note event objects.',
        );
      }
      final events = <OfflineNoteEvent>[];
      double maxEndSec = 0.0;
      for (final item in rawNotes) {
        if (item is! Map<String, dynamic>) {
          throw const McpException.invalidParams(
            'Each item in "notes" must be a JSON object.',
          );
        }
        final startSec = SynthDroneMcpContext.requireDouble(
          item,
          'startSeconds',
        );
        final durSec = SynthDroneMcpContext.requireDouble(
          item,
          'durationSeconds',
        );
        final midiPitch = SynthDroneMcpContext.requireInt(
          item,
          'midiPitch',
        ).clamp(0, 127);
        final velocity =
            (SynthDroneMcpContext.optionalInt(item, 'velocity') ?? 100).clamp(
              1,
              127,
            );
        final patch = SynthDroneMcpContext.optionalInt(item, 'patch');
        if (startSec < 0.0 || durSec <= 0.0) {
          throw const McpException.invalidParams(
            'Note events require startSeconds >= 0 and durationSeconds > 0.',
          );
        }
        events.add(
          OfflineNoteEvent(
            startSeconds: startSec,
            durationSeconds: durSec,
            midiPitch: midiPitch,
            velocity: velocity,
            patch: patch,
          ),
        );
        maxEndSec = math.max(maxEndSec, startSec + durSec);
      }

      durationSeconds = math.max(
        0.1,
        (SynthDroneMcpContext.optionalDouble(args, 'totalDurationSeconds') ??
                (maxEndSec + 0.1))
            .clamp(0.1, 300.0),
      );
      renderedEventCount = events.length;
      sourceMode = 'note_events';

      wavBytes = await Isolate.run(() {
        final sf2 = SynthDroneMcpContext.createIsolatedSoundFontService(
          nativeFilePath: nativeSf2Path,
          nativeBytes: nativeSf2Bytes,
          nativeCustomLib: nativeSf2CustomLib,
          pureBankSnapshot: sf2Snapshot,
          activePatch: activeSf2Patch,
          sampleRate: sampleRate,
        );
        try {
          PolyphonicVoicePool? pool;
          if (engine == 'polyphonic') {
            pool = PolyphonicVoicePool(sampleRate: sampleRate.toDouble())
              ..waveform = polyWaveform
              ..pulseWidth = polyPulseWidth
              ..masterGain = polyMasterGain
              ..attackSeconds = polyAttack
              ..decaySeconds = polyDecay
              ..sustainLevel = polySustain
              ..releaseSeconds = polyRelease;
          }
          return const OfflineScoreWavRenderer().renderEventsToWav(
            events: events,
            totalDurationSeconds: durationSeconds,
            sampleRate: sampleRate,
            a4Ref: a4Ref,
            soundFontService: sf2,
            sf2Patch: sf2Patch,
            polyphonicPool: pool,
            format: sampleFormat,
            enableTpdfDither: enableTpdfDither,
          );
        } finally {
          sf2?.dispose();
        }
      });
    } else if (hasFullSong) {
      final Object? rawFull = rawFullScoreJson ?? rawScoreJson;
      if (rawFull is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'Parameter "fullScoreJson" must be a JSON object.',
        );
      }
      final fullScore = FullSongScore.fromJson(rawFull);
      final int partCount = fullScore.parts.length;
      if (partCount == 0) {
        throw const McpException.invalidParams(
          'FullSongScore must contain at least one Part.',
        );
      }
      final bpm =
          (SynthDroneMcpContext.optionalInt(args, 'bpm') ??
                  fullScore.metadata.initialTempo.round())
              .clamp(20, 300);
      durationSeconds =
          OfflineScoreWavRenderer.calculateFullSongDurationSeconds(
            score: fullScore,
            bpm: bpm,
          );
      renderedEventCount = fullScore.parts.fold<int>(
        0,
        (acc, p) =>
            acc +
            OfflineScoreWavRenderer.extractPartEvents(
              score: fullScore,
              part: p,
              bpm: bpm,
            ).length,
      );
      sourceMode = 'full_song_score';
      outputChannels = 2;

      wavBytes = await Isolate.run(() {
        final sf2 = SynthDroneMcpContext.createIsolatedSoundFontService(
          nativeFilePath: nativeSf2Path,
          nativeBytes: nativeSf2Bytes,
          nativeCustomLib: nativeSf2CustomLib,
          pureBankSnapshot: sf2Snapshot,
          activePatch: activeSf2Patch,
          sampleRate: sampleRate,
        );
        try {
          PolyphonicVoicePool? pool;
          if (engine == 'polyphonic') {
            pool = PolyphonicVoicePool(sampleRate: sampleRate.toDouble())
              ..waveform = polyWaveform
              ..pulseWidth = polyPulseWidth
              ..masterGain = polyMasterGain
              ..attackSeconds = polyAttack
              ..decaySeconds = polyDecay
              ..sustainLevel = polySustain
              ..releaseSeconds = polyRelease;
          }
          return const OfflineScoreWavRenderer().renderFullSongToWav(
            score: fullScore,
            bpm: bpm,
            sampleRate: sampleRate,
            a4Ref: a4Ref,
            soundFontService: sf2,
            polyphonicPool: pool,
            format: sampleFormat,
            enableTpdfDither: enableTpdfDither,
          );
        } finally {
          sf2?.dispose();
        }
      });
    } else {
      final HierarchicalScore score;
      if (rawScoreJson != null) {
        if (rawScoreJson is! Map<String, dynamic>) {
          throw const McpException.invalidParams(
            'Parameter "scoreJson" must be a JSON object.',
          );
        }
        score = HierarchicalScore.fromMap(rawScoreJson);
        sourceMode = 'score_json';
      } else if (ctx.facade.activeScore != null) {
        score = ctx.facade.activeScore!;
        sourceMode = 'active_score';
      } else {
        throw const McpException.invalidParams(
          'Provide "notes", "scoreJson", "fullScoreJson", or load an active score in the session.',
        );
      }

      if (score.measures.length > SynthDroneMcpContext.maxSynthMeasuresCap) {
        throw McpException.invalidParams(
          'Score contains ${score.measures.length} measures, exceeding maximum cap of $SynthDroneMcpContext.maxSynthMeasuresCap.',
        );
      }

      final bpm =
          (SynthDroneMcpContext.optionalInt(args, 'bpm') ?? score.baseBpm)
              .clamp(20, 300);
      durationSeconds = OfflineScoreWavRenderer.calculateScoreDurationSeconds(
        score: score,
        bpm: bpm,
      );
      renderedEventCount = OfflineScoreWavRenderer.extractScoreEvents(
        score: score,
        bpm: bpm,
      ).length;

      wavBytes = await Isolate.run(() {
        final sf2 = SynthDroneMcpContext.createIsolatedSoundFontService(
          nativeFilePath: nativeSf2Path,
          nativeBytes: nativeSf2Bytes,
          nativeCustomLib: nativeSf2CustomLib,
          pureBankSnapshot: sf2Snapshot,
          activePatch: activeSf2Patch,
          sampleRate: sampleRate,
        );
        try {
          PolyphonicVoicePool? pool;
          if (engine == 'polyphonic') {
            pool = PolyphonicVoicePool(sampleRate: sampleRate.toDouble())
              ..waveform = polyWaveform
              ..pulseWidth = polyPulseWidth
              ..masterGain = polyMasterGain
              ..attackSeconds = polyAttack
              ..decaySeconds = polyDecay
              ..sustainLevel = polySustain
              ..releaseSeconds = polyRelease;
          }
          return const OfflineScoreWavRenderer().renderScoreToWav(
            score: score,
            bpm: bpm,
            sampleRate: sampleRate,
            a4Ref: a4Ref,
            soundFontService: sf2,
            sf2Patch: sf2Patch,
            polyphonicPool: pool,
            format: sampleFormat,
            enableTpdfDither: enableTpdfDither,
          );
        } finally {
          sf2?.dispose();
        }
      });
    }

    if (cancelToken?.isCancelled ?? false) {
      throw const McpException.internalError('Task cancelled by client.');
    }
    onProgress?.call(1.0, 2.0);

    final outFile = ctx.facade.pathGuard.resolveFile(outputPath);
    await SynthDroneMcpContext.writeBytesEnsuringParent(outFile, wavBytes);
    onProgress?.call(2.0, 2.0);

    return McpToolResult.json({
      'outputPath': outFile.path,
      'sourceMode': sourceMode,
      'engine': engine,
      'eventCount': renderedEventCount,
      'durationSeconds': durationSeconds,
      'sampleRate': sampleRate,
      'sampleFormat': sampleFormat.name,
      'channels': outputChannels,
      'bitsPerSample': sampleFormat.bitsPerSample,
      'sizeBytes': wavBytes.lengthInBytes,
    });
  }

  Future<McpToolResult> handleSf2LoadBank(Map<String, dynamic> args) async {
    final resetToEssentials =
        SynthDroneMcpContext.optionalBool(args, 'resetToEssentials') ?? false;
    final sf2FilePath = SynthDroneMcpContext.optionalString(
      args,
      'sf2FilePath',
    );

    if (resetToEssentials) {
      ctx.soundFontService.resetToEssentialsBank();
    } else {
      if (sf2FilePath == null) {
        throw const McpException.invalidParams(
          'Provide "sf2FilePath" or set "resetToEssentials" to true.',
        );
      }
      final file = ctx.facade.pathGuard.resolveFile(sf2FilePath);
      if (!await file.exists()) {
        throw McpException.fileNotFound(
          'SoundFont2 file not found: $sf2FilePath',
        );
      }
      final bytes = await file.readAsBytes();
      try {
        // Parseo fuera del hilo principal: el servidor MCP sigue atendiendo
        // otras solicitudes durante la carga de bancos de hasta cientos de MB.
        await ctx.soundFontService.loadSoundFontFromBytesAsync(bytes);
      } catch (e) {
        throw McpException.acousticError('Failed to parse SoundFont2 file: $e');
      }
    }

    final sf = ctx.soundFontService.activeSoundFont;
    return McpToolResult.json({
      'soundFontName': sf.soundFontName,
      'activePatch': ctx.soundFontService.activePatch,
      'presetCount': sf.presets.length,
      'instrumentCount': sf.instruments.length,
      'sampleCount': sf.sampleHeaders.length,
      'presets': sf.presets
          .map(
            (p) => {
              'name': p.name,
              'patch': p.patch,
              'bank': p.bank,
              'zoneCount': p.zones.length,
            },
          )
          .toList(growable: false),
    });
  }

  Future<McpToolResult> handleSf2RenderNote(Map<String, dynamic> args) async {
    final midiPitch = SynthDroneMcpContext.requireInt(
      args,
      'midiPitch',
    ).clamp(0, 127);
    final outputPath = SynthDroneMcpContext.requireString(args, 'outputPath');
    final patch = SynthDroneMcpContext.optionalInt(args, 'patch');
    final durationSeconds =
        (SynthDroneMcpContext.optionalDouble(args, 'durationSeconds') ?? 1.0)
            .clamp(0.05, 30.0);
    final velocity = (SynthDroneMcpContext.optionalInt(args, 'velocity') ?? 100)
        .clamp(1, 127);
    final sampleRate =
        (SynthDroneMcpContext.optionalInt(args, 'sampleRate') ?? 44100).clamp(
          8000,
          96000,
        );

    if (patch != null) {
      ctx.soundFontService.selectPatch(patch.clamp(0, 127));
    }

    final activePatch = ctx.soundFontService.activePatch;
    final preset = ctx.soundFontService.activeSoundFont.findPreset(activePatch);
    final wavBytes = ctx.soundFontService.synthesizeNoteWav(
      midiPitch: midiPitch,
      durationSeconds: durationSeconds,
      velocity: velocity,
      sampleRate: sampleRate,
    );

    final outFile = ctx.facade.pathGuard.resolveFile(outputPath);
    await SynthDroneMcpContext.writeBytesEnsuringParent(outFile, wavBytes);

    return McpToolResult.json({
      'outputPath': outFile.path,
      'patch': activePatch,
      'presetName': preset?.name ?? 'Fallback Sine',
      'midiPitch': midiPitch,
      'velocity': velocity,
      'durationSeconds': durationSeconds,
      'sampleRate': sampleRate,
      'sizeBytes': wavBytes.lengthInBytes,
    });
  }
}
