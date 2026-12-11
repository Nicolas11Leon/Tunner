import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import '../../tuner_viewmodel.dart';
import '../domain/measure_rhythm_validation.dart';
import '../../universal_importer/domain/canonical_pitch_notation_codec.dart';

/// Modal de edición interactiva de partituras SMuFL y exportación canónica MusicXML/MIDI.
class ScoreEditorModal extends StatefulWidget {
  const ScoreEditorModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ScoreEditorModal(),
    );
  }

  @override
  State<ScoreEditorModal> createState() => _ScoreEditorModalState();
}

class _ScoreEditorModalState extends State<ScoreEditorModal> {
  int _selectedMeasureIndex = 0;
  int _selectedStartTick = 0;
  int _selectedDurationTicks = 4; // Negra por defecto
  String _selectedBaseNote = "Do";
  String _selectedAccidental = ""; // "", "#", "b"
  int _selectedOctave = 4;
  bool _isRestMode = false;
  bool _isChordMode = false;
  final List<String> _chordNotes = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = context.read<TunerViewModel>();
      setState(() {
        final totalMeasures = vm.activePackage.totalMeasures;
        _selectedMeasureIndex = totalMeasures > 0
            ? vm.currentMeasureIndex.clamp(0, totalMeasures - 1)
            : 0;
        final selectedIndex = vm.selectedScoreNoteIndex;
        if (selectedIndex != null &&
            selectedIndex >= 0 &&
            selectedIndex < vm.currentMeasureNotes.length) {
          final note = vm.currentMeasureNotes[selectedIndex];
          _selectedStartTick = note.startTick;
          _selectedDurationTicks = note.durationTicks;
          if (note.isRest || note.noteName == "--") {
            _isRestMode = true;
          } else {
            _isRestMode = false;
            final parsed = CanonicalPitchNotationCodec.parse(note.noteName);
            if (parsed != null) {
              _selectedBaseNote = parsed.solfegeBase;
              _selectedAccidental = parsed.alter > 0
                  ? '#'
                  : (parsed.alter < 0 ? 'b' : '');
              _selectedOctave = parsed.octave.clamp(0, 8);
            }
          }
        }
      });
    });
  }

  String get _currentFormattedNoteName {
    if (_isRestMode) return "--";
    return "$_selectedBaseNote$_selectedAccidental$_selectedOctave";
  }

  void _insertCurrentNote(
    TunerViewModel vm,
    int safeMeasureIndex,
    int totalTicks,
  ) {
    if (_isChordMode && !_isRestMode) {
      final notesToInsert = _chordNotes.isNotEmpty
          ? List<String>.from(_chordNotes)
          : <String>[_currentFormattedNoteName];
      vm.insertScoreChordNotes(
        measureIndex: safeMeasureIndex,
        startTick: _selectedStartTick,
        durationTicks: _selectedDurationTicks,
        noteNames: notesToInsert,
      );
      setState(() {
        _selectedStartTick = (_selectedStartTick + _selectedDurationTicks)
            .clamp(0, math.max(0, totalTicks - 1));
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Acorde (${notesToInsert.join(', ')}) insertado en compás ${safeMeasureIndex + 1}",
          ),
          duration: const Duration(milliseconds: 1000),
        ),
      );
      return;
    }

    vm.insertOrUpdateScoreNote(
      measureIndex: safeMeasureIndex,
      startTick: _selectedStartTick,
      durationTicks: _selectedDurationTicks,
      noteName: _currentFormattedNoteName,
    );
    setState(() {
      _selectedStartTick = (_selectedStartTick + _selectedDurationTicks).clamp(
        0,
        math.max(0, totalTicks - 1),
      );
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Nota $_currentFormattedNoteName insertada en compás ${safeMeasureIndex + 1}",
        ),
        duration: const Duration(milliseconds: 1000),
      ),
    );
  }

  Future<void> _exportScoreToFile({
    required TunerViewModel vm,
    required String extension,
    required Uint8List bytes,
    required String Function(String savedPath) buildMessage,
    String? clipboardText,
  }) async {
    if (clipboardText != null) {
      unawaited(Clipboard.setData(ClipboardData(text: clipboardText)));
    }
    final fileName =
        'tunner_score_${DateTime.now().millisecondsSinceEpoch}.$extension';
    String savedPath = '';
    Object? exportError;
    try {
      savedPath = await vm.platformFileGateway.saveExportedBytes(
        fileName,
        bytes,
      );
    } catch (e) {
      exportError = e;
    }
    if (!mounted) return;
    final message = exportError != null
        ? (clipboardText != null
              ? "${buildMessage('')} (error al guardar en disco: $exportError)"
              : "Error al guardar archivo .$extension en disco: $exportError")
        : buildMessage(savedPath);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<StudioDropExecutionResult> _onScoreEditorDrop(
    TunerViewModel vm,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier, {
    bool forceAppend = false,
  }) async {
    final result = await vm.handleNotationDrop(
      payload,
      action,
      modifier,
      forceAppend: forceAppend,
    );
    if (mounted) {
      final updatedMeasures = vm.activePackage.totalMeasures;
      if (updatedMeasures > 0) {
        setState(() {
          _selectedMeasureIndex = forceAppend
              ? (updatedMeasures - 1)
              : vm.currentMeasureIndex.clamp(0, updatedMeasures - 1);
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<TunerViewModel>();
    final tokens = StudioThemeScope.tokensOf(context);
    final palette = context.select((TunerViewModel v) => v.currentPalette);
    final totalMeasures = context.select(
      (TunerViewModel v) => v.activePackage.totalMeasures,
    );
    final packageTitle = context.select(
      (TunerViewModel v) => v.activePackage.title,
    );
    final canUndo = context.select((TunerViewModel v) => v.canUndoScoreEdit);
    final canRedo = context.select((TunerViewModel v) => v.canRedoScoreEdit);
    if (totalMeasures <= 0) {
      return StudioDropZoneOverlay(
        key: const Key('score_editor_drop_zone'),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        descriptor: StudioDropTargetDescriptor(
          targetId: 'score_editor_canvas',
          zone: StudioDropTargetZone.scoreEditor,
          label: 'Editor de Partituras',
          acceptedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.audioFile,
          },
        ),
        onDrop: (payload, action, modifier) =>
            _onScoreEditorDrop(vm, payload, action, modifier),
        child: Container(
          key: const Key('score_editor_empty_measures_state'),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            color: palette.scaffoldBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: palette.staffLinesColor.withValues(alpha: 0.3),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Partitura sin compases',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Agrega un compas inicial para comenzar a editar notas en esta partitura.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.textMutedColor, fontSize: 13),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  key: const Key('score_editor_add_first_measure_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primaryAccent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () {
                    vm.addScoreMeasure();
                    setState(() => _selectedMeasureIndex = 0);
                  },
                  icon: const StudioIcon(
                    StudioIconId.uiAddRemove,
                    tintCustomAsset: true,
                  ),
                  label: const Text('Anadir primer compas'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final safeMeasureIndex = _selectedMeasureIndex.clamp(0, totalMeasures - 1);
    final activeMeasure = context.select(
      (TunerViewModel v) => v.activePackage.score.measures[safeMeasureIndex],
    );
    final rhythm = MeasureRhythmValidation.inspect(activeMeasure);
    final totalTicks = math.max(1, activeMeasure.timeSignature.totalTicks);

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;

        if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          setState(() {
            _selectedStartTick = (_selectedStartTick + 1).clamp(
              0,
              math.max(0, totalTicks - 1),
            );
          });
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          setState(() {
            _selectedStartTick = (_selectedStartTick - 1).clamp(
              0,
              math.max(0, totalTicks - 1),
            );
          });
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          setState(() {
            _selectedOctave = (_selectedOctave + 1).clamp(0, 8);
          });
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          setState(() {
            _selectedOctave = (_selectedOctave - 1).clamp(0, 8);
          });
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter) {
          _insertCurrentNote(vm, safeMeasureIndex, totalTicks);
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        height: MediaQuery.of(context).size.height * 0.72,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: palette.scaffoldBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(
            color: palette.staffLinesColor.withValues(alpha: 0.3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Handle superior
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: palette.textMutedColor.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Encabezado
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: palette.primaryAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: StudioIcon(
                      StudioIconId.moduleScoreEditor,
                      color: palette.primaryAccent,
                      size: 24,
                      tintCustomAsset: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "ESTUDIO DE EDICIÓN SMuFL",
                          style: TextStyle(
                            color: palette.textColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          "$packageTitle (${activeMeasure.timeSignature})",
                          style: TextStyle(
                            color: palette.textMutedColor,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  // Botones Deshacer y Rehacer
                  IconButton(
                    icon: StudioIcon(
                      StudioIconId.transportRewind,
                      color: canUndo
                          ? palette.primaryAccent
                          : palette.textMutedColor.withValues(alpha: 0.3),
                      tintCustomAsset: true,
                    ),
                    tooltip: "Deshacer (Undo)",
                    onPressed: canUndo ? () => vm.undoScoreEdit() : null,
                  ),
                  IconButton(
                    icon: StudioIcon(
                      StudioIconId.transportForward,
                      color: canRedo
                          ? palette.secondaryAccent
                          : palette.textMutedColor.withValues(alpha: 0.3),
                      tintCustomAsset: true,
                    ),
                    tooltip: "Rehacer (Redo)",
                    onPressed: canRedo ? () => vm.redoScoreEdit() : null,
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Zona dedicada para anexar compases al final de la partitura activa (DND-US-5.1)
              StudioDropZoneOverlay(
                key: const Key('score_editor_append_drop_zone'),
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                descriptor: StudioDropTargetDescriptor(
                  targetId: 'score_editor_append',
                  zone: StudioDropTargetZone.scoreEditorAppend,
                  label: 'Anexar compases al final',
                  acceptedKinds: const <StudioDragPayloadKind>{
                    StudioDragPayloadKind.scoreFile,
                    StudioDragPayloadKind.alexandriaSong,
                    StudioDragPayloadKind.audioFile,
                  },
                ),
                onDrop: (payload, action, modifier) => _onScoreEditorDrop(
                  vm,
                  payload,
                  action,
                  modifier,
                  forceAppend: true,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panelBackground,
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Row(
                    children: [
                      StudioIcon(
                        StudioIconId.uiAddRemove,
                        size: 14,
                        color: tokens.accentPrimary,
                        tintCustomAsset: true,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Suelta una partitura aquí para anexar compases al final (o usa Shift en el editor)',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 8),

              Expanded(
                child: StudioDropZoneOverlay(
                  key: const Key('score_editor_drop_zone'),
                  borderRadius: BorderRadius.circular(tokens.radiusMedium),
                  descriptor: StudioDropTargetDescriptor(
                    targetId: 'score_editor_canvas',
                    zone: StudioDropTargetZone.scoreEditor,
                    label: 'Editor de Partituras',
                    acceptedKinds: const <StudioDragPayloadKind>{
                      StudioDragPayloadKind.scoreFile,
                      StudioDragPayloadKind.alexandriaSong,
                      StudioDragPayloadKind.audioFile,
                    },
                  ),
                  onDrop: (payload, action, modifier) =>
                      _onScoreEditorDrop(vm, payload, action, modifier),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Selector de Compás
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: palette.cardBackground,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: palette.staffLinesColor.withValues(
                                alpha: 0.2,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                icon: const StudioIcon(
                                  StudioIconId.transportRewind,
                                  size: 16,
                                  tintCustomAsset: true,
                                ),
                                color: safeMeasureIndex > 0
                                    ? palette.primaryAccent
                                    : palette.textMutedColor.withValues(
                                        alpha: 0.3,
                                      ),
                                onPressed: safeMeasureIndex > 0
                                    ? () => setState(
                                        () => _selectedMeasureIndex =
                                            safeMeasureIndex - 1,
                                      )
                                    : null,
                              ),
                              Expanded(
                                child: Text(
                                  "Compás ${safeMeasureIndex + 1} de $totalMeasures",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.textColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const StudioIcon(
                                  StudioIconId.transportForward,
                                  size: 16,
                                  tintCustomAsset: true,
                                ),
                                color: safeMeasureIndex < totalMeasures - 1
                                    ? palette.primaryAccent
                                    : palette.textMutedColor.withValues(
                                        alpha: 0.3,
                                      ),
                                onPressed: safeMeasureIndex < totalMeasures - 1
                                    ? () => setState(
                                        () => _selectedMeasureIndex =
                                            safeMeasureIndex + 1,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              PopupMenuButton<String>(
                                icon: StudioIcon(
                                  StudioIconId.uiSettings,
                                  color: palette.textColor,
                                  size: 20,
                                  tintCustomAsset: true,
                                ),
                                onSelected: (val) {
                                  if (val == 'add') {
                                    vm.addScoreMeasure();
                                    setState(
                                      () =>
                                          _selectedMeasureIndex = totalMeasures,
                                    );
                                  } else if (val == 'remove') {
                                    vm.removeScoreMeasure(safeMeasureIndex);
                                    setState(
                                      () => _selectedMeasureIndex =
                                          (safeMeasureIndex - 1).clamp(
                                            0,
                                            totalMeasures,
                                          ),
                                    );
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'add',
                                    child: Text('Añadir Compás al Final'),
                                  ),
                                  if (totalMeasures > 1)
                                    const PopupMenuItem(
                                      value: 'remove',
                                      child: Text('Eliminar Compás Actual'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        if (!rhythm.isComplete) ...[
                          Text(
                            rhythm.hasInvalidEvents
                                ? 'Compás con eventos inválidos o solapados'
                                : 'Compás incompleto: ${rhythm.gaps.length} huecos',
                            key: const Key('measure_rhythm_warning'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                          if (!rhythm.hasInvalidEvents)
                            TextButton(
                              key: const Key('fill_measure_rests'),
                              onPressed: () =>
                                  vm.fillScoreMeasureRests(safeMeasureIndex),
                              child: const Text('Completar con silencios'),
                            ),
                          const SizedBox(height: 12),
                        ],

                        // 2. Paleta de Duraciones Rítmicas
                        Text(
                          "FIGURA RÍTMICA",
                          style: TextStyle(
                            color: palette.textMutedColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _durationChip(
                              label: "Redonda",
                              ticks: 16,
                              palette: palette,
                            ),
                            _durationChip(
                              label: "Blanca.",
                              tooltip: "Blanca con puntillo (12 ticks)",
                              ticks: 12,
                              palette: palette,
                            ),
                            _durationChip(
                              label: "Blanca",
                              ticks: 8,
                              palette: palette,
                            ),
                            _durationChip(
                              label: "Negra.",
                              tooltip: "Negra con puntillo (6 ticks)",
                              ticks: 6,
                              palette: palette,
                            ),
                            _durationChip(
                              label: "Negra",
                              ticks: 4,
                              palette: palette,
                            ),
                            _durationChip(
                              label: "Corchea.",
                              tooltip: "Corchea con puntillo (3 ticks)",
                              ticks: 3,
                              palette: palette,
                            ),
                            _durationChip(
                              label: "Corchea",
                              ticks: 2,
                              palette: palette,
                            ),
                            _durationChip(
                              label: "Semicorchea",
                              ticks: 1,
                              palette: palette,
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        // 3. Posición Temporal (Tick de Inicio)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "PULSO DE INICIO (TICK)",
                              style: TextStyle(
                                color: palette.textMutedColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                              ),
                            ),
                            Text(
                              "Tick $_selectedStartTick / $totalTicks",
                              style: TextStyle(
                                color: palette.primaryAccent,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        SliderTheme(
                          data: SliderThemeData(
                            activeTrackColor: palette.primaryAccent,
                            inactiveTrackColor: palette.staffLinesColor
                                .withValues(alpha: 0.3),
                            thumbColor: palette.primaryAccent,
                            trackHeight: 3,
                          ),
                          child: Slider(
                            value: _selectedStartTick
                                .clamp(0, math.max(0, totalTicks - 1))
                                .toDouble(),
                            min: 0,
                            max: math.max(0, totalTicks - 1).toDouble(),
                            divisions: math.max(1, totalTicks - 1),
                            onChanged: (val) => setState(
                              () => _selectedStartTick = val.round(),
                            ),
                          ),
                        ),

                        // 4. Selector de Nota, Alteración y Octava
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                "ALTURA Y TONO",
                                style: TextStyle(
                                  color: palette.textMutedColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.1,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FilterChip(
                                  key: const Key(
                                    'score_editor_chord_mode_toggle',
                                  ),
                                  label: const Text("Acorde"),
                                  selected: _isChordMode,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  selectedColor: palette.primaryAccent
                                      .withValues(alpha: 0.3),
                                  labelStyle: TextStyle(
                                    color: _isChordMode
                                        ? palette.primaryAccent
                                        : palette.textColor,
                                    fontWeight: _isChordMode
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    fontSize: 12,
                                  ),
                                  onSelected: (selected) => setState(() {
                                    _isChordMode = selected;
                                    if (_isChordMode) {
                                      _isRestMode = false;
                                    }
                                  }),
                                ),
                                const SizedBox(width: 4),
                                Checkbox(
                                  value: _isRestMode,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  activeColor: palette.secondaryAccent,
                                  onChanged: (val) => setState(() {
                                    _isRestMode = val ?? false;
                                    if (_isRestMode) _isChordMode = false;
                                  }),
                                ),
                                Text(
                                  "Silencio",
                                  style: TextStyle(
                                    color: palette.textColor,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),

                        if (!_isRestMode) ...[
                          // Teclado diatónico
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children:
                                ["Do", "Re", "Mi", "Fa", "Sol", "La", "Si"].map(
                                  (note) {
                                    final isSel = _selectedBaseNote == note;
                                    return ChoiceChip(
                                      label: Text(note),
                                      selected: isSel,
                                      selectedColor: palette.primaryAccent
                                          .withValues(alpha: 0.3),
                                      labelStyle: TextStyle(
                                        color: isSel
                                            ? palette.primaryAccent
                                            : palette.textColor,
                                        fontWeight: isSel
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                      onSelected: (_) => setState(
                                        () => _selectedBaseNote = note,
                                      ),
                                    );
                                  },
                                ).toList(),
                          ),
                          const SizedBox(height: 8),

                          // Alteraciones y Octava
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  children: [
                                    _accidentalChip(
                                      label: "♮ Natural",
                                      val: "",
                                      palette: palette,
                                    ),
                                    _accidentalChip(
                                      label: "♯ Sostenido",
                                      val: "#",
                                      palette: palette,
                                    ),
                                    _accidentalChip(
                                      label: "♭ Bemol",
                                      val: "b",
                                      palette: palette,
                                    ),
                                  ],
                                ),
                              ),
                              // Octava
                              Row(
                                children: [
                                  IconButton(
                                    key: const Key(
                                      'score_editor_octave_down_btn',
                                    ),
                                    icon: const StudioIcon(
                                      StudioIconId.uiAddRemove,
                                      size: 18,
                                      tintCustomAsset: true,
                                    ),
                                    color: palette.textColor,
                                    onPressed: _selectedOctave > 0
                                        ? () =>
                                              setState(() => _selectedOctave--)
                                        : null,
                                  ),
                                  Text(
                                    "Oct $_selectedOctave",
                                    style: TextStyle(
                                      color: palette.primaryAccent,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  IconButton(
                                    key: const Key(
                                      'score_editor_octave_up_btn',
                                    ),
                                    icon: const StudioIcon(
                                      StudioIconId.uiAddRemove,
                                      size: 18,
                                      tintCustomAsset: true,
                                    ),
                                    color: palette.textColor,
                                    onPressed: _selectedOctave < 8
                                        ? () =>
                                              setState(() => _selectedOctave++)
                                        : null,
                                  ),
                                ],
                              ),
                            ],
                          ),

                          if (_isChordMode) ...[
                            const SizedBox(height: 10),
                            Container(
                              key: const Key('score_editor_chord_panel'),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: palette.cardBackground,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: palette.secondaryAccent.withValues(
                                    alpha: 0.3,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          "ACORDE POLIFÓNICO (${_chordNotes.length} notas)",
                                          style: TextStyle(
                                            color: palette.textMutedColor,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                      ),
                                      TextButton.icon(
                                        key: const Key(
                                          'score_editor_add_chord_note_btn',
                                        ),
                                        onPressed: () {
                                          final note =
                                              _currentFormattedNoteName;
                                          if (!_chordNotes.contains(note)) {
                                            setState(
                                              () => _chordNotes.add(note),
                                            );
                                          }
                                        },
                                        icon: StudioIcon(
                                          StudioIconId.fileNew,
                                          size: 16,
                                          color: palette.primaryAccent,
                                          tintCustomAsset: true,
                                        ),
                                        label: Text(
                                          "Añadir $_currentFormattedNoteName",
                                          style: TextStyle(
                                            color: palette.primaryAccent,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      if (_chordNotes.isNotEmpty)
                                        TextButton(
                                          key: const Key(
                                            'score_editor_clear_chord_btn',
                                          ),
                                          onPressed: () => setState(
                                            () => _chordNotes.clear(),
                                          ),
                                          child: Text(
                                            "Limpiar",
                                            style: TextStyle(
                                              color: palette.errorPitchColor,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (_chordNotes.isEmpty)
                                    Text(
                                      "Selecciona notas y pulsa Añadir para construir el acorde simultáneo.",
                                      style: TextStyle(
                                        color: palette.textMutedColor,
                                        fontSize: 11,
                                      ),
                                    )
                                  else
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: _chordNotes.map((note) {
                                        return InputChip(
                                          key: Key('chord_note_chip_$note'),
                                          label: Text(
                                            note,
                                            style: TextStyle(
                                              color: palette.textColor,
                                              fontSize: 12,
                                            ),
                                          ),
                                          deleteIconColor:
                                              palette.errorPitchColor,
                                          onDeleted: () => setState(
                                            () => _chordNotes.remove(note),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],

                        const SizedBox(height: 16),

                        // Tarjeta de previsualización gráfica de la nota a insertar
                        Container(
                          key: const Key('score_editor_note_preview_card'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: palette.cardBackground,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: palette.primaryAccent.withValues(
                                alpha: 0.3,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              StudioIcon(
                                StudioIconId.fileMusicXmlMidi,
                                color: palette.primaryAccent,
                                size: 20,
                                tintCustomAsset: true,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _isChordMode && !_isRestMode
                                      ? "Vista Previa Acorde: ${_chordNotes.isEmpty ? _currentFormattedNoteName : _chordNotes.join(' + ')}"
                                      : "Vista Previa: $_currentFormattedNoteName",
                                  style: TextStyle(
                                    color: palette.textColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _isRestMode
                                    ? "Silencio"
                                    : (_isChordMode
                                          ? "${_chordNotes.isEmpty ? 1 : _chordNotes.length} voces"
                                          : "${NoteEntity.frequencyForNote(_currentFormattedNoteName, a4Ref: vm.referencePitch).toStringAsFixed(1)} Hz"),
                                style: TextStyle(
                                  color: palette.primaryAccent,
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Botones de Inserción y Eliminación
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: ElevatedButton.icon(
                                key: const Key('score_editor_insert_btn'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: palette.primaryAccent,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const StudioIcon(
                                  StudioIconId.uiAddRemove,
                                  size: 18,
                                  tintCustomAsset: true,
                                ),
                                label: Text(
                                  _isChordMode && !_isRestMode
                                      ? "Insertar Acorde (${_chordNotes.isEmpty ? _currentFormattedNoteName : _chordNotes.join(', ')})"
                                      : "Insertar $_currentFormattedNoteName",
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onPressed: () => _insertCurrentNote(
                                  vm,
                                  safeMeasureIndex,
                                  totalTicks,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.errorPitchColor,
                                  side: BorderSide(
                                    color: palette.errorPitchColor.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const StudioIcon(
                                  StudioIconId.uiCloseConfirm,
                                  size: 18,
                                  tintCustomAsset: true,
                                ),
                                label: const Text(
                                  "Borrar",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () {
                                  vm.deleteScoreNote(
                                    measureIndex: safeMeasureIndex,
                                    startTick: _selectedStartTick,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // 5. Sección de Exportación Canónica Universal
                        Text(
                          "EXPORTACIÓN UNIVERSAL",
                          style: TextStyle(
                            color: palette.textMutedColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('export_musicxml_btn'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.textColor,
                                  side: BorderSide(
                                    color: palette.primaryAccent.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const StudioIcon(
                                  StudioIconId.toolTerminal,
                                  size: 18,
                                  tintCustomAsset: true,
                                ),
                                label: const Text(
                                  "MusicXML",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () async {
                                  final xml = vm.exportActiveScoreToMusicXml();
                                  await _exportScoreToFile(
                                    vm: vm,
                                    extension: 'musicxml',
                                    bytes: Uint8List.fromList(utf8.encode(xml)),
                                    clipboardText: xml,
                                    buildMessage: (savedPath) =>
                                        savedPath.isNotEmpty
                                        ? "Partitura copiada en formato MusicXML estándar ($savedPath)"
                                        : "Partitura copiada en formato MusicXML estándar",
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('export_midi_btn'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.textColor,
                                  side: BorderSide(
                                    color: palette.secondaryAccent.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const StudioIcon(
                                  StudioIconId.modulePianoRoll,
                                  size: 18,
                                  tintCustomAsset: true,
                                ),
                                label: const Text(
                                  "MIDI (SMF)",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () async {
                                  final midiBytes = vm
                                      .exportActiveScoreToMidi();
                                  await _exportScoreToFile(
                                    vm: vm,
                                    extension: 'mid',
                                    bytes: midiBytes,
                                    buildMessage: (savedPath) =>
                                        savedPath.isNotEmpty
                                        ? "Archivo MIDI exportado (${midiBytes.length} bytes generados) en $savedPath"
                                        : "Archivo MIDI exportado (${midiBytes.length} bytes generados)",
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('export_abc_btn'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.textColor,
                                  side: BorderSide(
                                    color: palette.primaryAccent.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const StudioIcon(
                                  StudioIconId.fileMusicXmlMidi,
                                  size: 18,
                                  tintCustomAsset: true,
                                ),
                                label: const Text(
                                  "ABC Notation",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () async {
                                  final abc = vm.exportActiveScoreToAbc();
                                  await _exportScoreToFile(
                                    vm: vm,
                                    extension: 'abc',
                                    bytes: Uint8List.fromList(utf8.encode(abc)),
                                    clipboardText: abc,
                                    buildMessage: (savedPath) =>
                                        savedPath.isNotEmpty
                                        ? "Partitura copiada en formato ABC Notation ($savedPath)"
                                        : "Partitura copiada en formato ABC Notation",
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('export_pdf_btn'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.textColor,
                                  side: BorderSide(
                                    color: palette.secondaryAccent.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const StudioIcon(
                                  StudioIconId.fileExportPdf,
                                  size: 18,
                                  tintCustomAsset: true,
                                ),
                                label: const Text(
                                  "PDF Imprimible",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () async {
                                  final pdfBytes = vm.exportActiveScoreToPdf();
                                  final sizeKb = (pdfBytes.length / 1024)
                                      .toStringAsFixed(1);
                                  await _exportScoreToFile(
                                    vm: vm,
                                    extension: 'pdf',
                                    bytes: pdfBytes,
                                    buildMessage: (savedPath) =>
                                        savedPath.isNotEmpty
                                        ? "Partitura exportada a PDF vectorial ($sizeKb KB) en $savedPath"
                                        : "Partitura exportada a PDF vectorial ($sizeKb KB)",
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _durationChip({
    required String label,
    required int ticks,
    required TunnerThemePalette palette,
    String? tooltip,
  }) {
    final isSel = _selectedDurationTicks == ticks;
    final chip = ChoiceChip(
      key: Key('duration_chip_$ticks'),
      label: Text(label),
      selected: isSel,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: palette.primaryAccent.withValues(alpha: 0.3),
      labelStyle: TextStyle(
        color: isSel ? palette.primaryAccent : palette.textColor,
        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      onSelected: (_) => setState(() => _selectedDurationTicks = ticks),
    );
    if (tooltip != null) {
      return Tooltip(message: tooltip, child: chip);
    }
    return chip;
  }

  Widget _accidentalChip({
    required String label,
    required String val,
    required TunnerThemePalette palette,
  }) {
    final isSel = _selectedAccidental == val;
    return ChoiceChip(
      label: Text(label),
      selected: isSel,
      selectedColor: palette.secondaryAccent.withValues(alpha: 0.3),
      labelStyle: TextStyle(
        color: isSel ? palette.secondaryAccent : palette.textColor,
        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      onSelected: (_) => setState(() => _selectedAccidental = val),
    );
  }
}
