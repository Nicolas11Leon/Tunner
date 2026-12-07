import 'dart:convert';

import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/music_domain/temperament_engine.dart';
import 'tuner_viewmodel.dart';

/// Resolves and applies a dropped [StudioDragPayloadKind.tuningPreset]
/// onto [TunerViewModel], updating concert pitch ($A_4$) and temperament
/// cleanly for Tuner, Harmonic Drone, and Acoustic Lab drop zones.
class TunerPresetDropHelper {
  const TunerPresetDropHelper._();

  static const Map<String, int> _noteNameToPitchClass = <String, int>{
    'c': 0,
    'do': 0,
    'c#': 1,
    'db': 1,
    'do#': 1,
    'reb': 1,
    'd': 2,
    're': 2,
    'd#': 3,
    'eb': 3,
    're#': 3,
    'mib': 3,
    'e': 4,
    'mi': 4,
    'f': 5,
    'fa': 5,
    'f#': 6,
    'gb': 6,
    'fa#': 6,
    'solb': 6,
    'g': 7,
    'sol': 7,
    'g#': 8,
    'ab': 8,
    'sol#': 8,
    'lab': 8,
    'a': 9,
    'la': 9,
    'a#': 10,
    'bb': 10,
    'la#': 10,
    'sib': 10,
    'b': 11,
    'si': 11,
  };

  /// Applies reference frequency and temperament from [payload] to [viewModel].
  static Future<StudioDropExecutionResult> applyTuningPreset({
    required TunerViewModel viewModel,
    required StudioDragPayload payload,
    required StudioDropAction action,
    bool applyDroneRoot = false,
  }) async {
    final decodedJson = _tryDecodeJson(payload);

    final double? referenceHz = _extractReferenceHz(payload, decodedJson);
    final String? temperamentId = _extractTemperamentId(payload, decodedJson);
    final int? rootKey = _extractRootKey(payload, decodedJson);

    final bool temperamentOnly = action.actionId == 'apply_temperament_only';
    var appliedSomething = false;

    if (!temperamentOnly && referenceHz != null) {
      viewModel.setReferencePitch(referenceHz);
      appliedSomething = true;
    }

    if (temperamentId != null) {
      viewModel.setTemperament(temperamentId);
      appliedSomething = true;
    }

    if (rootKey != null) {
      viewModel.setTemperamentRoot(rootKey);
      if (applyDroneRoot) {
        await viewModel.setDroneConfig(
          viewModel.droneConfig.copyWith(rootNoteIndex: rootKey),
        );
      }
      appliedSomething = true;
    }

    if (!appliedSomething) {
      return StudioDropExecutionResult.failure(
        'El preset "${payload.title}" no contiene referencia Hz ni temperamento.',
      );
    }

    final a4Label = '${viewModel.referencePitch.toStringAsFixed(1)} Hz';
    final tempName = viewModel.selectedTemperament.name;
    return StudioDropExecutionResult.ok(
      'Preset "${payload.title}" aplicado: A4 = $a4Label, $tempName',
    );
  }

  static Map<String, Object?>? _tryDecodeJson(StudioDragPayload payload) {
    final bytes = payload.bytes;
    if (bytes == null || bytes.isEmpty) {
      return null;
    }
    try {
      final raw = utf8.decode(bytes, allowMalformed: true).trim();
      if (raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static double? _extractReferenceHz(
    StudioDragPayload payload,
    Map<String, Object?>? json,
  ) {
    if (payload.referenceHz != null) {
      return payload.referenceHz;
    }
    final fromMeta = _readDouble(
      payload.metadata['referenceHz'] ?? payload.metadata['referencePitch'],
    );
    if (fromMeta != null) {
      return fromMeta;
    }
    if (json != null) {
      return _readDouble(json['referenceHz'] ?? json['referencePitch']);
    }
    return null;
  }

  static String? _extractTemperamentId(
    StudioDragPayload payload,
    Map<String, Object?>? json,
  ) {
    final raw =
        (payload.metadata['temperamentId'] ??
                payload.metadata['temperament'] ??
                json?['temperamentId'] ??
                json?['temperament'])
            as String?;
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    final normalized = raw.trim().toLowerCase();
    for (final t in TemperamentEngine.allTemperaments) {
      if (t.id.toLowerCase() == normalized ||
          t.name.toLowerCase() == normalized) {
        return t.id;
      }
    }
    return raw.trim();
  }

  static int? _extractRootKey(
    StudioDragPayload payload,
    Map<String, Object?>? json,
  ) {
    final rawIndex =
        payload.metadata['rootKey'] ??
        payload.metadata['temperamentRootKey'] ??
        payload.metadata['rootNoteIndex'] ??
        json?['rootKey'] ??
        json?['temperamentRootKey'];
    if (rawIndex is int) {
      return (rawIndex % 12 + 12) % 12;
    }
    if (rawIndex is num) {
      return (rawIndex.round() % 12 + 12) % 12;
    }

    final keyStr = payload.musicalKey;
    if (keyStr != null && keyStr.trim().isNotEmpty) {
      final token = keyStr
          .trim()
          .split(RegExp(r'\s+'))
          .first
          .replaceAll(RegExp(r'[^A-Za-z#]'), '')
          .toLowerCase();
      return _noteNameToPitchClass[token];
    }
    return null;
  }

  static double? _readDouble(Object? value) {
    if (value is num && value.isFinite && value > 0) {
      return value.toDouble();
    }
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      if (parsed != null && parsed.isFinite && parsed > 0) {
        return parsed;
      }
    }
    return null;
  }
}
