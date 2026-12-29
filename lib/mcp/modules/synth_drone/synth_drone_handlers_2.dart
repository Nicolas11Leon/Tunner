import 'dart:isolate';
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart';
import '../../../features/audio_synthesizer/data/stem_export_persistence_service.dart';
import '../../../features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import '../../../features/audio_synthesizer/domain/stem_export_entity.dart';
import '../../../features/drone/domain/drone_timbre.dart';
import '../../../features/drone/domain/harmonic_drone_config.dart';
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../../../features/tuner/domain/temperament_engine.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'synth_drone_context.dart';

class SynthDroneMcpHandlers2 {
  final SynthDroneMcpContext ctx;

  const SynthDroneMcpHandlers2(this.ctx);

  Future<McpToolResult> handlePolyphonicRenderChord(
    Map<String, dynamic> args,
  ) async {
    final rawNotes = args['midiNotes'];
    if (rawNotes is! List || rawNotes.isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "midiNotes" must be a non-empty list of MIDI note integers.',
      );
    }
    final midiNotes = <int>[];
    for (final n in rawNotes) {
      if (n is! num) {
        throw const McpException.invalidParams(
          'All entries in "midiNotes" must be integers.',
        );
      }
      midiNotes.add(n.toInt().clamp(0, 127));
    }

    final durationSeconds = SynthDroneMcpContext.requireDouble(
      args,
      'durationSeconds',
    ).clamp(0.05, 30.0);
    final outputPath = SynthDroneMcpContext.requireString(args, 'outputPath');
    final velocity =
        (SynthDroneMcpContext.optionalDouble(args, 'velocity') ?? 0.8).clamp(
          0.05,
          1.0,
        );
    final sampleRate =
        (SynthDroneMcpContext.optionalInt(args, 'sampleRate') ?? 44100).clamp(
          8000,
          96000,
        );
    final rawWaveform = SynthDroneMcpContext.optionalString(args, 'waveform');

    final pool = ctx.voicePool.cloneIsolated(sampleRate: sampleRate.toDouble());

    if (rawWaveform != null) {
      pool.waveform = SynthDroneMcpContext.parseWaveform(rawWaveform);
    }

    final rawAdsr = args['adsr'];
    if (rawAdsr != null) {
      if (rawAdsr is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'Parameter "adsr" must be a JSON object.',
        );
      }
      final attack = SynthDroneMcpContext.optionalDouble(rawAdsr, 'attack');
      final decay = SynthDroneMcpContext.optionalDouble(rawAdsr, 'decay');
      final sustain = SynthDroneMcpContext.optionalDouble(rawAdsr, 'sustain');
      final release = SynthDroneMcpContext.optionalDouble(rawAdsr, 'release');
      if (attack != null) pool.attackSeconds = attack;
      if (decay != null) pool.decaySeconds = decay;
      if (sustain != null) pool.sustainLevel = sustain;
      if (release != null) pool.releaseSeconds = release;
    }

    for (final midi in midiNotes) {
      pool.noteOn(midi, velocity);
    }

    final wavBytes = pool.renderWavBlock(
      durationSeconds: durationSeconds,
      sampleRate: sampleRate,
    );
    pool.panic();

    final outFile = ctx.facade.pathGuard.resolveFile(outputPath);
    await SynthDroneMcpContext.writeBytesEnsuringParent(outFile, wavBytes);

    return McpToolResult.json({
      'outputPath': outFile.path,
      'renderedNotes': midiNotes,
      'waveform': pool.waveform.name,
      'channels': 2,
      'sampleRate': sampleRate,
      'durationSeconds': durationSeconds,
      'sizeBytes': wavBytes.lengthInBytes,
    });
  }

  Future<McpToolResult> handleExportStemsAndMidi(Map<String, dynamic> args) {
    return handleExportStemsAndMidiAdvanced(args);
  }

  Future<McpToolResult> handleExportStemsAndMidiAdvanced(
    Map<String, dynamic> args, {
    CancelToken? cancelToken,
    void Function(double progress, double total)? onProgress,
  }) async {
    final bpm = SynthDroneMcpContext.requireInt(args, 'bpm').clamp(20, 300);
    final trackTitle = SynthDroneMcpContext.requireString(args, 'trackTitle');
    final sampleRate =
        (SynthDroneMcpContext.optionalInt(args, 'sampleRate') ?? 44100).clamp(
          8000,
          96000,
        );
    final sampleFormat = SynthDroneMcpContext.parseSampleFormat(
      SynthDroneMcpContext.optionalString(args, 'sampleFormat'),
    );
    final enableTpdfDither =
        SynthDroneMcpContext.optionalBool(args, 'enableTpdfDither') ?? true;
    final engine = SynthDroneMcpContext.optionalString(args, 'engine') ?? 'sf2';
    final a4Ref = SynthDroneMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0;
    final outputSubfolder = SynthDroneMcpContext.optionalString(
      args,
      'outputSubfolder',
    );

    if (engine != 'additive' && engine != 'sf2' && engine != 'polyphonic') {
      throw McpException.invalidParams(
        'Invalid engine "$engine". Expected additive, sf2, or polyphonic.',
      );
    }

    if (outputSubfolder != null) {
      if (outputSubfolder.contains('..') ||
          outputSubfolder.contains('/') ||
          outputSubfolder.contains('\\') ||
          outputSubfolder.contains('\x00')) {
        throw McpException.securityViolation(
          'Invalid outputSubfolder containing path traversal characters: $outputSubfolder',
        );
      }
      ctx.facade.pathGuard.resolveDirectory(outputSubfolder);
    }

    final rawFullScore = args['fullScoreJson'];
    final rawScore = args['scoreJson'];
    final bool isScoreJsonFullSong =
        rawScore is Map<String, dynamic> &&
        rawScore.containsKey('parts') &&
        rawScore['parts'] is List;
    final bool hasFullSong = rawFullScore != null || isScoreJsonFullSong;

    FullSongScore? fullScore;
    HierarchicalScore? hierarchicalScore;
    SongPackage? package;

    if (hasFullSong) {
      final Object? rawFull = rawFullScore ?? rawScore;
      if (rawFull is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'Parameter "fullScoreJson" must be a JSON object.',
        );
      }
      fullScore = FullSongScore.fromJson(rawFull);
      if (fullScore.parts.isEmpty) {
        throw const McpException.invalidParams(
          'FullSongScore must contain at least one Part.',
        );
      }
    } else if (rawScore != null) {
      if (rawScore is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'Parameter "scoreJson" must be a JSON object.',
        );
      }
      hierarchicalScore = HierarchicalScore.fromMap(rawScore);
    } else if (ctx.facade.scoreSession.activeSongPackage != null) {
      package = ctx.facade.scoreSession.activeSongPackage;
      hierarchicalScore = package!.score;
    } else {
      throw const McpException.invalidParams(
        'Provide "scoreJson", "fullScoreJson", or load an active score in the session.',
      );
    }

    if (hierarchicalScore != null &&
        hierarchicalScore.measures.length >
            SynthDroneMcpContext.maxSynthMeasuresCap) {
      throw McpException.invalidParams(
        'Score contains ${hierarchicalScore.measures.length} measures, exceeding maximum cap of $SynthDroneMcpContext.maxSynthMeasuresCap.',
      );
    }

    final config = StemExportConfig(
      sampleRate: sampleRate,
      sampleFormat: sampleFormat,
      enableTpdfDither: enableTpdfDither,
      includeMasterMixdown:
          SynthDroneMcpContext.optionalBool(args, 'includeMasterMixdown') ??
          true,
      includeIndividualStems:
          SynthDroneMcpContext.optionalBool(args, 'includeIndividualStems') ??
          true,
      includeMidiFile:
          SynthDroneMcpContext.optionalBool(args, 'includeMidiFile') ?? true,
      includeMelodyTrack:
          SynthDroneMcpContext.optionalBool(args, 'includeMelodyTrack') ?? true,
      includeMetronomeTrack:
          SynthDroneMcpContext.optionalBool(args, 'includeMetronomeTrack') ??
          true,
      includeAccompanimentTrack:
          SynthDroneMcpContext.optionalBool(
            args,
            'includeAccompanimentTrack',
          ) ??
          true,
    );

    final bool useSf2 = engine == 'sf2';
    final bool useNativeSf2 =
        useSf2 && ctx.soundFontService.isUsingNativeTinySoundFont;
    final String? nativeSf2Path = useNativeSf2
        ? ctx.soundFontService.nativeSourceFilePath
        : null;
    final Uint8List? nativeSf2Bytes = useNativeSf2
        ? ctx.soundFontService.nativeSourceBytes
        : null;
    final String? nativeSf2CustomLib = useNativeSf2
        ? ctx.soundFontService.nativeCustomLibraryPath
        : null;
    final sf2Snapshot = (useSf2 && !useNativeSf2)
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

    onProgress?.call(0.0, 2.0);
    if (cancelToken?.isCancelled ?? false) {
      throw const McpException.internalError('Task cancelled by client.');
    }

    // Closures in this scope may share a context. Capture the path value so
    // the persistence callback cannot pull the live facade into Isolate.run.
    final exportRoot = ctx.facade.pathGuard.canonicalRootPath;
    final synth = ctx.stemSynthesizer;
    final mixer = MixerConsoleEntity(
      metronomeTrack: MixerConsoleEntity.defaultSetup().metronomeTrack,
      stems: package?.tracks ?? const [],
    );
    final bundle = await Isolate.run(() {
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
        if (fullScore != null) {
          return synth.exportFullSongStemsAndMidi(
            score: fullScore,
            bpm: bpm,
            trackTitle: trackTitle,
            config: config,
            a4Ref: a4Ref,
            soundFontService: sf2,
            polyphonicPool: pool,
          );
        }
        return synth.exportStemsAndMidi(
          score: hierarchicalScore!,
          mixerConsole: mixer,
          package: package,
          bpm: bpm,
          trackTitle: trackTitle,
          config: config,
          a4Ref: a4Ref,
          soundFontService: sf2,
          melodyPatch: sf2?.activePatch,
          polyphonicPool: pool,
        );
      } finally {
        sf2?.dispose();
      }
    });

    if (cancelToken?.isCancelled ?? false) {
      throw const McpException.internalError('Task cancelled by client.');
    }
    onProgress?.call(1.0, 2.0);

    final persistence = StemExportPersistenceService(
      documentsPathProvider: () async => exportRoot,
    );
    final savedPaths = await persistence.saveExportBundle(
      bundle,
      customSubfolder: outputSubfolder,
    );
    onProgress?.call(2.0, 2.0);

    return McpToolResult.json({
      'savedPaths': savedPaths,
      'totalBytes': bundle.totalBytes,
      'sampleFormat': sampleFormat.name,
      'files': bundle.files.map((f) => f.toJson()).toList(growable: false),
      'tracksWithoutNotes': bundle.tracksWithoutNotes,
    });
  }

  Future<McpToolResult> handleDroneGenerateWav(Map<String, dynamic> args) {
    return handleDroneGenerateWavAdvanced(args);
  }

  Future<McpToolResult> handleDroneGenerateWavAdvanced(
    Map<String, dynamic> args, {
    CancelToken? cancelToken,
    void Function(double progress, double total)? onProgress,
  }) async {
    final rootNoteIndex = SynthDroneMcpContext.requireInt(
      args,
      'rootNoteIndex',
    ).clamp(0, 11);
    final octave = SynthDroneMcpContext.requireInt(args, 'octave').clamp(0, 8);
    final outputPath = SynthDroneMcpContext.requireString(args, 'outputPath');
    final includeFifth =
        SynthDroneMcpContext.optionalBool(args, 'includeFifth') ?? true;
    final includeOctave =
        SynthDroneMcpContext.optionalBool(args, 'includeOctave') ?? false;
    final rawTimbre =
        SynthDroneMcpContext.optionalString(args, 'timbre') ??
        DroneTimbre.warmFlute.name;
    final harmonicBalance =
        (SynthDroneMcpContext.optionalDouble(args, 'harmonicBalance') ?? 0.35)
            .clamp(0.0, 1.0);
    final volume = (SynthDroneMcpContext.optionalDouble(args, 'volume') ?? 0.7)
        .clamp(0.0, 1.0);
    final a4Ref = SynthDroneMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0;
    final temperamentId =
        SynthDroneMcpContext.optionalString(args, 'temperamentId') ?? 'equal';
    final temperamentRootKey =
        (SynthDroneMcpContext.optionalInt(args, 'temperamentRootKey') ?? 0)
            .clamp(0, 11);
    final durationSeconds =
        (SynthDroneMcpContext.optionalDouble(args, 'durationSeconds') ?? 2.0)
            .clamp(0.2, 30.0);
    final sampleRate =
        (SynthDroneMcpContext.optionalInt(args, 'sampleRate') ?? 44100).clamp(
          8000,
          96000,
        );

    final timbre = SynthDroneMcpContext.parseDroneTimbre(rawTimbre);
    final temperament = TemperamentEngine.getById(temperamentId);
    final config = HarmonicDroneConfig(
      rootNoteIndex: rootNoteIndex,
      octave: octave,
      includeFifth: includeFifth,
      includeOctave: includeOctave,
      timbre: timbre,
      volume: volume,
      harmonicBalance: harmonicBalance,
    );

    final droneSynth = ctx.droneSynthesizer;
    final freqs = droneSynth.calculateFrequencies(
      config: config,
      a4Ref: a4Ref,
      temperament: temperament,
      temperamentRootKey: temperamentRootKey,
    );

    onProgress?.call(0.0, 2.0);
    if (cancelToken?.isCancelled ?? false) {
      throw const McpException.internalError('Task cancelled by client.');
    }

    final wavBytes = await Isolate.run(
      () => droneSynth.generateDroneWavBuffer(
        config: config,
        a4Ref: a4Ref,
        temperament: temperament,
        temperamentRootKey: temperamentRootKey,
        sampleRate: sampleRate,
        durationSeconds: durationSeconds,
        applyConfigVolume: true,
      ),
    );

    if (cancelToken?.isCancelled ?? false) {
      throw const McpException.internalError('Task cancelled by client.');
    }
    onProgress?.call(1.0, 2.0);

    final outFile = ctx.facade.pathGuard.resolveFile(outputPath);
    await SynthDroneMcpContext.writeBytesEnsuringParent(outFile, wavBytes);
    onProgress?.call(2.0, 2.0);

    return McpToolResult.json({
      'outputPath': outFile.path,
      'rootDisplayName': config.rootDisplayName,
      'timbre': timbre.name,
      'volume': volume,
      'temperamentId': temperament.id,
      'frequenciesHz': freqs,
      'sampleRate': sampleRate,
      'durationSeconds': durationSeconds,
      'sizeBytes': wavBytes.lengthInBytes,
    });
  }
}
