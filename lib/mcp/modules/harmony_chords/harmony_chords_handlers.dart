import 'dart:typed_data';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../features/chord_analyzer/domain/chroma_vector_calculator.dart';
import '../../../features/chord_analyzer/domain/polyphonic_chord_recognizer.dart';
import '../../../features/chord_analyzer/domain/polyphonic_multitone_detector.dart';
import '../../../features/harmonic_tutor/domain/harmonic_reference_synth.dart';
import '../../../features/harmonic_tutor/domain/harmonic_role_entity.dart';
import '../../../features/harmonic_tutor/domain/just_intonation_calculator.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'harmony_chords_context.dart';

class HarmonyChordsMcpHandlers {
  final HarmonyChordsMcpContext ctx;

  const HarmonyChordsMcpHandlers(this.ctx);

  Future<McpToolResult> handleAnalyzeChordFromPcm(
    Map<String, dynamic> args,
  ) async {
    final loaded = await loadSamplesOrWav(args);
    final a4Ref =
        HarmonyChordsMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0;
    final noiseGateRms =
        HarmonyChordsMcpContext.optionalDouble(args, 'noiseGateRms') ?? 0.008;
    final minMidi = (HarmonyChordsMcpContext.optionalInt(args, 'minMidi') ?? 21)
        .clamp(0, 127);
    final maxMidi =
        (HarmonyChordsMcpContext.optionalInt(args, 'maxMidi') ?? 108).clamp(
          minMidi,
          127,
        );
    final stateless =
        HarmonyChordsMcpContext.optionalBool(args, 'stateless') ?? true;

    if (a4Ref <= 0.0) {
      throw const McpException.invalidParams(
        'Parameter "a4Ref" must be positive.',
      );
    }

    final calculator = ChromaVectorCalculator(
      minMidiNote: minMidi,
      maxMidiNote: maxMidi,
    );
    final chroma = calculator.calculateFromSamples(
      samples: loaded.samples,
      sampleRate: loaded.sampleRate,
      a4Ref: a4Ref,
      noiseGateRms: noiseGateRms,
    );

    final recognizer = stateless
        ? PolyphonicChordRecognizer(stateless: true, calculator: calculator)
        : ctx.statefulRecognizer;
    final chord = recognizer.identifyFromChroma(chroma, stateless: stateless);

    return McpToolResult.json({
      ...chord.toJson(),
      'sampleRate': loaded.sampleRate,
      'sampleCount': loaded.samples.length,
      'stateless': stateless,
      if (loaded.wavPath != null) 'wavPath': loaded.wavPath,
    });
  }

  Future<McpToolResult> handleAnalyzeChordFromFrequencies(
    Map<String, dynamic> args,
  ) async {
    final rawMap = args['frequencyAmplitudes'];
    if (rawMap is! Map || rawMap.isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "frequencyAmplitudes" must be a non-empty object mapping Hz strings to amplitudes.',
      );
    }

    final a4Ref =
        HarmonyChordsMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0;
    final stateless =
        HarmonyChordsMcpContext.optionalBool(args, 'stateless') ?? true;
    if (a4Ref <= 0.0) {
      throw const McpException.invalidParams(
        'Parameter "a4Ref" must be positive.',
      );
    }

    final freqAmps = <double, double>{};
    for (final entry in rawMap.entries) {
      final freq = double.tryParse(entry.key.toString());
      final ampVal = entry.value;
      if (freq == null || !freq.isFinite || freq <= 0.0) {
        throw McpException.invalidParams(
          'Invalid frequency key "${entry.key}" in frequencyAmplitudes.',
        );
      }
      if (ampVal is! num || !ampVal.isFinite) {
        throw McpException.invalidParams(
          'Invalid amplitude value for frequency "${entry.key}".',
        );
      }
      freqAmps[freq] = ampVal.toDouble();
    }

    const calculator = ChromaVectorCalculator();
    final chroma = calculator.calculateFromFrequencies(
      frequencyAmplitudes: freqAmps,
      a4Ref: a4Ref,
    );
    final recognizer = stateless
        ? PolyphonicChordRecognizer(stateless: true, calculator: calculator)
        : ctx.statefulRecognizer;
    final chord = recognizer.identifyFromChroma(chroma, stateless: stateless);

    return McpToolResult.json({
      ...chord.toJson(),
      'a4Ref': a4Ref,
      'stateless': stateless,
    });
  }

  Future<McpToolResult> handleDetectPolyphonicVoicing(
    Map<String, dynamic> args,
  ) async {
    final loaded = await loadSamplesOrWav(args);
    final a4Ref =
        HarmonyChordsMcpContext.optionalDouble(args, 'a4Ref') ?? 440.0;
    final maxVoices =
        (HarmonyChordsMcpContext.optionalInt(args, 'maxVoices') ?? 6).clamp(
          1,
          16,
        );
    final minMidi = (HarmonyChordsMcpContext.optionalInt(args, 'minMidi') ?? 21)
        .clamp(0, 127);
    final maxMidi =
        (HarmonyChordsMcpContext.optionalInt(args, 'maxMidi') ?? 108).clamp(
          minMidi,
          127,
        );
    final noiseGateRms =
        HarmonyChordsMcpContext.optionalDouble(args, 'noiseGateRms') ?? 0.008;
    final stateless =
        HarmonyChordsMcpContext.optionalBool(args, 'stateless') ?? true;

    if (a4Ref <= 0.0) {
      throw const McpException.invalidParams(
        'Parameter "a4Ref" must be positive.',
      );
    }

    final detector = PolyphonicMultiToneDetector(
      minMidiNote: minMidi,
      maxMidiNote: maxMidi,
      maxVoices: maxVoices,
      noiseGateRms: noiseGateRms,
      chordRecognizer: PolyphonicChordRecognizer(stateless: stateless),
    );
    final result = detector.detectFromSamples(
      samples: loaded.samples,
      sampleRate: loaded.sampleRate,
      a4Ref: a4Ref,
    );

    String? slashSymbol;
    bool isInverted = false;
    final bass = result.bassVoice;
    if (result.chord.isRecognized && bass != null) {
      isInverted = bass.pitchClassIndex != result.chord.rootNoteIndex;
      slashSymbol = isInverted
          ? '${result.chord.symbol}/${bass.noteNameInternational}'
          : result.chord.symbol;
    }

    return McpToolResult.json({
      ...result.toJson(),
      'isInverted': isInverted,
      'slashSymbol': slashSymbol,
      'sampleRate': loaded.sampleRate,
      'sampleCount': loaded.samples.length,
      if (loaded.wavPath != null) 'wavPath': loaded.wavPath,
    });
  }

  Future<McpToolResult> handleAnalyzeJustIntonation(
    Map<String, dynamic> args,
  ) async {
    final userFreq = HarmonyChordsMcpContext.requireDouble(
      args,
      'userFrequencyHz',
    );
    final rootFreq = HarmonyChordsMcpContext.requireDouble(
      args,
      'rootFrequencyHz',
    );
    final forcedRoleRaw = HarmonyChordsMcpContext.optionalString(
      args,
      'forcedRole',
    );
    final rootNoteName = HarmonyChordsMcpContext.optionalString(
      args,
      'rootNoteName',
    );
    final chordTypeRaw = HarmonyChordsMcpContext.optionalString(
      args,
      'chordType',
    );
    final updateSession =
        HarmonyChordsMcpContext.optionalBool(args, 'updateSession') ?? true;

    if (userFreq <= 0.0 || rootFreq <= 0.0) {
      throw const McpException.invalidParams(
        'Parameters "userFrequencyHz" and "rootFrequencyHz" must be strictly positive.',
      );
    }

    final forcedRole = forcedRoleRaw != null
        ? HarmonyChordsMcpContext.parseHarmonicRole(forcedRoleRaw)
        : null;
    final analysis = JustIntonationCalculator.analyze(
      userFrequency: userFreq,
      rootFrequency: rootFreq,
      forcedRole: forcedRole,
    );

    if (updateSession) {
      ctx.forcedRole = forcedRole ?? ctx.forcedRole;
      ctx.session = ctx.session.copyWith(
        rootNoteName: rootNoteName ?? ctx.session.rootNoteName,
        rootFrequency: rootFreq,
        chordType: chordTypeRaw != null
            ? HarmonyChordsMcpContext.parseHarmonicChordType(chordTypeRaw)
            : ctx.session.chordType,
        activeAnalysis: analysis,
      );
    }

    return McpToolResult.json(
      HarmonyChordsMcpContext.serializeAnalysis(analysis),
    );
  }

  Future<McpToolResult> handleCalculateJiTargetFrequency(
    Map<String, dynamic> args,
  ) async {
    final rootFreq = HarmonyChordsMcpContext.requireDouble(
      args,
      'rootFrequencyHz',
    );
    if (rootFreq <= 0.0) {
      throw const McpException.invalidParams(
        'Parameter "rootFrequencyHz" must be strictly positive.',
      );
    }
    final role = HarmonyChordsMcpContext.parseHarmonicRole(
      HarmonyChordsMcpContext.requireString(args, 'role'),
    );
    final octaveOffset =
        HarmonyChordsMcpContext.optionalInt(args, 'octaveOffset') ?? 0;

    final targetFreq = JustIntonationCalculator.targetFrequency(
      rootFrequency: rootFreq,
      role: role,
      octaveOffset: octaveOffset,
    );

    return McpToolResult.json({
      'rootFrequencyHz': rootFreq,
      'role': role.name,
      'octaveOffset': octaveOffset,
      'targetFrequencyHz': targetFreq,
      'ratio': '${role.numerator}/${role.denominator}',
      'ratioDecimal': role.ratio,
      'justCents': role.justCents,
      'tetOffsetCents': role.tetOffsetCents,
    });
  }

  Future<McpToolResult> handleSynthesizeJiReferenceChord(
    Map<String, dynamic> args,
  ) async {
    final rootFreq = HarmonyChordsMcpContext.requireDouble(
      args,
      'rootFrequencyHz',
    );
    if (rootFreq <= 0.0) {
      throw const McpException.invalidParams(
        'Parameter "rootFrequencyHz" must be strictly positive.',
      );
    }
    final durationMs =
        (HarmonyChordsMcpContext.optionalInt(args, 'durationMs') ?? 2000).clamp(
          50,
          30000,
        );
    final volume =
        (HarmonyChordsMcpContext.optionalDouble(args, 'volume') ?? 0.4).clamp(
          0.0,
          1.0,
        );
    final sampleRate =
        (HarmonyChordsMcpContext.optionalInt(args, 'sampleRate') ?? 44100)
            .clamp(8000, 192000);
    final chordTypeRaw = HarmonyChordsMcpContext.optionalString(
      args,
      'chordType',
    );
    final outputPathRaw = HarmonyChordsMcpContext.optionalString(
      args,
      'outputPath',
    );

    final rawRoles = args['roles'];
    final List<HarmonicRole> roles;
    HarmonicChordType? resolvedChordType;

    if (rawRoles is List && rawRoles.isNotEmpty) {
      roles = rawRoles
          .map((e) => HarmonyChordsMcpContext.parseHarmonicRole(e.toString()))
          .toList(growable: false);
    } else {
      resolvedChordType = chordTypeRaw != null
          ? HarmonyChordsMcpContext.parseHarmonicChordType(chordTypeRaw)
          : HarmonicChordType.majorTriad;
      roles = resolvedChordType.roles;
    }

    final synth = HarmonicReferenceSynth(sampleRate: sampleRate);
    final buffer = synth.generateChordBuffer(
      rootFrequency: rootFreq,
      roles: roles,
      durationMs: durationMs,
      volume: volume,
    );

    double peakAmplitude = 0.0;
    final samples64 = Float64List(buffer.length);
    for (int i = 0; i < buffer.length; i++) {
      final v = buffer[i].toDouble();
      samples64[i] = v;
      final absV = v.abs();
      if (absV > peakAmplitude) {
        peakAmplitude = absV;
      }
    }

    final voicesHz = roles
        .map((r) => rootFreq * r.ratio)
        .toList(growable: false);

    String? writtenPath;
    int? byteLength;
    if (outputPathRaw != null) {
      final outFile = ctx.facade.pathGuard.resolveFile(outputPathRaw);
      final wavBytes = ctx.wavCodec.encodeMono16Bit(
        samples64,
        sampleRate: sampleRate,
      );
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(wavBytes, flush: true);
      writtenPath = outFile.path;
      byteLength = wavBytes.length;
    }

    ctx.session = ctx.session.copyWith(
      rootFrequency: rootFreq,
      chordType: resolvedChordType ?? ctx.session.chordType,
      isDroneActive: true,
    );

    return McpToolResult.json({
      'sampleRate': sampleRate,
      'totalSamples': buffer.length,
      'durationMs': durationMs,
      'roles': roles.map((r) => r.name).toList(growable: false),
      'voicesHz': voicesHz,
      'peakAmplitude': peakAmplitude,
      'wavFilePath': ?writtenPath,
      'byteLength': ?byteLength,
    });
  }

  Future<McpToolResult> handleConfigureTutorSession(
    Map<String, dynamic> args,
  ) async {
    final rootNoteName = HarmonyChordsMcpContext.optionalString(
      args,
      'rootNoteName',
    );
    final rootFrequencyHz = HarmonyChordsMcpContext.optionalDouble(
      args,
      'rootFrequencyHz',
    );
    final chordTypeRaw = HarmonyChordsMcpContext.optionalString(
      args,
      'chordType',
    );
    final forcedRoleRaw = HarmonyChordsMcpContext.optionalString(
      args,
      'forcedRole',
    );
    final clearForcedRole =
        HarmonyChordsMcpContext.optionalBool(args, 'clearForcedRole') ?? false;
    final isDroneActive = HarmonyChordsMcpContext.optionalBool(
      args,
      'isDroneActive',
    );
    final isListening = HarmonyChordsMcpContext.optionalBool(
      args,
      'isListening',
    );

    if (rootFrequencyHz != null && rootFrequencyHz <= 0.0) {
      throw const McpException.invalidParams(
        'Parameter "rootFrequencyHz" must be strictly positive.',
      );
    }

    if (clearForcedRole) {
      ctx.forcedRole = null;
    } else if (forcedRoleRaw != null) {
      ctx.forcedRole = HarmonyChordsMcpContext.parseHarmonicRole(forcedRoleRaw);
    }

    ctx.session = ctx.session.copyWith(
      rootNoteName: rootNoteName,
      rootFrequency: rootFrequencyHz,
      chordType: chordTypeRaw != null
          ? HarmonyChordsMcpContext.parseHarmonicChordType(chordTypeRaw)
          : null,
      isDroneActive: isDroneActive,
      isListening: isListening,
    );

    return McpToolResult.json(serializeSession());
  }

  Map<String, dynamic> serializeSession() {
    final active = ctx.session.activeAnalysis;
    return {
      'rootNoteName': ctx.session.rootNoteName,
      'rootFrequency': ctx.session.rootFrequency,
      'chordType': ctx.session.chordType.name,
      'forcedRole': ctx.forcedRole?.name,
      'isDroneActive': ctx.session.isDroneActive,
      'isListening': ctx.session.isListening,
      'activeAnalysis': active != null
          ? HarmonyChordsMcpContext.serializeAnalysis(active)
          : null,
    };
  }

  Future<({List<double> samples, double sampleRate, String? wavPath})>
  loadSamplesOrWav(Map<String, dynamic> args) async {
    final wavPathRaw = HarmonyChordsMcpContext.optionalString(args, 'wavPath');
    if (wavPathRaw != null) {
      final file = ctx.facade.pathGuard.resolveFile(wavPathRaw);
      if (!await file.exists()) {
        throw McpException.fileNotFound('WAV file not found: $wavPathRaw');
      }
      final bytes = await file.readAsBytes();
      try {
        final decoded = OfflineWavDecoder.decode(bytes);
        return (
          samples: decoded.samples,
          sampleRate: decoded.sampleRate.toDouble(),
          wavPath: file.path,
        );
      } on FormatException catch (e) {
        throw McpException.acousticError(
          'Invalid WAV file "$wavPathRaw": ${e.message}',
        );
      }
    }

    final rawSamples = args['samples'];
    if (rawSamples is! List || rawSamples.isEmpty) {
      throw const McpException.invalidParams(
        'Provide either a non-empty "samples" array or a valid "wavPath".',
      );
    }
    final samples = <double>[];
    for (final v in rawSamples) {
      if (v is! num || !v.isFinite) {
        throw const McpException.invalidParams(
          'All entries in "samples" must be finite numbers.',
        );
      }
      samples.add(v.toDouble());
    }
    final sampleRate =
        HarmonyChordsMcpContext.optionalDouble(args, 'sampleRate') ?? 44100.0;
    if (sampleRate <= 0.0) {
      throw const McpException.invalidParams(
        'Parameter "sampleRate" must be strictly positive.',
      );
    }
    return (samples: samples, sampleRate: sampleRate, wavPath: null);
  }
}
