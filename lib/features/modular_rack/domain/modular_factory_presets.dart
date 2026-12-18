/// Immutable factory preset definition for any modular rack unit.
class ModularModulePreset {
  final String id;
  final String moduleType;
  final String name;
  final String category;
  final Map<String, double> parameters;

  const ModularModulePreset({
    required this.id,
    required this.moduleType,
    required this.name,
    required this.category,
    required this.parameters,
  });
}

/// Curated factory presets for each modular rack DSP & synthesis unit.
abstract final class ModularFactoryPresetsCatalog {
  static const List<ModularModulePreset> allPresets = [
    ModularModulePreset(
      id: 'lfo_wobble_8th',
      moduleType: 'lfo',
      name: '1/8 Dub Wobble',
      category: 'Bass / Modulation',
      parameters: {'divisionIndex': 3.0, 'depth': 0.75, 'waveformIndex': 0.0},
    ),
    ModularModulePreset(
      id: 'lfo_trance_gate',
      moduleType: 'lfo',
      name: '1/16 Trance Gate',
      category: 'Rhythmic',
      parameters: {'divisionIndex': 4.0, 'depth': 1.0, 'waveformIndex': 3.0},
    ),
    ModularModulePreset(
      id: 'svf_acid_303',
      moduleType: 'svf_filter',
      name: 'Acid 303 Squelch',
      category: 'Synth Filter',
      parameters: {'cutoffHz': 680.0, 'resonance': 0.88, 'modeIndex': 0.0},
    ),
    ModularModulePreset(
      id: 'svf_vocal_air',
      moduleType: 'svf_filter',
      name: 'Vocal Air HPF',
      category: 'Vocal / Mastering',
      parameters: {'cutoffHz': 140.0, 'resonance': 0.15, 'modeIndex': 2.0},
    ),
    ModularModulePreset(
      id: 'adsr_pluck',
      moduleType: 'adsr',
      name: 'Tight Pluck',
      category: 'Envelope',
      parameters: {
        'attack': 0.005,
        'decay': 0.14,
        'sustain': 0.15,
        'release': 0.12,
      },
    ),
    ModularModulePreset(
      id: 'adsr_pad',
      moduleType: 'adsr',
      name: 'Lush Ambient Pad',
      category: 'Envelope',
      parameters: {
        'attack': 0.45,
        'decay': 0.60,
        'sustain': 0.82,
        'release': 1.40,
      },
    ),
    ModularModulePreset(
      id: 'sat_warm_tape',
      moduleType: 'saturator',
      name: 'Warm Console Tape',
      category: 'Color',
      parameters: {'drive': 2.2, 'mix': 0.55},
    ),
    ModularModulePreset(
      id: 'chorus_juno_pad',
      moduleType: 'chorus_flanger',
      name: 'Juno Stereo Chorus',
      category: 'Modulation',
      parameters: {'rateHz': 0.45, 'depth': 0.65, 'feedback': 0.15, 'mix': 0.5},
    ),
  ];

  static List<ModularModulePreset> presetsForModule(String moduleType) {
    final normalized = moduleType.trim().toLowerCase();
    return allPresets
        .where((p) => p.moduleType == normalized)
        .toList(growable: false);
  }
}
