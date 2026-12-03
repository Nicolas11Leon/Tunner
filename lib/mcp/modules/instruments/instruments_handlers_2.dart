import '../../../features/instrument/domain/musical_phrase_entity.dart';
import '../../../features/instrument/domain/procedural_instrument_synthesizer.dart';
import '../../../features/instrument/domain/smart_instrument_detector.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'instruments_context.dart';

class InstrumentsMcpHandlers2 {
  final InstrumentsMcpContext ctx;

  const InstrumentsMcpHandlers2(this.ctx);

  Future<McpToolResult> handleSynthesizeInstrumentPhrase(
    Map<String, dynamic> args,
  ) async {
    final instrumentId = InstrumentsMcpContext.requireString(
      args,
      'instrumentId',
    );
    final outputWavPath = InstrumentsMcpContext.requireString(
      args,
      'outputWavPath',
    );
    final phraseId = InstrumentsMcpContext.optionalString(args, 'phraseId');
    final rawCustomNotes = args['customNotes'];
    final bpmOverride = InstrumentsMcpContext.optionalInt(args, 'bpm');
    final sampleRate =
        InstrumentsMcpContext.optionalInt(args, 'sampleRate') ??
        ProceduralInstrumentSynthesizer.sampleRate;

    if (bpmOverride != null && (bpmOverride < 20 || bpmOverride > 300)) {
      throw const McpException.invalidParams(
        'Parameter "bpm" must be between 20 and 300.',
      );
    }
    if (sampleRate < 8000 || sampleRate > 192000) {
      throw const McpException.invalidParams(
        'Parameter "sampleRate" must be between 8000 and 192000 Hz.',
      );
    }

    final MusicalPhraseEntity phrase;
    if (rawCustomNotes != null) {
      if (rawCustomNotes is! List || rawCustomNotes.isEmpty) {
        throw const McpException.invalidParams(
          'Parameter "customNotes" must be a non-empty array.',
        );
      }
      final notes = <MusicalPhraseNote>[];
      for (final raw in rawCustomNotes) {
        if (raw is! Map<String, dynamic>) {
          throw const McpException.invalidParams(
            'Each item in "customNotes" must be an object.',
          );
        }
        final midi = InstrumentsMcpContext.requireInt(raw, 'midiNote');
        InstrumentsMcpContext.validateMidiRange(midi, 'customNotes[].midiNote');
        final ticks = InstrumentsMcpContext.requireInt(raw, 'durationTicks');
        if (ticks <= 0) {
          throw const McpException.invalidParams(
            'Each note "durationTicks" must be >= 1.',
          );
        }
        final vel =
            InstrumentsMcpContext.optionalDouble(raw, 'velocity') ?? 0.8;
        final isRest =
            InstrumentsMcpContext.optionalBool(raw, 'isRest') ?? false;
        notes.add(
          MusicalPhraseNote(
            midiNote: midi,
            durationTicks: ticks,
            velocity: vel.clamp(0.0, 1.0),
            isRest: isRest,
          ),
        );
      }
      phrase = MusicalPhraseEntity(
        id: 'custom_phrase',
        title: 'Custom MCP Phrase',
        description: 'User-defined phrase synthesized via MCP.',
        genreOrTradition: 'Custom',
        defaultBpm: bpmOverride ?? 120,
        notes: notes,
      );
    } else if (phraseId != null && phraseId.isNotEmpty) {
      final found = MusicalPhraseEntity.canonicalPhrases
          .where((p) => p.id == phraseId)
          .toList();
      if (found.isEmpty) {
        throw McpException.fileNotFound(
          'Canonical phrase not found: "$phraseId".',
        );
      }
      phrase = found.first;
    } else {
      throw const McpException.invalidParams(
        'Provide either "phraseId" or "customNotes".',
      );
    }

    final universal = ctx.requireUniversalInstrument(instrumentId);
    final rawCust = args['customization'];
    final custMap = rawCust is Map<String, dynamic>
        ? rawCust
        : const <String, dynamic>{};
    final customization = ctx.buildCustomizationProfile(universal, custMap);
    ctx.sessionCustomizations[universal.universalId] = customization;

    final outputFile = ctx.facade.pathGuard.resolveFile(outputWavPath);
    if (!await outputFile.parent.exists()) {
      await outputFile.parent.create(recursive: true);
    }

    final effectiveBpm = bpmOverride ?? phrase.defaultBpm;
    final pcmSamples = ProceduralInstrumentSynthesizer.synthesizePhrase(
      customization: customization,
      phrase: phrase,
      bpmOverride: effectiveBpm,
      sampleRate: sampleRate,
    );
    final wavBytes = ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
      pcmSamples,
      sampleRate: sampleRate,
    );
    await outputFile.writeAsBytes(wavBytes, flush: true);

    final durationSeconds = pcmSamples.length / sampleRate;

    return McpToolResult.json({
      'instrumentId': instrumentId,
      'universalId': universal.universalId,
      'phraseId': phrase.id,
      'outputWavPath': outputFile.path,
      'bpm': effectiveBpm,
      'totalTicks': phrase.totalTicks,
      'sampleRate': sampleRate,
      'numSamples': pcmSamples.length,
      'durationSeconds': durationSeconds,
      'bytesWritten': wavBytes.length,
    });
  }

  Future<McpToolResult> handleDetectInstrumentFromSignature(
    Map<String, dynamic> args,
  ) async {
    final fundamentalHz = InstrumentsMcpContext.requireDouble(
      args,
      'fundamentalFrequencyHz',
    );
    final clarity = InstrumentsMcpContext.requireDouble(args, 'clarity');
    final spectralCentroidHz = InstrumentsMcpContext.requireDouble(
      args,
      'spectralCentroidHz',
    );
    final limit = InstrumentsMcpContext.optionalInt(args, 'limit') ?? 3;
    final minimumConfidence =
        InstrumentsMcpContext.optionalDouble(args, 'minimumConfidence') ?? 0.75;

    if (fundamentalHz <= 0 || !fundamentalHz.isFinite) {
      throw const McpException.invalidParams(
        'Parameter "fundamentalFrequencyHz" must be > 0.',
      );
    }
    if (clarity < 0.0 || clarity > 1.0) {
      throw const McpException.invalidParams(
        'Parameter "clarity" must be between 0.0 and 1.0.',
      );
    }
    if (spectralCentroidHz < 0.0 || !spectralCentroidHz.isFinite) {
      throw const McpException.invalidParams(
        'Parameter "spectralCentroidHz" must be >= 0.',
      );
    }

    final rawOvertones = args['overtoneAmplitudes'];
    if (rawOvertones is! List || rawOvertones.isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "overtoneAmplitudes" must be a non-empty array of numbers.',
      );
    }
    final overtones = <double>[];
    for (final v in rawOvertones) {
      if (v is! num || !v.isFinite || v < 0) {
        throw McpException.invalidParams(
          'Invalid overtone amplitude value: $v',
        );
      }
      overtones.add(v.toDouble());
    }

    final signature = AcousticSignature(
      fundamentalFrequencyHz: fundamentalHz,
      clarity: clarity,
      overtoneAmplitudes: overtones,
      spectralCentroidHz: spectralCentroidHz,
    );

    final candidates = ctx.smartDetector.detectCandidates(
      signature,
      limit: limit.clamp(1, 9),
    );
    final best = ctx.smartDetector.bestMatch(
      signature,
      minimumConfidence: minimumConfidence.clamp(0.0, 1.0),
    );

    return McpToolResult.json({
      'signatureMetrics': {
        'fundamentalFrequencyHz': signature.fundamentalFrequencyHz,
        'clarity': signature.clarity,
        'spectralCentroidHz': signature.spectralCentroidHz,
        'oddHarmonicEnergyFraction': signature.oddHarmonicEnergyFraction,
        'highFrequencyHarmonicRatio': signature.highFrequencyHarmonicRatio,
      },
      'bestMatch': best != null
          ? InstrumentsMcpContext.smartMatchToJson(best)
          : null,
      'candidatesCount': candidates.length,
      'candidates': candidates
          .map(InstrumentsMcpContext.smartMatchToJson)
          .toList(growable: false),
    });
  }
}
