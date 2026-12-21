import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_draggable_card.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../practice_recorder/domain/practice_recording_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import '../../tuner_viewmodel.dart';
import '../domain/alexandria_library_catalog.dart';
import '../domain/ensemble_decomposition_entities.dart';
import '../domain/score_notation_serializer.dart';
import '../domain/song_decomposer_service.dart';
import '../../universal_importer/presentation/score_import_tab_view.dart';
import 'alexandria_song_catalog_list.dart';

part 'song_decomposer_modal_state.dart';
part 'song_decomposer_modal_shell.dart';
part 'song_decomposer_modal_editor.dart';
part 'song_decomposer_modal_templates.dart';
part 'song_decomposer_modal_controls.dart';
part 'song_decomposer_modal_minus_one.dart';

/// Modal interactivo de estudio para la creación, importación y descomposición pedagógica
/// de canciones en pistas aisladas (stems).
class SongDecomposerModal extends StatefulWidget {
  final TunerViewModel viewModel;

  const SongDecomposerModal({super.key, required this.viewModel});

  static void show(BuildContext context, TunerViewModel viewModel) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: viewModel.currentPalette.cardBackground,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => SongDecomposerModal(viewModel: viewModel),
      ),
    );
  }

  @override
  State<SongDecomposerModal> createState() => _SongDecomposerModalState();
}

class _SongDecomposerModalState extends _SongDecomposerStateBase
    with
        _SongDecomposerControls,
        _SongDecomposerTemplates,
        _SongDecomposerMinusOne,
        _SongDecomposerEditor,
        _SongDecomposerShell {}
