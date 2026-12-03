import '../../../core/domain/theory/theory.dart';
import '../../../features/instrument/domain/instrument_catalog_bridge.dart';
import '../../../features/instrument/domain/procedural_instrument_synthesizer.dart';
import '../../../features/instrument/domain/universal_instrument_definition.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'instruments_context.dart';

class InstrumentsMcpHandlers1 {
  final InstrumentsMcpContext ctx;

  const InstrumentsMcpHandlers1(this.ctx);

  Future<McpToolResult> handleSearchInstruments(
    Map<String, dynamic> args,
  ) async {
    final query = InstrumentsMcpContext.optionalString(args, 'query');
    final categoryRaw = InstrumentsMcpContext.optionalString(args, 'category');
    final subfamilyRaw = InstrumentsMcpContext.optionalString(
      args,
      'subfamily',
    );
    final minMidiNote = InstrumentsMcpContext.optionalInt(args, 'minMidiNote');
    final maxMidiNote = InstrumentsMcpContext.optionalInt(args, 'maxMidiNote');
    final onlyTransposing =
        InstrumentsMcpContext.optionalBool(args, 'onlyTransposing') ?? false;

    List<UniversalInstrumentDefinition> candidates =
        query != null && query.isNotEmpty
        ? UniversalInstrumentDefinition.search(query)
        : List<UniversalInstrumentDefinition>.from(
            UniversalInstrumentDefinition.masterCatalog,
          );

    if (categoryRaw != null && categoryRaw.isNotEmpty) {
      final category = InstrumentsMcpContext.parseCategory(categoryRaw);
      candidates = candidates.where((i) => i.category == category).toList();
    }

    if (subfamilyRaw != null && subfamilyRaw.isNotEmpty) {
      final subfamily = InstrumentsMcpContext.parseSubfamily(subfamilyRaw);
      candidates = candidates.where((i) => i.subfamily == subfamily).toList();
    }

    if (minMidiNote != null) {
      InstrumentsMcpContext.validateMidiRange(minMidiNote, 'minMidiNote');
      candidates = candidates
          .where((i) => i.acousticRange.containsMidiNote(minMidiNote))
          .toList();
    }

    if (maxMidiNote != null) {
      InstrumentsMcpContext.validateMidiRange(maxMidiNote, 'maxMidiNote');
      candidates = candidates
          .where((i) => i.acousticRange.containsMidiNote(maxMidiNote))
          .toList();
    }

    if (onlyTransposing) {
      candidates = candidates.where((i) => i.isTransposing).toList();
    }

    final serialized = candidates
        .map(InstrumentCatalogBridge.universalToJson)
        .toList(growable: false);

    return McpToolResult.json({
      'total': serialized.length,
      'matches': serialized,
    });
  }

  Future<McpToolResult> handleGetInstrumentDetail(
    Map<String, dynamic> args,
  ) async {
    final instrumentId = InstrumentsMcpContext.requireString(
      args,
      'instrumentId',
    );
    final referencePitchA4 =
        InstrumentsMcpContext.optionalDouble(args, 'referencePitchA4') ?? 440.0;
    InstrumentsMcpContext.validateReferencePitch(
      referencePitchA4,
      'referencePitchA4',
    );

    final universal = InstrumentCatalogBridge.findUniversalByAnyId(
      instrumentId,
    );
    if (universal == null) {
      final legacy = InstrumentCatalogBridge.findProfileByAnyId(instrumentId);
      if (legacy != null) {
        return McpToolResult.json({
          'foundInUniversalCatalog': false,
          'legacyProfile': InstrumentCatalogBridge.profileToJson(legacy),
        });
      }
      throw McpException.fileNotFound('Instrument not found: "$instrumentId".');
    }

    final scaledTuning = universal.standardTuningFrequenciesFor(
      referencePitchHz: referencePitchA4,
    );
    final activeCustomization =
        ctx.sessionCustomizations[universal.universalId];

    return McpToolResult.json({
      'foundInUniversalCatalog': true,
      ...InstrumentCatalogBridge.universalToJson(universal),
      'referencePitchA4': referencePitchA4,
      'standardTuningFrequenciesScaled': scaledTuning,
      'visualProfile': {
        'rendererType': universal.visualProfile.rendererType.name,
        'rendererCode': universal.visualProfile.rendererType.code,
        'visualMaterialTheme': universal.visualProfile.visualMaterialTheme,
        'primaryAccentHex': InstrumentsMcpContext.toHexArgb(
          universal.visualProfile.primaryAccentHex,
        ),
        'secondaryAccentHex': InstrumentsMcpContext.toHexArgb(
          universal.visualProfile.secondaryAccentHex,
        ),
        'surfaceHex': InstrumentsMcpContext.toHexArgb(
          universal.visualProfile.surfaceHex,
        ),
        'smuflGlyph': universal.visualProfile.smuflGlyph,
        'tactileLabels': List<String>.from(
          universal.visualProfile.tactileLabels,
        ),
      },
      'activeCustomization': activeCustomization != null
          ? InstrumentsMcpContext.customizationToJson(activeCustomization)
          : null,
    });
  }

  Future<McpToolResult> handleValidateInstrumentRange(
    Map<String, dynamic> args,
  ) async {
    final instrumentId = InstrumentsMcpContext.requireString(
      args,
      'instrumentId',
    );
    final rawMidiNotes = args['midiNotes'];
    final rawFrequencies = args['frequenciesHz'];

    if (rawMidiNotes == null && rawFrequencies == null) {
      throw const McpException.invalidParams(
        'Provide at least one of "midiNotes" or "frequenciesHz".',
      );
    }

    final universal = InstrumentCatalogBridge.findUniversalByAnyId(
      instrumentId,
    );
    final profile = InstrumentCatalogBridge.findProfileByAnyId(instrumentId);
    if (universal == null && profile == null) {
      throw McpException.fileNotFound('Instrument not found: "$instrumentId".');
    }

    final outOfRangeItems = <Map<String, dynamic>>[];

    final minFreq =
        universal?.acousticRange.minFrequencyHz ?? profile!.minFrequencyHz;
    final maxFreq =
        universal?.acousticRange.maxFrequencyHz ?? profile!.maxFrequencyHz;
    final minMidi =
        universal?.acousticRange.minMidiNote ??
        InstrumentsMcpContext.frequencyToNearestMidi(minFreq);
    final maxMidi =
        universal?.acousticRange.maxMidiNote ??
        InstrumentsMcpContext.frequencyToNearestMidi(maxFreq);

    if (rawMidiNotes != null) {
      if (rawMidiNotes is! List) {
        throw const McpException.invalidParams(
          'Parameter "midiNotes" must be an array of integers.',
        );
      }
      for (final item in rawMidiNotes) {
        if (item is! num || item % 1 != 0) {
          throw McpException.invalidParams(
            'Invalid MIDI note value in "midiNotes": $item',
          );
        }
        final midi = item.toInt();
        InstrumentsMcpContext.validateMidiRange(midi, 'midiNotes[]');
        final inRange = universal != null
            ? universal.acousticRange.containsMidiNote(midi)
            : (midi >= minMidi && midi <= maxMidi);
        if (!inRange) {
          outOfRangeItems.add({
            'type': 'midiNote',
            'input': midi,
            'reason': midi < minMidi
                ? 'Below instrument minimum MIDI note ($minMidi).'
                : 'Above instrument maximum MIDI note ($maxMidi).',
          });
        }
      }
    }

    if (rawFrequencies != null) {
      if (rawFrequencies is! List) {
        throw const McpException.invalidParams(
          'Parameter "frequenciesHz" must be an array of numbers.',
        );
      }
      for (final item in rawFrequencies) {
        if (item is! num || !item.isFinite || item <= 0) {
          throw McpException.invalidParams(
            'Invalid frequency value in "frequenciesHz": $item',
          );
        }
        final hz = item.toDouble();
        final inRange = universal != null
            ? universal.acousticRange.containsFrequency(hz)
            : (hz >= minFreq && hz <= maxFreq);
        if (!inRange) {
          outOfRangeItems.add({
            'type': 'frequencyHz',
            'input': hz,
            'reason': hz < minFreq
                ? 'Below instrument minimum frequency (${minFreq.toStringAsFixed(2)} Hz).'
                : 'Above instrument maximum frequency (${maxFreq.toStringAsFixed(2)} Hz).',
          });
        }
      }
    }

    return McpToolResult.json({
      'instrumentId': instrumentId,
      'universalId': universal?.universalId,
      'displayName': universal?.displayName ?? profile!.name,
      'allInRange': outOfRangeItems.isEmpty,
      'outOfRangeCount': outOfRangeItems.length,
      'outOfRangeItems': outOfRangeItems,
      'supportedRange': {
        'minMidiNote': minMidi,
        'maxMidiNote': maxMidi,
        'minFrequencyHz': minFreq,
        'maxFrequencyHz': maxFreq,
      },
    });
  }

  Future<McpToolResult> handleTransposeNote(Map<String, dynamic> args) async {
    final note = InstrumentsMcpContext.requireString(args, 'note');
    final instrumentId = InstrumentsMcpContext.requireString(
      args,
      'instrumentId',
    );
    final direction =
        InstrumentsMcpContext.optionalString(args, 'direction') ??
        'written_to_sounding';
    final a4RefHz =
        InstrumentsMcpContext.optionalDouble(args, 'a4RefHz') ?? 440.0;
    final outputFormat =
        InstrumentsMcpContext.optionalString(args, 'outputFormat') ??
        'scientific';

    InstrumentsMcpContext.validateReferencePitch(a4RefHz, 'a4RefHz');

    if (direction != 'written_to_sounding' &&
        direction != 'sounding_to_written') {
      throw McpException.invalidParams(
        'Parameter "direction" must be "written_to_sounding" or "sounding_to_written".',
      );
    }
    if (outputFormat != 'scientific' && outputFormat != 'solfege') {
      throw McpException.invalidParams(
        'Parameter "outputFormat" must be "scientific" or "solfege".',
      );
    }

    final profile = InstrumentCatalogBridge.findProfileByAnyId(instrumentId);
    if (profile == null) {
      throw McpException.fileNotFound('Instrument not found: "$instrumentId".');
    }

    final inputMidi = ctx.transpositionService.noteNameToMidi(note);
    if (inputMidi == null) {
      throw McpException.invalidMusicTheory(
        'Unrecognized musical note syntax: "$note".',
      );
    }

    final useScientific = outputFormat == 'scientific';
    final String resultNote;
    final int soundingMidi;
    final int writtenMidi;

    if (direction == 'written_to_sounding') {
      resultNote = ctx.transpositionService.getSoundingNote(
        note,
        profile,
        useScientificNotation: useScientific,
      );
      writtenMidi = inputMidi;
      soundingMidi = inputMidi + profile.transpositionSemitones;
    } else {
      resultNote = ctx.transpositionService.getWrittenNote(
        note,
        profile,
        useScientificNotation: useScientific,
      );
      soundingMidi = inputMidi;
      writtenMidi = inputMidi - profile.transpositionSemitones;
    }

    final soundingFrequencyHz = direction == 'written_to_sounding'
        ? ctx.transpositionService.getSoundingFrequency(
            note,
            profile,
            a4Ref: a4RefHz,
          )
        : PitchConverter.midiToFrequency(soundingMidi, a4: a4RefHz);

    return McpToolResult.json({
      'inputNote': note,
      'inputMidi': inputMidi,
      'direction': direction,
      'outputFormat': outputFormat,
      'resultNote': resultNote,
      'writtenMidi': writtenMidi,
      'soundingMidi': soundingMidi,
      'soundingFrequencyHz': soundingFrequencyHz,
      'a4RefHz': a4RefHz,
      'transpositionSemitones': profile.transpositionSemitones,
      'instrumentId': profile.id,
      'universalId': InstrumentCatalogBridge.universalIdForLegacyId(profile.id),
      'instrumentKey': profile.key.name,
      'notationClef': profile.clef.name,
    });
  }

  Future<McpToolResult> handleCalculateMicrotonalFrequency(
    Map<String, dynamic> args,
  ) async {
    final instrumentId = InstrumentsMcpContext.requireString(
      args,
      'instrumentId',
    );
    final midiNote = InstrumentsMcpContext.requireInt(args, 'midiNote');
    InstrumentsMcpContext.validateMidiRange(midiNote, 'midiNote');
    final stringIndex = InstrumentsMcpContext.optionalInt(args, 'stringIndex');
    if (stringIndex != null && stringIndex < 0) {
      throw const McpException.invalidParams(
        'Parameter "stringIndex" must be >= 0.',
      );
    }

    final universal = ctx.requireUniversalInstrument(instrumentId);
    final customization = ctx.buildCustomizationProfile(universal, args);

    final frequencyHz = customization.calculateFrequencyForMidiNote(
      midiNote,
      stringIndex: stringIndex,
    );
    final transposedMidiNote = midiNote + universal.transpositionSemitones;
    final equal12EdoHz = PitchConverter.midiToFrequency(
      transposedMidiNote,
      a4: customization.referencePitchA4,
    );
    final totalOffsetCents = PitchConverter.centsBetween(
      frequencyHz,
      equal12EdoHz,
    );

    return McpToolResult.json({
      'instrumentId': instrumentId,
      'universalId': universal.universalId,
      'midiNote': midiNote,
      'transposedMidiNote': transposedMidiNote,
      'stringIndex': stringIndex,
      'referencePitchA4': customization.referencePitchA4,
      'temperamentId': customization.temperament.id,
      'detuningPresetId': customization.detuningProfile.id,
      'frequencyHz': frequencyHz,
      'equal12EdoHz': equal12EdoHz,
      'totalOffsetCents': totalOffsetCents,
    });
  }

  Future<McpToolResult> handleGetStandardTuning(
    Map<String, dynamic> args,
  ) async {
    final instrumentId = InstrumentsMcpContext.requireString(
      args,
      'instrumentId',
    );
    final referencePitchA4 =
        InstrumentsMcpContext.optionalDouble(args, 'referencePitchA4') ?? 440.0;
    InstrumentsMcpContext.validateReferencePitch(
      referencePitchA4,
      'referencePitchA4',
    );

    final universal = ctx.requireUniversalInstrument(instrumentId);
    final freqs = universal.standardTuningFrequenciesFor(
      referencePitchHz: referencePitchA4,
    );
    final names = universal.acousticRange.standardTuningNoteNames;

    final strings = <Map<String, dynamic>>[];
    for (int i = 0; i < freqs.length; i++) {
      strings.add({
        'index': i,
        'noteName': i < names.length ? names[i] : 'String ${i + 1}',
        'frequencyHz': freqs[i],
      });
    }

    return McpToolResult.json({
      'instrumentId': instrumentId,
      'universalId': universal.universalId,
      'displayName': universal.displayName,
      'referencePitchA4': referencePitchA4,
      'stringCount': strings.length,
      'strings': strings,
    });
  }

  Future<McpToolResult> handleSynthesizeInstrumentNote(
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
    final durationSeconds =
        InstrumentsMcpContext.optionalDouble(args, 'durationSeconds') ?? 1.0;
    final velocity =
        InstrumentsMcpContext.optionalDouble(args, 'velocity') ?? 0.8;
    final sampleRate =
        InstrumentsMcpContext.optionalInt(args, 'sampleRate') ??
        ProceduralInstrumentSynthesizer.sampleRate;

    if (durationSeconds < 0.05 || durationSeconds > 15.0) {
      throw const McpException.invalidParams(
        'Parameter "durationSeconds" must be between 0.05 and 15.0.',
      );
    }
    if (velocity < 0.0 || velocity > 1.0) {
      throw const McpException.invalidParams(
        'Parameter "velocity" must be between 0.0 and 1.0.',
      );
    }
    if (sampleRate < 8000 || sampleRate > 192000) {
      throw const McpException.invalidParams(
        'Parameter "sampleRate" must be between 8000 and 192000 Hz.',
      );
    }

    final midiNote = InstrumentsMcpContext.optionalInt(args, 'midiNote');
    final explicitFreq = InstrumentsMcpContext.optionalDouble(
      args,
      'frequencyHz',
    );
    if (midiNote == null && explicitFreq == null) {
      throw const McpException.invalidParams(
        'Provide either "midiNote" or "frequencyHz".',
      );
    }
    if (midiNote != null) {
      InstrumentsMcpContext.validateMidiRange(midiNote, 'midiNote');
    }
    if (explicitFreq != null && (!explicitFreq.isFinite || explicitFreq <= 0)) {
      throw const McpException.invalidParams(
        'Parameter "frequencyHz" must be a finite number > 0.',
      );
    }

    final universal = ctx.requireUniversalInstrument(instrumentId);
    final rawCust = args['customization'];
    final custMap = rawCust is Map<String, dynamic>
        ? rawCust
        : const <String, dynamic>{};
    final customization = ctx.buildCustomizationProfile(universal, custMap);
    ctx.sessionCustomizations[universal.universalId] = customization;

    final frequencyHz =
        explicitFreq ?? customization.calculateFrequencyForMidiNote(midiNote!);

    final outputFile = ctx.facade.pathGuard.resolveFile(outputWavPath);
    if (!await outputFile.parent.exists()) {
      await outputFile.parent.create(recursive: true);
    }

    final pcmSamples = ProceduralInstrumentSynthesizer.synthesizeCustomNote(
      customization: customization,
      frequencyHz: frequencyHz,
      durationSeconds: durationSeconds,
      velocity: velocity,
      sampleRate: sampleRate,
    );
    final wavBytes = ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
      pcmSamples,
      sampleRate: sampleRate,
    );
    await outputFile.writeAsBytes(wavBytes, flush: true);

    return McpToolResult.json({
      'instrumentId': instrumentId,
      'universalId': universal.universalId,
      'outputWavPath': outputFile.path,
      'sampleRate': sampleRate,
      'numSamples': pcmSamples.length,
      'durationSeconds': durationSeconds,
      'bytesWritten': wavBytes.length,
      'frequencyHz': frequencyHz,
      'resonanceFactor': customization.resonanceFactor,
    });
  }
}
