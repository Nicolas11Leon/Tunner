/// Documented architectural debt allowlist for Tunner (`ARCH-07`).
///
/// Each entry tracks an existing violation or Strongly Connected Component (SCC)
/// identified during Audit v2 (`DOC-AUDIT-2026-002`) with its tracking ID.
/// New violations or cycles not listed here must fail the architecture suite.
class ArchitectureDebtEntry {
  const ArchitectureDebtEntry({
    required this.key,
    required this.auditId,
    required this.note,
  });

  final String key;
  final String auditId;
  final String note;
}

/// Known boundary violations (`ARCH-04`, `ARCH-09`) pending remediation.
const List<ArchitectureDebtEntry> kAllowlistedBoundaryViolations = [
  // Existing core/patchbay/native-engine boundary debt tracked by ARCH-01/04.
  ArchitectureDebtEntry(
    key:
        'domainPurity:core/channels/domain/studio_patchbay_routing_service.dart->features/audio_synthesizer/data/native_audio_engine_ffi.dart',
    auditId: 'ARCH-04',
    note: 'Patchbay domain still references the native audio adapter.',
  ),
  ArchitectureDebtEntry(
    key:
        'domainPurity:core/channels/domain/studio_patchbay_routing_service.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Patchbay domain still references the audio matrix implementation.',
  ),
  ArchitectureDebtEntry(
    key:
        'coreIsolation:core/audio/infrastructure/studio_audio_device_matrix_service.dart->features/audio_synthesizer/data/native_audio_engine_ffi.dart',
    auditId: 'ARCH-01',
    note: 'Audio matrix still imports the feature-owned native engine adapter.',
  ),
  ArchitectureDebtEntry(
    key:
        'coreIsolation:core/audio/infrastructure/studio_audio_device_matrix_service.dart->features/audio_synthesizer/data/native_studio_audio_engine.dart',
    auditId: 'ARCH-01',
    note: 'Audio matrix still imports the feature-owned engine wrapper.',
  ),
  ArchitectureDebtEntry(
    key:
        'coreIsolation:core/audio/infrastructure/studio_master_clock_service.dart->features/audio_synthesizer/data/native_sequencer_ffi.dart',
    auditId: 'ARCH-02',
    note:
        'Master clock still imports the feature-owned native sequencer adapter.',
  ),
  ArchitectureDebtEntry(
    key:
        'coreIsolation:core/channels/domain/studio_patchbay_routing_service.dart->features/audio_synthesizer/data/native_audio_engine_ffi.dart',
    auditId: 'ARCH-04',
    note:
        'Patchbay domain still imports the feature-owned native engine adapter.',
  ),
  // ARCH-09: dart:isolate inside domain/ layer (4 files).
  ArchitectureDebtEntry(
    key:
        'domainPurity:features/acoustic_lab/domain/harmonic_series_analyzer.dart->dart:isolate',
    auditId: 'ARCH-09',
    note: 'Isolate orchestration inside domain analyzer; move to data/.',
  ),
  ArchitectureDebtEntry(
    key:
        'domainPurity:features/dj_console/domain/bpm_beat_tracker_engine.dart->dart:isolate',
    auditId: 'ARCH-09',
    note: 'Isolate orchestration inside domain beat tracker; move to data/.',
  ),
  ArchitectureDebtEntry(
    key:
        'domainPurity:features/song_library/domain/song_decomposer_service.dart->dart:isolate',
    auditId: 'ARCH-09',
    note: 'Isolate orchestration inside domain decomposer; move to data/.',
  ),
  ArchitectureDebtEntry(
    key:
        'domainPurity:features/vocal_autotune/domain/vocal_autotune_processor.dart->dart:isolate',
    auditId: 'ARCH-09',
    note: 'Isolate orchestration inside domain processor; move to data/.',
  ),
];

/// Known file-level SCC cycles (`ARCH-02`).
/// All file-level SCCs resolved in A2-US-8.1 (#374).
const List<ArchitectureDebtEntry> kAllowlistedFileSccs = [];

/// Known feature-level SCC cycles (`ARCH-02`).
const List<ArchitectureDebtEntry> kAllowlistedFeatureSccs = [
  ArchitectureDebtEntry(
    key:
        'features/acoustic_lab <-> features/audio_synthesizer <-> features/chord_analyzer <-> features/customization <-> features/dj_console <-> features/drone <-> features/ear_training <-> features/exercise_generator <-> features/guided_lessons <-> features/instrument <-> features/media_vault <-> features/metronome <-> features/modular_rack <-> features/navigation <-> features/pedagogy_profiles <-> features/pedagogy_report <-> features/persistence <-> features/practice_evaluator <-> features/practice_recorder <-> features/project_format <-> features/score_editor <-> features/sheet_music <-> features/song_library <-> features/transcription <-> features/tuner <-> features/universal_importer <-> features/vocal_autotune <-> features/workspaces',
    auditId: 'ARCH-02',
    note:
        '28-feature cyclic dependency cluster across tuner/navigation/domain.',
  ),
];

/// Known module-level SCC cycles (`ARCH-02`, `ARCH-03`).
const List<ArchitectureDebtEntry> kAllowlistedModuleSccs = [
  ArchitectureDebtEntry(
    key:
        'app <-> core/audio <-> core/channels <-> core/dsl <-> core/music_domain <-> core/terminal <-> features/acoustic_lab <-> features/audio_synthesizer <-> features/chord_analyzer <-> features/customization <-> features/dj_console <-> features/drone <-> features/ear_training <-> features/exercise_generator <-> features/guided_lessons <-> features/instrument <-> features/media_vault <-> features/metronome <-> features/modular_rack <-> features/navigation <-> features/pedagogy_profiles <-> features/pedagogy_report <-> features/persistence <-> features/practice_evaluator <-> features/practice_recorder <-> features/project_format <-> features/score_editor <-> features/sheet_music <-> features/song_library <-> features/transcription <-> features/tuner <-> features/universal_importer <-> features/vocal_autotune <-> features/workspaces',
    auditId: 'ARCH-01',
    note:
        '34-module SCC remains in the current architecture baseline and is tracked for staged remediation.',
  ),
  ArchitectureDebtEntry(
    key:
        'app <-> features/acoustic_lab <-> features/audio_synthesizer <-> features/chord_analyzer <-> features/customization <-> features/dj_console <-> features/drone <-> features/ear_training <-> features/exercise_generator <-> features/guided_lessons <-> features/instrument <-> features/media_vault <-> features/metronome <-> features/modular_rack <-> features/navigation <-> features/pedagogy_profiles <-> features/pedagogy_report <-> features/persistence <-> features/practice_evaluator <-> features/practice_recorder <-> features/project_format <-> features/score_editor <-> features/sheet_music <-> features/song_library <-> features/transcription <-> features/tuner <-> features/universal_importer <-> features/vocal_autotune <-> features/workspaces',
    auditId: 'ARCH-02',
    note:
        '29-module cyclic cluster coupling app root and features (ARCH-02, ARCH-03).',
  ),
];

final Set<String> kAllowlistedBoundaryViolationKeys = {
  for (final entry in kAllowlistedBoundaryViolations) entry.key,
};

final Set<String> kAllowlistedFileSccKeys = {
  for (final entry in kAllowlistedFileSccs) entry.key,
};

final Set<String> kAllowlistedFeatureSccKeys = {
  for (final entry in kAllowlistedFeatureSccs) entry.key,
};

final Set<String> kAllowlistedModuleSccKeys = {
  for (final entry in kAllowlistedModuleSccs) entry.key,
};
