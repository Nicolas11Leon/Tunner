import 'dart:math' as math;
import '../../../features/instrument/domain/instrument_catalog_bridge.dart';
import '../../../features/instrument/domain/instrument_customization_profile.dart';
import '../../../features/instrument/domain/instrument_transposition_service.dart';
import '../../../features/instrument/domain/musical_phrase_entity.dart';
import '../../../features/instrument/domain/per_note_detuning_profile.dart';
import '../../../features/instrument/domain/smart_instrument_detector.dart';
import '../../../features/instrument/domain/universal_instrument_definition.dart';
import '../../../features/instrument/domain/universal_instrument_taxonomy.dart';
import '../../../features/tuner/domain/temperament_engine.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class InstrumentsMcpContext {
  final TunnerHeadlessFacade facade;
  final InstrumentCatalogBridge catalogBridge;
  final InstrumentTranspositionService transpositionService;
  final SmartInstrumentDetector smartDetector;

  /// Session-scoped instrument customization profiles keyed by `universalId`.
  final Map<String, InstrumentCustomizationProfile> sessionCustomizations = {};

  InstrumentsMcpContext(
    this.facade, {
    this.catalogBridge = const InstrumentCatalogBridge(),
    this.transpositionService = const InstrumentTranspositionService(),
    SmartInstrumentDetector? smartDetector,
  }) : smartDetector = smartDetector ?? SmartInstrumentDetector();

  UniversalInstrumentDefinition requireUniversalInstrument(String id) {
    final universal = InstrumentCatalogBridge.findUniversalByAnyId(id);
    if (universal == null) {
      throw McpException.fileNotFound(
        'Universal instrument not found for id "$id".',
      );
    }
    return universal;
  }

  InstrumentCustomizationProfile buildCustomizationProfile(
    UniversalInstrumentDefinition universal,
    Map<String, dynamic> map,
  ) {
    final referencePitchA4 =
        InstrumentsMcpContext.optionalDouble(map, 'referencePitchA4') ?? 440.0;
    InstrumentsMcpContext.validateReferencePitch(
      referencePitchA4,
      'referencePitchA4',
    );

    final temperamentId = InstrumentsMcpContext.optionalString(
      map,
      'temperamentId',
    );
    final temperament = temperamentId != null && temperamentId.isNotEmpty
        ? TemperamentEngine.getById(temperamentId)
        : TemperamentEngine.equalTemperament;

    final detuningPresetId = InstrumentsMcpContext.optionalString(
      map,
      'detuningPresetId',
    );
    PerNoteDetuningProfile detuning = PerNoteDetuningProfile.standard;
    if (detuningPresetId != null && detuningPresetId.isNotEmpty) {
      final matches = PerNoteDetuningProfile.presets
          .where((p) => p.id == detuningPresetId)
          .toList();
      if (matches.isEmpty) {
        throw McpException.invalidParams(
          'Unknown detuningPresetId: "$detuningPresetId".',
        );
      }
      detuning = matches.first;
    }

    final rawNoteCents = map['customNoteCents'];
    if (rawNoteCents is Map) {
      for (final entry in rawNoteCents.entries) {
        final midi = int.tryParse(entry.key.toString());
        final cents = entry.value is num
            ? (entry.value as num).toDouble()
            : null;
        if (midi == null || cents == null) {
          throw McpException.invalidParams(
            'Invalid customNoteCents entry: ${entry.key}: ${entry.value}',
          );
        }
        detuning = detuning.withNoteOffset(midi, cents);
      }
    }

    final rawStringCents = map['customStringCents'];
    if (rawStringCents is Map) {
      for (final entry in rawStringCents.entries) {
        final idx = int.tryParse(entry.key.toString());
        final cents = entry.value is num
            ? (entry.value as num).toDouble()
            : null;
        if (idx == null || cents == null) {
          throw McpException.invalidParams(
            'Invalid customStringCents entry: ${entry.key}: ${entry.value}',
          );
        }
        detuning = detuning.withStringOffset(idx, cents);
      }
    }

    final attackMultiplier =
        (InstrumentsMcpContext.optionalDouble(map, 'attackMultiplier') ?? 1.0)
            .clamp(0.1, 5.0);
    final sustainMultiplier =
        (InstrumentsMcpContext.optionalDouble(map, 'sustainMultiplier') ?? 1.0)
            .clamp(0.2, 2.0);
    final harmonicBrightness =
        (InstrumentsMcpContext.optionalDouble(map, 'harmonicBrightness') ?? 1.0)
            .clamp(0.2, 2.0);
    final resonanceFactor =
        (InstrumentsMcpContext.optionalDouble(map, 'resonanceFactor') ??
                universal.timbralProfile.resonanceFactor)
            .clamp(0.0, 1.0);

    return InstrumentCustomizationProfile(
      instrument: universal,
      referencePitchA4: referencePitchA4,
      temperament: temperament,
      detuningProfile: detuning,
      attackMultiplier: attackMultiplier,
      sustainMultiplier: sustainMultiplier,
      harmonicBrightness: harmonicBrightness,
      resonanceFactor: resonanceFactor,
    );
  }

  static Map<String, dynamic> detuningProfileToJson(
    PerNoteDetuningProfile profile,
  ) {
    return {
      'id': profile.id,
      'name': profile.name,
      'description': profile.description,
      'centsOffsetsByMidiNote': {
        for (final e in profile.centsOffsetsByMidiNote.entries)
          e.key.toString(): e.value,
      },
      'centsOffsetsByStringIndex': {
        for (final e in profile.centsOffsetsByStringIndex.entries)
          e.key.toString(): e.value,
      },
    };
  }

  static Map<String, dynamic> phraseToJson(MusicalPhraseEntity phrase) {
    return {
      'id': phrase.id,
      'title': phrase.title,
      'description': phrase.description,
      'genreOrTradition': phrase.genreOrTradition,
      'defaultBpm': phrase.defaultBpm,
      'timeSignature': phrase.timeSignature,
      'totalTicks': phrase.totalTicks,
      'notes': phrase.notes
          .map(
            (n) => {
              'midiNote': n.midiNote,
              'durationTicks': n.durationTicks,
              'velocity': n.velocity,
              'isRest': n.isRest,
              if (n.lyricSyllable != null) 'lyricSyllable': n.lyricSyllable,
            },
          )
          .toList(growable: false),
    };
  }

  static Map<String, dynamic> customizationToJson(
    InstrumentCustomizationProfile c,
  ) {
    return {
      'referencePitchA4': c.referencePitchA4,
      'temperamentId': c.temperament.id,
      'detuningPresetId': c.detuningProfile.id,
      'attackMultiplier': c.attackMultiplier,
      'sustainMultiplier': c.sustainMultiplier,
      'harmonicBrightness': c.harmonicBrightness,
      'resonanceFactor': c.resonanceFactor,
    };
  }

  static Map<String, dynamic> smartMatchToJson(SmartInstrumentMatch match) {
    return {
      'instrument': InstrumentCatalogBridge.profileToJson(match.instrument),
      'confidence': match.confidence,
      'detectionReason': match.detectionReason,
      'soundFontPatch': match.soundFontPatch,
    };
  }

  static HornbostelSachsCategory parseCategory(String raw) {
    final norm = raw.trim().toLowerCase();
    for (final cat in HornbostelSachsCategory.values) {
      if (cat.name.toLowerCase() == norm || cat.code.toLowerCase() == norm) {
        return cat;
      }
    }
    throw McpException.invalidParams(
      'Unknown Hornbostel-Sachs category: "$raw".',
    );
  }

  static InstrumentSubfamily parseSubfamily(String raw) {
    final norm = raw.trim().toLowerCase();
    for (final sub in InstrumentSubfamily.values) {
      if (sub.name.toLowerCase() == norm || sub.code.toLowerCase() == norm) {
        return sub;
      }
    }
    throw McpException.invalidParams('Unknown instrument subfamily: "$raw".');
  }

  static int frequencyToNearestMidi(double hz) {
    if (hz <= 0) return 0;
    return (69 + 12 * (math.log(hz / 440.0) / math.ln2)).round().clamp(0, 127);
  }

  static String toHexArgb(int argb) =>
      '0x${argb.toUnsigned(32).toRadixString(16).padLeft(8, '0').toUpperCase()}';

  static void validateMidiRange(int midi, String name) {
    if (midi < 0 || midi > 127) {
      throw McpException.invalidParams(
        'Parameter "$name" must be in range 0..127 (got $midi).',
      );
    }
  }

  static void validateReferencePitch(double a4, String name) {
    if (!a4.isFinite || a4 < 415.0 || a4 > 466.0) {
      throw McpException.invalidParams(
        'Parameter "$name" must be between 415.0 and 466.0 Hz (got $a4).',
      );
    }
  }

  static String requireString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is! String || value.trim().isEmpty) {
      throw McpException.invalidParams(
        'Missing or invalid required string parameter "$key".',
      );
    }
    return value.trim();
  }

  static String? optionalString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    return value.trim();
  }

  static int requireInt(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is! num || value % 1 != 0) {
      throw McpException.invalidParams(
        'Missing or invalid required integer parameter "$key".',
      );
    }
    return value.toInt();
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! num || value % 1 != 0) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return value.toInt();
  }

  static double requireDouble(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is! num || !value.isFinite) {
      throw McpException.invalidParams(
        'Missing or invalid required numeric parameter "$key".',
      );
    }
    return value.toDouble();
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! num || !value.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return value.toDouble();
  }

  static bool? optionalBool(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return value;
  }
}
