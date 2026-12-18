import 'dj_action.dart';
import 'dj_midi_message.dart';

/// Continuous analog parameters controllable by MIDI faders, knobs, and jog wheels.
enum DjMidiContinuousParam {
  deckAVolume,
  deckBVolume,
  masterVolume,
  crossfader,
  deckAPitch,
  deckBPitch,
  deckAFilter,
  deckBFilter,
  deckAEqLow,
  deckAEqMid,
  deckAEqHigh,
  deckBEqLow,
  deckBEqMid,
  deckBEqHigh,
  deckAJog,
  deckBJog,
  deckATrim,
  deckBTrim,
}

extension DjMidiContinuousParamExtension on DjMidiContinuousParam {
  String get displayName {
    switch (this) {
      case DjMidiContinuousParam.deckAVolume:
        return 'Deck A: Channel Fader';
      case DjMidiContinuousParam.deckBVolume:
        return 'Deck B: Channel Fader';
      case DjMidiContinuousParam.masterVolume:
        return 'Master: Volume';
      case DjMidiContinuousParam.crossfader:
        return 'Mixer: Crossfader';
      case DjMidiContinuousParam.deckAPitch:
        return 'Deck A: Tempo / Pitch Fader';
      case DjMidiContinuousParam.deckBPitch:
        return 'Deck B: Tempo / Pitch Fader';
      case DjMidiContinuousParam.deckAFilter:
        return 'Deck A: Filter Knob';
      case DjMidiContinuousParam.deckBFilter:
        return 'Deck B: Filter Knob';
      case DjMidiContinuousParam.deckAEqLow:
        return 'Deck A: EQ Low';
      case DjMidiContinuousParam.deckAEqMid:
        return 'Deck A: EQ Mid';
      case DjMidiContinuousParam.deckAEqHigh:
        return 'Deck A: EQ High';
      case DjMidiContinuousParam.deckBEqLow:
        return 'Deck B: EQ Low';
      case DjMidiContinuousParam.deckBEqMid:
        return 'Deck B: EQ Mid';
      case DjMidiContinuousParam.deckBEqHigh:
        return 'Deck B: EQ High';
      case DjMidiContinuousParam.deckAJog:
        return 'Deck A: Jog Wheel';
      case DjMidiContinuousParam.deckBJog:
        return 'Deck B: Jog Wheel';
      case DjMidiContinuousParam.deckATrim:
        return 'Deck A: Trim / Gain';
      case DjMidiContinuousParam.deckBTrim:
        return 'Deck B: Trim / Gain';
    }
  }

  bool get isJogWheel =>
      this == DjMidiContinuousParam.deckAJog ||
      this == DjMidiContinuousParam.deckBJog;
}

/// Interpretation mode for a mapped MIDI control.
enum DjMidiControlMode {
  momentary,
  toggle,
  absoluteFader,
  absoluteKnob,
  relativeJog,
  pitchBend14Bit,
}

/// Strategy for resolving conflicting MIDI Learn assignments.
enum DjMidiConflictResolution { replaceExisting, keepExisting, allowDuplicate }

/// Single MIDI control binding mapping a hardware MIDI input to a DJ action or parameter.
class DjMidiBinding {
  final String controlKey;
  final DjMidiControlMode mode;
  final DjMidiRelativeEncoding relativeEncoding;
  final DjAction? discreteAction;
  final DjMidiContinuousParam? continuousParam;
  final bool inverted;
  final double sensitivity;
  final int? msbCc;
  final int? lsbCc;

  const DjMidiBinding({
    required this.controlKey,
    required this.mode,
    this.relativeEncoding = DjMidiRelativeEncoding.twosComplement,
    this.discreteAction,
    this.continuousParam,
    this.inverted = false,
    this.sensitivity = 1.0,
    this.msbCc,
    this.lsbCc,
  });

  bool get isDiscrete => discreteAction != null;
  bool get isContinuous => continuousParam != null;

  bool sameTargetAs(DjMidiBinding other) =>
      discreteAction == other.discreteAction &&
      continuousParam == other.continuousParam;

  String get targetDisplayName =>
      discreteAction?.displayName ??
      continuousParam?.displayName ??
      'Sin asignar';

  DjMidiBinding copyWith({
    String? controlKey,
    DjMidiControlMode? mode,
    DjMidiRelativeEncoding? relativeEncoding,
    DjAction? discreteAction,
    DjMidiContinuousParam? continuousParam,
    bool? inverted,
    double? sensitivity,
    int? msbCc,
    int? lsbCc,
  }) {
    return DjMidiBinding(
      controlKey: controlKey ?? this.controlKey,
      mode: mode ?? this.mode,
      relativeEncoding: relativeEncoding ?? this.relativeEncoding,
      discreteAction: discreteAction ?? this.discreteAction,
      continuousParam: continuousParam ?? this.continuousParam,
      inverted: inverted ?? this.inverted,
      sensitivity: sensitivity ?? this.sensitivity,
      msbCc: msbCc ?? this.msbCc,
      lsbCc: lsbCc ?? this.lsbCc,
    );
  }

  Map<String, dynamic> toJson() => {
    'controlKey': controlKey,
    'mode': mode.name,
    'relativeEncoding': relativeEncoding.name,
    if (discreteAction != null) 'discreteAction': discreteAction!.name,
    if (continuousParam != null) 'continuousParam': continuousParam!.name,
    'inverted': inverted,
    'sensitivity': sensitivity,
    if (msbCc != null) 'msbCc': msbCc,
    if (lsbCc != null) 'lsbCc': lsbCc,
  };

  factory DjMidiBinding.fromJson(Map<String, dynamic> json) {
    final modeName =
        json['mode'] as String? ?? DjMidiControlMode.momentary.name;
    final relName =
        json['relativeEncoding'] as String? ??
        DjMidiRelativeEncoding.twosComplement.name;
    final actionName = json['discreteAction'] as String?;
    final paramName = json['continuousParam'] as String?;

    return DjMidiBinding(
      controlKey: json['controlKey'] as String? ?? '',
      mode: DjMidiControlMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => DjMidiControlMode.momentary,
      ),
      relativeEncoding: DjMidiRelativeEncoding.values.firstWhere(
        (r) => r.name == relName,
        orElse: () => DjMidiRelativeEncoding.twosComplement,
      ),
      discreteAction: actionName == null
          ? null
          : DjAction.values.where((a) => a.name == actionName).firstOrNull,
      continuousParam: paramName == null
          ? null
          : DjMidiContinuousParam.values
                .where((p) => p.name == paramName)
                .firstOrNull,
      inverted: json['inverted'] as bool? ?? false,
      sensitivity: (json['sensitivity'] as num?)?.toDouble() ?? 1.0,
      msbCc: (json['msbCc'] as num?)?.toInt(),
      lsbCc: (json['lsbCc'] as num?)?.toInt(),
    );
  }
}

/// Represents a MIDI mapping conflict detected during MIDI Learn.
class DjMidiConflict {
  final String controlKey;
  final DjMidiBinding existingBinding;
  final DjMidiBinding newBinding;

  const DjMidiConflict({
    required this.controlKey,
    required this.existingBinding,
    required this.newBinding,
  });
}

/// Saveable external USB MIDI controller mapping profile.
class DjMidiProfileEntity {
  final String id;
  final String name;
  final String deviceName;
  final List<DjMidiBinding> bindings;
  final Map<String, String> metadata;

  const DjMidiProfileEntity({
    required this.id,
    required this.name,
    required this.deviceName,
    required this.bindings,
    this.metadata = const {},
  });

  /// Generic 2-deck DJ controller MIDI profile (Ch 1 Deck A, Ch 2 Deck B, Ch 1 Mixer).
  factory DjMidiProfileEntity.genericDjController() {
    return const DjMidiProfileEntity(
      id: 'generic_usb_midi_dj',
      name: 'Controlador MIDI USB Generico',
      deviceName: 'Generic USB MIDI Controller',
      bindings: [
        // Deck A Transport & Hot Cues (Ch 1 Notes)
        DjMidiBinding(
          controlKey: 'midi:ch1:note:11',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckAPlayPause,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:12',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckACue,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:88',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckASync,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:36',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckAHotCue1,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:37',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckAHotCue2,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:38',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckAHotCue3,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:39',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckAHotCue4,
        ),

        // Deck B Transport & Hot Cues (Ch 2 Notes)
        DjMidiBinding(
          controlKey: 'midi:ch2:note:11',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBPlayPause,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:12',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBCue,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:88',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBSync,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:36',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBHotCue1,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:37',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBHotCue2,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:38',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBHotCue3,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:39',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBHotCue4,
        ),

        // Mixer & Deck A Faders/Knobs/Jog
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:7',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.deckAVolume,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:8',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.crossfader,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:14',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.masterVolume,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:0',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.deckAPitch,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:23',
          mode: DjMidiControlMode.absoluteKnob,
          continuousParam: DjMidiContinuousParam.deckAFilter,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:15',
          mode: DjMidiControlMode.absoluteKnob,
          continuousParam: DjMidiContinuousParam.deckAEqLow,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:11',
          mode: DjMidiControlMode.absoluteKnob,
          continuousParam: DjMidiContinuousParam.deckAEqMid,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:7',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.deckAVolume,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:34',
          mode: DjMidiControlMode.relativeJog,
          continuousParam: DjMidiContinuousParam.deckAJog,
        ),

        // Deck B Faders/Knobs/Jog
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:7',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.deckBVolume,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:0',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.deckBPitch,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:23',
          mode: DjMidiControlMode.absoluteKnob,
          continuousParam: DjMidiContinuousParam.deckBFilter,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:15',
          mode: DjMidiControlMode.absoluteKnob,
          continuousParam: DjMidiContinuousParam.deckBEqLow,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:11',
          mode: DjMidiControlMode.absoluteKnob,
          continuousParam: DjMidiContinuousParam.deckBEqMid,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:34',
          mode: DjMidiControlMode.relativeJog,
          continuousParam: DjMidiContinuousParam.deckBJog,
        ),
      ],
    );
  }

  /// Pioneer DDJ-FLX4 standard USB MIDI controller profile.
  factory DjMidiProfileEntity.ddjFlx4Default() {
    return const DjMidiProfileEntity(
      id: 'pioneer_ddj_flx4_midi',
      name: 'Pioneer DDJ-FLX4 (USB MIDI)',
      deviceName: 'DDJ-FLX4',
      bindings: [
        DjMidiBinding(
          controlKey: 'midi:ch1:note:11',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckAPlayPause,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:12',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckACue,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:note:88',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckASync,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:11',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBPlayPause,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:12',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBCue,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:note:88',
          mode: DjMidiControlMode.momentary,
          discreteAction: DjAction.deckBSync,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:19',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.deckAVolume,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:19',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.deckBVolume,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch7:cc:31',
          mode: DjMidiControlMode.absoluteFader,
          continuousParam: DjMidiContinuousParam.crossfader,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch1:cc:34',
          mode: DjMidiControlMode.relativeJog,
          continuousParam: DjMidiContinuousParam.deckAJog,
        ),
        DjMidiBinding(
          controlKey: 'midi:ch2:cc:34',
          mode: DjMidiControlMode.relativeJog,
          continuousParam: DjMidiContinuousParam.deckBJog,
        ),
      ],
    );
  }

  static List<DjMidiProfileEntity> factoryProfiles() => [
    DjMidiProfileEntity.genericDjController(),
    DjMidiProfileEntity.ddjFlx4Default(),
  ];

  DjMidiBinding? findBinding(String controlKey) {
    for (final b in bindings) {
      if (b.controlKey == controlKey) return b;
    }
    return null;
  }

  List<DjMidiBinding> findBindingsForControl(String controlKey) =>
      bindings.where((b) => b.controlKey == controlKey).toList();

  List<DjMidiBinding> findBindingsForAction(DjAction action) =>
      bindings.where((b) => b.discreteAction == action).toList();

  List<DjMidiBinding> findBindingsForContinuousParam(
    DjMidiContinuousParam param,
  ) => bindings.where((b) => b.continuousParam == param).toList();

  /// Detects if [candidate] collides with an existing binding on the same [controlKey].
  DjMidiConflict? detectConflict(DjMidiBinding candidate) {
    for (final existing in bindings) {
      if (existing.controlKey == candidate.controlKey &&
          !existing.sameTargetAs(candidate)) {
        return DjMidiConflict(
          controlKey: candidate.controlKey,
          existingBinding: existing,
          newBinding: candidate,
        );
      }
    }
    return null;
  }

  /// Applies [binding] using the specified [resolution] strategy.
  DjMidiProfileEntity applyBinding(
    DjMidiBinding binding, {
    DjMidiConflictResolution resolution =
        DjMidiConflictResolution.replaceExisting,
  }) {
    final conflict = detectConflict(binding);
    if (conflict != null &&
        resolution == DjMidiConflictResolution.keepExisting) {
      return this;
    }

    final updated = <DjMidiBinding>[];
    for (final existing in bindings) {
      if (resolution == DjMidiConflictResolution.replaceExisting &&
          existing.controlKey == binding.controlKey) {
        continue;
      }
      if (existing.sameTargetAs(binding) &&
          existing.controlKey == binding.controlKey) {
        continue;
      }
      updated.add(existing);
    }
    updated.add(binding);

    return DjMidiProfileEntity(
      id: id,
      name: name,
      deviceName: deviceName,
      bindings: List.unmodifiable(updated),
      metadata: metadata,
    );
  }

  DjMidiProfileEntity removeBinding(
    String controlKey, {
    DjAction? action,
    DjMidiContinuousParam? param,
  }) {
    final updated = bindings.where((b) {
      if (b.controlKey != controlKey) return true;
      if (action != null && b.discreteAction != action) return true;
      if (param != null && b.continuousParam != param) return true;
      return false;
    }).toList();

    return DjMidiProfileEntity(
      id: id,
      name: name,
      deviceName: deviceName,
      bindings: List.unmodifiable(updated),
      metadata: metadata,
    );
  }

  DjMidiProfileEntity copyWith({
    String? id,
    String? name,
    String? deviceName,
    List<DjMidiBinding>? bindings,
    Map<String, String>? metadata,
  }) {
    return DjMidiProfileEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      deviceName: deviceName ?? this.deviceName,
      bindings: bindings ?? this.bindings,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'deviceName': deviceName,
    'bindings': bindings.map((b) => b.toJson()).toList(),
    'metadata': metadata,
  };

  factory DjMidiProfileEntity.fromJson(Map<String, dynamic> json) {
    final rawBindings = json['bindings'] as List<dynamic>? ?? const [];
    final rawMeta = json['metadata'] as Map<String, dynamic>? ?? const {};
    return DjMidiProfileEntity(
      id: json['id'] as String? ?? 'custom_midi_profile',
      name: json['name'] as String? ?? 'Perfil MIDI Personalizado',
      deviceName: json['deviceName'] as String? ?? 'USB MIDI Controller',
      bindings: rawBindings
          .whereType<Map<String, dynamic>>()
          .map(DjMidiBinding.fromJson)
          .where(
            (b) => b.controlKey.isNotEmpty && (b.isDiscrete || b.isContinuous),
          )
          .toList(),
      metadata: rawMeta.map((k, v) => MapEntry(k, v.toString())),
    );
  }
}
