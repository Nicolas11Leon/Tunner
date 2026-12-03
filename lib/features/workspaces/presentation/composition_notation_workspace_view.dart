import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../tuner_viewmodel.dart';
import '../../sheet_music/presentation/smufl/bravura_font_loader.dart';
import 'controllers/composition_workspace_controller.dart';
import 'widgets/composition_workspace_body.dart';

export 'controllers/composition_workspace_controller.dart'
    show ScoreCanvasEditMode, ScoreWorkflowTaskMode;

/// Vista especializada para el Modo 2: Composición & Partituras.
/// Soporta edición directa en el lienzo SMuFL (clic y arrastre vertical para colocar/mover notas,
/// clic derecho o modo borrador para eliminar, barra de figuras, alteraciones y gestión multi-compás).
class CompositionNotationWorkspaceView extends StatefulWidget {
  final TunerViewModel viewModel;
  final TunnerThemePalette palette;
  final VoidCallback onOpenLibraryModal;
  final VoidCallback onOpenMixerModal;

  const CompositionNotationWorkspaceView({
    super.key,
    required this.viewModel,
    required this.palette,
    required this.onOpenLibraryModal,
    required this.onOpenMixerModal,
  });

  @override
  State<CompositionNotationWorkspaceView> createState() =>
      _CompositionNotationWorkspaceViewState();
}

class _CompositionNotationWorkspaceViewState
    extends State<CompositionNotationWorkspaceView> {
  late final CompositionWorkspaceController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = CompositionWorkspaceController(
      viewModel: widget.viewModel,
      palette: widget.palette,
      onOpenLibraryModal: widget.onOpenLibraryModal,
      onOpenMixerModal: widget.onOpenMixerModal,
      updateState: _updateState,
    );
    unawaited(
      BravuraFontLoader.ensureLoaded()
          .then((_) {
            if (mounted) {
              setState(() {});
            }
          })
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    _ctrl.doricoPopoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CompositionWorkspaceBody(_ctrl).buildWorkspaceBody(context);

  void _updateState(VoidCallback fn) {
    if (mounted) {
      setState(fn);
    }
  }
}
