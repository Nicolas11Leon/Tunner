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

part 'score_editor_note_controls.dart';
part 'score_editor_export_controls.dart';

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
  int? _selectedVoice;
  int? _selectedStaff;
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
          _selectedVoice = note.voice;
          _selectedStaff = note.staff;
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

  void _advanceCursorAfterInsert(
    TunerViewModel vm,
    int safeMeasureIndex,
    int totalTicks,
  ) {
    final nextTick = _selectedStartTick + _selectedDurationTicks;
    if (nextTick >= totalTicks) {
      final nextMeasureIndex = safeMeasureIndex + 1;
      if (nextMeasureIndex >= vm.activePackage.totalMeasures) {
        vm.addScoreMeasure();
      }
      vm.selectMeasure(nextMeasureIndex);
      setState(() {
        _selectedMeasureIndex = nextMeasureIndex;
        _selectedStartTick = 0;
      });
      return;
    }
    setState(() {
      _selectedStartTick = nextTick.clamp(0, math.max(0, totalTicks - 1));
    });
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
        voice: _selectedVoice ?? 1,
        staff: _selectedStaff ?? 1,
      );
      _advanceCursorAfterInsert(vm, safeMeasureIndex, totalTicks);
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
      voice: _selectedVoice ?? 1,
      staff: _selectedStaff ?? 1,
    );
    _advanceCursorAfterInsert(vm, safeMeasureIndex, totalTicks);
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
    Object? clipboardError;
    if (clipboardText != null) {
      try {
        await Clipboard.setData(
          ClipboardData(text: clipboardText),
        ).timeout(const Duration(milliseconds: 500));
      } catch (e) {
        clipboardError = e;
      }
    }
    if (!mounted) return;
    final statusParts = <String>[];
    if (exportError == null) {
      statusParts.add(buildMessage(savedPath));
    } else {
      statusParts.add('Error al guardar .$extension en disco: $exportError');
    }
    if (clipboardText != null) {
      statusParts.add(
        clipboardError == null
            ? 'Copiado al portapapeles.'
            : 'No se pudo copiar al portapapeles ($clipboardError).',
      );
    }
    SnackBarAction? retryAction;
    if (exportError != null && clipboardError == null) {
      retryAction = SnackBarAction(
        label: 'Reintentar guardado',
        onPressed: () => unawaited(
          _exportScoreToFile(
            vm: vm,
            extension: extension,
            bytes: bytes,
            buildMessage: buildMessage,
          ),
        ),
      );
    } else if (clipboardError != null && clipboardText != null) {
      retryAction = SnackBarAction(
        label: 'Reintentar copia',
        onPressed: () => unawaited(Clipboard.setData(ClipboardData(text: clipboardText))),
      );
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(statusParts.join(' ')),
        action: retryAction,
        duration: const Duration(seconds: 3),
      ),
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

  void _update(VoidCallback callback) => setState(callback);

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
                        ..._noteControls(
                          vm,
                          palette,
                          safeMeasureIndex,
                          totalTicks,
                          totalMeasures,
                          rhythm,
                        ),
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
                                    voice: _selectedVoice,
                                    staff: _selectedStaff,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),

                        ..._exportControls(vm, palette),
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
}
