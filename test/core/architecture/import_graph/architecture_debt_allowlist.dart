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

  // ARCH-04: Direct presentation/ -> infrastructure/ dependencies (23 edges).
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/panels/hardware_endpoints_panel.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Panel depends on concrete matrix service instead of domain port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/panels/master_clock_panel.dart->core/audio/infrastructure/studio_master_clock_service.dart',
    auditId: 'ARCH-04',
    note: 'Panel depends on concrete clock service instead of domain port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/panels/master_strip_panel.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Panel depends on concrete matrix service instead of domain port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/panels/mastering_chain_panel.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Panel depends on concrete matrix service instead of domain port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/panels/matrix_routing_panel.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Panel depends on concrete matrix service instead of domain port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/studio_master_hardware_console_widget.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Console widget depends on concrete matrix service.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/studio_master_hardware_console_widget.dart->core/audio/infrastructure/studio_master_clock_service.dart',
    auditId: 'ARCH-04',
    note: 'Console widget depends on concrete clock service.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/studio_master_meter_mini_pill_widget.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'Widget imports concrete StudioDebugLogger instead of IStudioLogger.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:core/audio/presentation/studio_master_meter_mini_pill_widget.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Widget imports concrete matrix service instead of domain port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/dj_console/presentation/dj_console_view_model.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'ViewModel imports concrete StudioDebugLogger instead of port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/dj_console/presentation/dj_track_loader_modal.dart->core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart',
    auditId: 'ARCH-04',
    note: 'Modal imports concrete FFmpeg transcoder instead of port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/dj_console/presentation/dj_track_loader_modal.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'Modal imports concrete StudioDebugLogger instead of port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/media_vault/presentation/media_vault_viewmodel.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'ViewModel imports concrete StudioDebugLogger instead of port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/modular_rack/presentation/multitask_master_console_widget.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'Widget imports concrete StudioDebugLogger instead of port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/modular_rack/presentation/rack_unit_card.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'Widget imports concrete StudioDebugLogger instead of port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/navigation/presentation/main_app_shell.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'Shell imports concrete StudioDebugLogger instead of port.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/navigation/presentation/main_app_shell.dart->core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart',
    auditId: 'ARCH-04',
    note: 'Shell instantiates concrete transcoder fallback.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/navigation/presentation/main_app_shell.dart->core/audio/infrastructure/studio_master_clock_service.dart',
    auditId: 'ARCH-04',
    note: 'Shell instantiates concrete master clock fallback.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/navigation/presentation/main_app_shell.dart->core/audio/infrastructure/studio_audio_device_matrix_service.dart',
    auditId: 'ARCH-04',
    note: 'Shell instantiates concrete device matrix fallback.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/navigation/presentation/main_app_shell.dart->core/audio/infrastructure/studio_audio_engine.dart',
    auditId: 'ARCH-04',
    note: 'Shell instantiates concrete audio engine fallback.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/navigation/presentation/main_app_shell.dart->core/audio/infrastructure/studio_audio_hardware_persistence_service.dart',
    auditId: 'ARCH-04',
    note: 'Shell instantiates concrete hardware persistence fallback.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/navigation/presentation/main_app_shell.dart->core/audio/infrastructure/studio_audio_input_engine.dart',
    auditId: 'ARCH-04',
    note: 'Shell instantiates concrete audio input engine fallback.',
  ),
  ArchitectureDebtEntry(
    key:
        'presentationBoundary:features/universal_importer/presentation/score_import_tab_view.dart->core/logging/infrastructure/studio_debug_logger.dart',
    auditId: 'ARCH-04',
    note: 'View imports concrete StudioDebugLogger instead of port.',
  ),
];

/// Known file-level SCC cycles (`ARCH-02`).
const List<ArchitectureDebtEntry> kAllowlistedFileSccs = [
  ArchitectureDebtEntry(
    key:
        'features/ear_training/domain/blind_ear_trainer_engine.dart <-> features/ear_training/domain/i_ear_trainer_engine.dart',
    auditId: 'ARCH-02',
    note: 'Interface and concrete engine mutually import each other.',
  ),
  ArchitectureDebtEntry(
    key:
        'features/exercise_generator/domain/algorithmic_exercise_generator.dart <-> features/exercise_generator/domain/i_exercise_generator.dart',
    auditId: 'ARCH-02',
    note: 'Interface and concrete generator mutually import each other.',
  ),
  ArchitectureDebtEntry(
    key:
        'features/pedagogy_profiles/domain/adaptive_scaffolding_engine.dart <-> features/pedagogy_profiles/domain/i_adaptive_scaffolding_engine.dart',
    auditId: 'ARCH-02',
    note: 'Interface and concrete engine mutually import each other.',
  ),
  ArchitectureDebtEntry(
    key: 'mcp/protocol/mcp_primitives.dart <-> mcp/protocol/mcp_registry.dart',
    auditId: 'ARCH-02',
    note: 'MCP primitives and registry mutually depend on each other.',
  ),
];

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
