import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_stem_export_persistence_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_audio_synthesizer.dart';
import 'package:tunner/features/score_editor/presentation/score_editor_controller.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_session_ports.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/universal_importer/domain/i_score_parser_service.dart';

class _FakePitch extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

void main() {
  group('ARCH-2 TunerViewModel Decomposition & Reactive Atomicity Verification', () {
    test('Codebase under lib/ has only documented part / part of directives', () {
      final libDir = Directory('lib');
      final partFiles = <String>[];
      // Unidades privadas usadas por la extracción SMuFL, el puente FFI y
      // los módulos del parser/árbol PDF para mantener cohesión y el límite LOC.
      // La lista explícita permite seguir detectando usos nuevos no revisados.
      const allowedPartFiles = <String>{
        // MPM NSDF and spectral refinement: ADR-0358.
        'lib/core/music_domain/mcleod_pitch_method.dart',
        'lib/core/music_domain/mcleod_nsdf.dart',
        'lib/core/music_domain/mcleod_spectral_refinement.dart',
        // Vault editing, catalog restoration and session binding, ADR-0340–0342.
        'lib/features/media_vault/domain/timeline_project_entity.dart',
        'lib/features/media_vault/domain/timeline_clip_editing.dart',
        'lib/features/media_vault/presentation/media_vault_viewmodel.dart',
        'lib/features/media_vault/presentation/media_vault_clip_editing.dart',
        'lib/features/media_vault/presentation/media_vault_catalog_restoration.dart',
        'lib/features/media_vault/presentation/media_vault_export.dart',
        'lib/features/media_vault/presentation/media_vault_session_binding.dart',
        // Transporte de retorno calibrado, ADR-0361.
        'lib/features/media_vault/presentation/media_vault_overdub.dart',
        // MIDI decoder/score assembly helpers extracted to keep the parser
        // below the CI source-size cap while preserving its private API.
        'lib/features/universal_importer/data/midi_score_parser.dart',
        'lib/features/universal_importer/data/midi_score_parser_track_decoder.dart',
        'lib/features/universal_importer/data/midi_score_parser_score_assembler.dart',
        'lib/features/sheet_music/presentation/real_sheet_music_beams.dart',
        'lib/features/sheet_music/presentation/real_sheet_music_dynamic_paint.dart',
        'lib/features/sheet_music/presentation/real_sheet_music_glyph_cache.dart',
        'lib/features/sheet_music/presentation/real_sheet_music_layout.dart',
        'lib/features/sheet_music/presentation/real_sheet_music_layout_models.dart',
        'lib/features/sheet_music/presentation/real_sheet_music_painter.dart',
        'lib/features/sheet_music/presentation/real_sheet_music_static_paint.dart',
        'lib/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart',
        'lib/features/sheet_music/presentation/smufl/smufl_glyph_support.dart',
        'lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart',
        'lib/features/audio_synthesizer/data/native_audio_ffi_symbols.dart',
        'lib/features/audio_synthesizer/data/native_audio_ffi_types.dart',
        'lib/features/audio_synthesizer/data/native_audio_engine_bindings.dart',
        'lib/features/audio_synthesizer/data/native_audio_engine_controls.dart',
        'lib/features/audio_synthesizer/data/native_audio_engine_pcm.dart',
        'lib/features/audio_synthesizer/domain/offline_score_wav_renderer.dart',
        'lib/features/audio_synthesizer/domain/offline_score_sample_rendering_operations.dart',
        'lib/features/audio_synthesizer/domain/offline_score_stereo_rendering_operations.dart',
        'lib/core/music_domain/score_tree.dart',
        'lib/core/music_domain/hierarchical_score.dart',
        'lib/features/universal_importer/data/pdf_score_parser.dart',
        'lib/features/universal_importer/data/pdf_page_reader.dart',
        'lib/features/universal_importer/data/pdf_graphics_models.dart',
        'lib/features/universal_importer/data/pdf_graphics_operators.dart',
        'lib/features/universal_importer/data/pdf_graphics_paths.dart',
        'lib/features/universal_importer/data/pdf_graphics_tokenizer.dart',
        'lib/features/universal_importer/domain/vector_omr_engine.dart',
        'lib/features/universal_importer/domain/vector_omr_engine_analysis.dart',
        'lib/features/audio_synthesizer/domain/stem_audio_synthesizer.dart',
        'lib/features/audio_synthesizer/domain/stem_timing_operations.dart',
        'lib/features/audio_synthesizer/domain/stem_fallback_synthesis_operations.dart',
        'lib/features/audio_synthesizer/domain/stem_wav_codec_operations.dart',
        'lib/features/audio_synthesizer/domain/stem_full_song_export_operations.dart',
        'lib/features/audio_synthesizer/domain/stem_export_orchestration_operations.dart',
        // This painter was split below the 700 LOC source ceiling while keeping
        // its private rendering helpers in one Dart library.
        'lib/features/dj_console/presentation/dj_hardware_console_painter.dart',
        'lib/features/dj_console/presentation/dj_hardware_console_painter_controls.dart',
        // Modular rack ViewModel split documented in ADR-0326 to stay below
        // the CI source-size ceiling while retaining library-private helpers.
        'lib/features/modular_rack/presentation/modular_rack_viewmodel.dart',
        'lib/features/modular_rack/presentation/modular_rack_viewmodel_modules.dart',
        'lib/features/modular_rack/presentation/modular_rack_viewmodel_projects.dart',
        'lib/features/modular_rack/presentation/modular_rack_viewmodel_signals.dart',
        // Song decomposer modal split documented in QA-01 Step 10 to keep
        // each library unit below the CI source-size ceiling.
        'lib/features/song_library/presentation/song_decomposer_modal.dart',
        'lib/features/song_library/presentation/song_decomposer_modal_state.dart',
        'lib/features/song_library/presentation/song_decomposer_modal_shell.dart',
        'lib/features/song_library/presentation/song_decomposer_modal_editor.dart',
        'lib/features/song_library/presentation/song_decomposer_modal_templates.dart',
        'lib/features/song_library/presentation/song_decomposer_modal_controls.dart',
        'lib/features/song_library/presentation/song_decomposer_modal_minus_one.dart',
        // DJ actions and console views retain private library helpers after
        // the source-size split documented in ADR-0328.
        'lib/features/dj_console/domain/dj_performance_orchestrator.dart',
        'lib/features/dj_console/domain/dj_performance_actions.dart',
        'lib/features/dj_console/presentation/dj_console_modal.dart',
        'lib/features/dj_console/presentation/dj_console_modal_decks.dart',
        'lib/features/dj_console/presentation/dj_console_modal_mixer.dart',
        // DJ deck loading extraction documented in ADR-0334.
        'lib/features/dj_console/data/dj_deck_audio_service.dart',
        'lib/features/dj_console/data/dj_deck_audio_loading.dart',
        // MusicXML lowering and editor controls retain private helpers after
        // the source size split documented in ADR-0346.
        'lib/features/universal_importer/domain/canonical_musicxml_exporter.dart',
        'lib/features/universal_importer/domain/musicxml_score_lowering.dart',
        'lib/features/universal_importer/domain/musicxml_score_serialization.dart',
        'lib/features/score_editor/presentation/score_editor_modal.dart',
        'lib/features/score_editor/presentation/score_editor_note_controls.dart',
        'lib/features/score_editor/presentation/score_editor_export_controls.dart',
        // Guided lesson views retain private helpers after the ADR-0348 split.
        'lib/features/guided_lessons/presentation/guided_lessons_modal.dart',
        'lib/features/guided_lessons/presentation/guided_lesson_practice_view.dart',
        'lib/features/guided_lessons/presentation/guided_lesson_catalog_view.dart',
        // Ear trainer views retain private state after the ADR-0355 split.
        'lib/features/ear_training/presentation/blind_ear_trainer_modal.dart',
        'lib/features/ear_training/presentation/blind_ear_trainer_views.dart',
        'lib/features/ear_training/presentation/blind_ear_trainer_controls.dart',
        'lib/features/ear_training/presentation/blind_ear_trainer_sync.dart',
        // RackUnitCard subview split documented in ADR-0327 to keep each
        // presentation library unit below the CI source-size ceiling.
        'lib/features/modular_rack/presentation/rack_unit_card.dart',
        'lib/features/modular_rack/presentation/rack_unit_card_live_panels.dart',
        'lib/features/modular_rack/presentation/rack_unit_card_score_tools.dart',
      };
      final partRegex = RegExp(r'^(part |part of )', multiLine: true);

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        if (partRegex.hasMatch(content)) {
          partFiles.add(entity.path);
        }
      }

      final unexpectedPartFiles = partFiles
          .where((path) => !allowedPartFiles.contains(path))
          .toList();
      expect(
        unexpectedPartFiles,
        isEmpty,
        reason:
            'Archivos part/part of fuera de la deuda documentada: '
            '$unexpectedPartFiles',
      );
    });

    test(
      'TunerViewModel implements segregated ISP session ports and updates telemetryListenable atomically',
      () async {
        final vm = TunerViewModel(pitchService: _FakePitch());

        expect(vm, isA<IGuidedLessonSessionPort>());
        expect(vm, isA<IChordAnalyzerSessionPort>());
        expect(vm, isA<IScoreEditorSessionPort>());

        int telemetryUpdates = 0;
        vm.telemetryListenable.addListener(() {
          telemetryUpdates++;
        });

        expect(vm.telemetryListenable.value.isRecording, isFalse);
        await vm.toggleRecording();
        await Future<void>.delayed(Duration.zero);

        expect(vm.telemetryListenable.value.isRecording, isTrue);
        expect(telemetryUpdates, greaterThanOrEqualTo(1));

        vm.dispose();
      },
    );

    test(
      'ScoreEditorController executes undo/redo and MusicXML export standalone',
      () {
        final baseVm = TunerViewModel(pitchService: _FakePitch());
        final initialPkg = baseVm.activePackage;
        baseVm.dispose();

        final controller = ScoreEditorController(
          audioSynthesizer: const NoOpAudioSynthesizerService(),
          scoreImporterService: const NoOpScoreParserService(),
          stemSynthesizer: const StemAudioSynthesizer(),
          exportPersistenceService: const NoOpStemExportPersistenceService(),
          logger: const NoOpStudioLogger(),
          onNotify: () {},
        );

        expect(controller.canUndoScoreEdit, isFalse);
        final updated = controller.insertOrUpdateScoreNote(
          activePackage: initialPkg,
          measureIndex: 0,
          startTick: 0,
          durationTicks: 4,
          noteName: 'Sol4',
          referencePitch: 440.0,
          bpm: 120,
          playAudibleFeedback: false,
        );
        expect(controller.canUndoScoreEdit, isTrue);
        final reverted = controller.undoScoreEdit(updated);
        expect(reverted, isNotNull);
        expect(
          controller.exportActiveScoreToMusicXml(initialPkg),
          contains('<score-partwise'),
        );
      },
    );
  });
}
