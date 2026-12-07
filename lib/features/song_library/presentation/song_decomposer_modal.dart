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
import '../domain/song_decomposer_service.dart';
import '../../universal_importer/presentation/score_import_tab_view.dart';
import 'alexandria_song_catalog_list.dart';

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

class _SongDecomposerModalState extends State<SongDecomposerModal> {
  int _selectedTab = 0; // 0: Editor & Entrada Rápida, 1: Plantillas Maestras

  late final TextEditingController _titleController;
  late final TextEditingController _composerController;
  late final TextEditingController _notationController;

  int _bpm = 112;
  TimeSignature _timeSignature = TimeSignature.commonTime44;

  bool _includeLead = true;
  bool _includePiano = true;
  bool _includeBass = true;
  bool _includeRhythm = true;

  int _selectedOctave = 4;
  String _selectedAccidental = '';
  int _selectedDuration = 4; // 16: Redonda, 8: Blanca, 4: Negra, 2: Corchea

  String? _selectedEnsemblePresetId;
  final List<InstrumentProfileEntity> _selectedCustomInstruments = [];
  InstrumentFamily? _selectedInstrumentFamilyFilter;
  final Set<String> _selectedTemplateTitles = <String>{};
  final Set<String> _selectedPrerecordedIds = <String>{};

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: "Mi Composición Descompuesta",
    );
    _composerController = TextEditingController(text: "Estudiante Tunner");
    _notationController = TextEditingController(
      text:
          "Do4:4 Re4:4 Mi4:4 Fa4:4 | Sol4:4 Sol4:4 Fa4:4 Mi4:4 | Re4:4 Re4:4 Do4:8",
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _composerController.dispose();
    _notationController.dispose();
    super.dispose();
  }

  void _applyTemplate(SongDecompositionTemplate template) {
    setState(() {
      _titleController.text = template.title;
      _composerController.text = template.composer;
      _bpm = template.bpm;
      _timeSignature = template.timeSignature;
      _notationController.text = template.melodyNotation;
      _selectedTab = 0;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Plantilla '${template.title}' cargada en el editor."),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _loadFromHierarchicalScore(
    HierarchicalScore score, {
    String? customTitle,
    String? customComposer,
    int? customBpm,
  }) {
    final measureStrings = <String>[];
    for (final measure in score.measures) {
      if (measure.notes.isEmpty) continue;
      final tokens = measure.notes
          .map((n) {
            if (n.isRest || n.noteName == '--' || n.noteName.isEmpty) {
              return '_:${n.durationTicks}';
            }
            return '${n.noteName}:${n.durationTicks}';
          })
          .join(' ');
      if (tokens.isNotEmpty) {
        measureStrings.add(tokens);
      }
    }

    setState(() {
      _titleController.text = customTitle ?? score.title;
      if (customComposer != null && customComposer.isNotEmpty) {
        _composerController.text = customComposer;
      }
      _bpm = (customBpm ?? score.baseBpm).clamp(40, 220);
      if (score.measures.isNotEmpty) {
        _timeSignature = score.measures.first.timeSignature;
      }
      if (measureStrings.isNotEmpty) {
        _notationController.text = measureStrings.join(' | ');
      }
      _selectedTab = 0;
    });
  }

  Future<void> _importAudioOrScoreFile() async {
    final parsed = await widget.viewModel.importScoreFromFilePicker();
    if (!mounted || parsed == null) return;

    _loadFromHierarchicalScore(
      parsed.package.score,
      customTitle: parsed.package.title,
      customComposer: parsed.package.composer,
      customBpm: parsed.package.score.baseBpm,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Audio/Partitura '${parsed.package.title}' transcrito y listo para descomponer en 4 Stems.",
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  List<TimedPitchSample> _resolvePitchTrackForRecording(
    PracticeRecordingEntity recording,
    int recordingIndex,
    List<PracticeRecordingEntity> recordings,
  ) {
    final takes = widget.viewModel.multiTrackSession.takes;
    if (takes.isEmpty) return const [];

    if (recording.filePath.isNotEmpty) {
      for (final take in takes.reversed) {
        if (take.filePath == recording.filePath && take.pitchTrack.isNotEmpty) {
          return take.pitchTrack;
        }
      }
    }

    for (final take in takes.reversed) {
      if ((take.id == recording.id || take.name == recording.songTitle) &&
          take.pitchTrack.isNotEmpty) {
        return take.pitchTrack;
      }
    }

    for (final take in takes.reversed) {
      if (take.pitchTrack.isNotEmpty &&
          take.timestamp.difference(recording.recordedAt).inSeconds.abs() <=
              5) {
        return take.pitchTrack;
      }
    }

    if (takes.length == recordings.length && recordingIndex < takes.length) {
      final reversedTake = takes[takes.length - 1 - recordingIndex];
      if (reversedTake.pitchTrack.isNotEmpty) {
        return reversedTake.pitchTrack;
      }
    }

    if (recordings.length == 1 && takes.last.pitchTrack.isNotEmpty) {
      return takes.last.pitchTrack;
    }

    return const [];
  }

  String _extractNotationFromPitchTrack(List<TimedPitchSample> pitchTrack) {
    if (pitchTrack.isEmpty) {
      return 'Do4 Re4 Mi4 Sol4';
    }

    final extractedNotes = <String>[];
    for (final sample in pitchTrack) {
      if (sample.isSilent || sample.frequencyHz <= 0.0) continue;
      final noteName = sample.targetNoteName.trim();
      if (noteName.isEmpty || noteName == '--') continue;
      if (extractedNotes.isEmpty || extractedNotes.last != noteName) {
        extractedNotes.add(noteName);
      }
    }

    if (extractedNotes.isEmpty) {
      return 'Do4 Re4 Mi4 Sol4';
    }
    return extractedNotes.join(' ');
  }

  void _auditionStemPreview(String stemRole, List<MeasureEntity> measures) {
    String previewNote = 'La4';
    for (final m in measures) {
      for (final n in m.notes) {
        if (!n.isRest && n.noteName != '--' && n.noteName.isNotEmpty) {
          previewNote = n.noteName;
          break;
        }
      }
      if (previewNote != 'La4') break;
    }

    if (stemRole == 'bass') {
      previewNote = previewNote.replaceAll(RegExp(r'\d+'), '2');
    } else if (stemRole == 'harmony') {
      previewNote = previewNote.replaceAll(RegExp(r'\d+'), '3');
    } else if (stemRole == 'rhythm') {
      previewNote = 'Do3';
    }
    widget.viewModel.playReferenceTone(previewNote);
  }

  void _appendNote(String baseName) {
    String noteToken;
    if (baseName == 'R') {
      noteToken = "_:$_selectedDuration";
    } else {
      noteToken =
          "$baseName$_selectedAccidental$_selectedOctave:$_selectedDuration";
    }

    final current = _notationController.text.trim();
    if (current.isEmpty) {
      _notationController.text = noteToken;
    } else {
      _notationController.text = "$current $noteToken";
    }
    setState(() {});
  }

  void _appendBar() {
    final current = _notationController.text.trim();
    if (current.isNotEmpty && !current.endsWith('|')) {
      _notationController.text = "$current | ";
      setState(() {});
    }
  }

  void _backspaceNote() {
    final text = _notationController.text.trim();
    if (text.isEmpty) return;

    final parts = text.split(RegExp(r'\s+'));
    if (parts.isNotEmpty) {
      parts.removeLast();
      _notationController.text = parts.join(' ');
      setState(() {});
    }
  }

  Future<void> _executeDecomposition() async {
    final parsedMeasures = SongDecomposerService.parseMelodyText(
      _notationController.text,
      _timeSignature,
    );

    final title = _titleController.text.trim().isEmpty
        ? "Obra Descompuesta"
        : _titleController.text.trim();
    final composer = _composerController.text.trim().isEmpty
        ? "Músico Local"
        : _composerController.text.trim();
    final bpm = _bpm;
    final ts = _timeSignature;
    final includeLead = _includeLead;
    final includePiano = _includePiano;
    final includeBass = _includeBass;
    final includeRhythm = _includeRhythm;
    final selectedCustom = List<InstrumentProfileEntity>.from(
      _selectedCustomInstruments,
    );
    final selectedPresetId = _selectedEnsemblePresetId;
    final decomposedPackage = await widget.viewModel.heavyComputeRunner.run(() {
      if (selectedCustom.isNotEmpty) {
        final slots = <EnsembleSlotEntity>[
          for (int i = 0; i < selectedCustom.length; i++)
            EnsembleSlotEntity(
              slotId: '${selectedCustom[i].id}_$i',
              instrument: selectedCustom[i],
              role: EnsembleSlotEntity.inferRoleForInstrument(
                selectedCustom[i],
                index: i,
              ),
            ),
        ];
        return SongDecomposerService.decomposeForInstruments(
          title: title,
          composer: composer,
          bpm: bpm,
          timeSignature: ts,
          measures: parsedMeasures,
          slots: slots,
        );
      }
      if (selectedPresetId != null) {
        final preset = EnsemblePresetEntity.standardPresets.firstWhere(
          (p) => p.id == selectedPresetId,
          orElse: () => EnsemblePresetEntity.standardPresets.first,
        );
        return SongDecomposerService.decomposeForInstruments(
          title: title,
          composer: composer,
          bpm: bpm,
          timeSignature: ts,
          measures: parsedMeasures,
          slots: preset.slots,
        );
      }
      return SongDecomposerService.decomposeCustomScore(
        title: title,
        composer: composer,
        bpm: bpm,
        timeSignature: ts,
        measures: parsedMeasures,
        includeLead: includeLead,
        includePiano: includePiano,
        includeBass: includeBass,
        includeRhythm: includeRhythm,
      );
    });

    if (!mounted) return;
    widget.viewModel.addSongPackage(decomposedPackage);
    widget.viewModel.loadSongPackage(decomposedPackage);

    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: widget.viewModel.currentPalette.primaryAccent,
        content: Text(
          "¡Obra '${decomposedPackage.title}' descompuesta con éxito en ${decomposedPackage.tracks.length} capas!",
          style: TextStyle(
            color: widget.viewModel.currentPalette.brightness == Brightness.dark
                ? Colors.black
                : Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.viewModel.currentPalette;
    final isDark = palette.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final parsedPreview = SongDecomposerService.parseMelodyText(
      _notationController.text,
      _timeSignature,
    );
    final totalNotes = parsedPreview.fold<int>(
      0,
      (acc, m) => acc + m.notes.where((n) => !n.isRest).length,
    );

    return StudioDropZoneOverlay(
      key: const Key('song_decomposer_transcription_drop_zone'),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      descriptor: StudioDropTargetDescriptor(
        targetId: 'song_decomposer_transcription_fft',
        zone: StudioDropTargetZone.transcriptionFft,
        label: 'Transcripción FFT & Descomposición',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.audioFile,
          StudioDragPayloadKind.mediaClip,
          StudioDragPayloadKind.alexandriaSong,
        },
      ),
      onDrop: (payload, action, modifier) async {
        final result = await widget.viewModel.handleAudioTranscriptionDrop(
          payload,
          action,
          modifier,
        );
        if (mounted && result.success) {
          final pkg = widget.viewModel.activePackage;
          _loadFromHierarchicalScore(
            pkg.score,
            customTitle: pkg.title,
            customComposer: pkg.composer,
            customBpm: pkg.score.baseBpm,
          );
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message),
              duration: const Duration(seconds: 2),
            ),
          );
        }
        return result;
      },
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: bottomInset + 20,
        ),
        decoration: BoxDecoration(
          color: palette.cardBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle & Header
            Center(
              child: Container(
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: palette.surfaceBorderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: palette.primaryAccent.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: StudioIcon(
                    StudioIconId.uiAutomations,
                    tintCustomAsset: true,
                    color: palette.primaryAccent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Estudio de Descomposición",
                        style: TextStyle(
                          color: palette.textColor,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        "Crea o importa melodías y aísla pistas pedagógicas",
                        style: TextStyle(
                          color: palette.textMutedColor,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiCloseConfirm,
                    color: palette.textMutedColor,
                    tintCustomAsset: true,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Selector de modo / tabs
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: palette.scaffoldBackground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.surfaceBorderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _selectedTab = 0),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedTab == 0
                              ? palette.primaryAccent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          "Editor",
                          style: TextStyle(
                            color: _selectedTab == 0
                                ? (isDark ? Colors.black : Colors.white)
                                : palette.textMutedColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _selectedTab = 1),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedTab == 1
                              ? palette.primaryAccent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          "Plantillas",
                          style: TextStyle(
                            color: _selectedTab == 1
                                ? (isDark ? Colors.black : Colors.white)
                                : palette.textMutedColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _selectedTab = 2),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedTab == 2
                              ? palette.primaryAccent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          "Importar (.xml / .mid)",
                          style: TextStyle(
                            color: _selectedTab == 2
                                ? (isDark ? Colors.black : Colors.white)
                                : palette.textMutedColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      key: const Key('minus_one_tab_btn'),
                      onTap: () => setState(() => _selectedTab = 3),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedTab == 3
                              ? palette.primaryAccent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          "Minus-One",
                          style: TextStyle(
                            color: _selectedTab == 3
                                ? (isDark ? Colors.black : Colors.white)
                                : palette.textMutedColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Contenido principal scrolleable
            Expanded(
              child: _selectedTab == 2
                  ? ScoreImportTabView(
                      viewModel: widget.viewModel,
                      enableDropOverlay: false,
                    )
                  : _selectedTab == 3
                  ? _buildMinusOneTab(palette, isDark)
                  : SingleChildScrollView(
                      child: _selectedTab == 0
                          ? _buildEditorTab(
                              palette,
                              isDark,
                              parsedPreview,
                              totalNotes,
                            )
                          : _buildTemplatesTab(palette, isDark),
                    ),
            ),

            if (_selectedTab == 0 || _selectedTab == 1) ...[
              const SizedBox(height: 12),

              // Botón de descomposición
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _executeDecomposition,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primaryAccent,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  icon: const StudioIcon(
                    StudioIconId.uiWorkspaceLayout,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    "Descomponer y Cargar al Estudio (${parsedPreview.length} compases)",
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEditorTab(
    TunnerThemePalette palette,
    bool isDark,
    List<MeasureEntity> parsedPreview,
    int totalNotes,
  ) {
    final recordings = widget.viewModel.recordingHistory;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Panel de Ingesta Directa de Audio Real (WAV / MIDI / Obra Actual / Tomas del Estudio)
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.scaffoldBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: palette.primaryAccent.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StudioIcon(
                    StudioIconId.moduleSpectrogram,
                    tintCustomAsset: true,
                    size: 16,
                    color: palette.primaryAccent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "Fuente de Audio o Partitura para Descomponer en 4 Stems",
                      style: TextStyle(
                        color: palette.textColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ElevatedButton.icon(
                    key: const Key('decomposer_pick_audio_file_btn'),
                    onPressed: _importAudioOrScoreFile,
                    icon: const StudioIcon(
                      StudioIconId.fileWavAudio,
                      size: 14,
                      tintCustomAsset: true,
                    ),
                    label: const Text(
                      "Cargar Audio WAV / MIDI / XML...",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.primaryAccent,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      elevation: 0,
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('decomposer_from_active_score_btn'),
                    onPressed: () {
                      final active = widget.viewModel.activePackage;
                      _loadFromHierarchicalScore(
                        active.score,
                        customTitle: "${active.title} (Stems)",
                        customComposer: active.composer,
                        customBpm: active.score.baseBpm,
                      );
                    },
                    icon: StudioIcon(
                      StudioIconId.fileFolder,
                      tintCustomAsset: true,
                      size: 14,
                      color: palette.primaryAccent,
                    ),
                    label: Text(
                      "Extraer de Obra Actual (${widget.viewModel.activePackage.title})",
                      style: TextStyle(fontSize: 11, color: palette.textColor),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: palette.surfaceBorderColor),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  for (final entry
                      in recordings.take(3).toList().asMap().entries)
                    ActionChip(
                      avatar: StudioIcon(
                        StudioIconId.audioMicOn,
                        tintCustomAsset: true,
                        size: 13,
                        color: palette.secondaryAccent,
                      ),
                      label: Text(
                        "Toma: ${entry.value.songTitle}",
                        style: TextStyle(
                          fontSize: 10.5,
                          color: palette.textColor,
                        ),
                      ),
                      backgroundColor: palette.cardBackground,
                      side: BorderSide(color: palette.surfaceBorderColor),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onPressed: () {
                        final rec = entry.value;
                        final pitchTrack = _resolvePitchTrackForRecording(
                          rec,
                          entry.key,
                          recordings,
                        );
                        final notation = _extractNotationFromPitchTrack(
                          pitchTrack,
                        );
                        setState(() {
                          _titleController.text = "${rec.songTitle} (Stems)";
                          _bpm = rec.bpm.clamp(40, 220);
                          _notationController.text = notation;
                        });
                      },
                    ),
                  if (recordings.isEmpty)
                    for (final take
                        in widget.viewModel.multiTrackSession.takes.reversed
                            .take(3))
                      ActionChip(
                        avatar: StudioIcon(
                          StudioIconId.audioMicOn,
                          tintCustomAsset: true,
                          size: 13,
                          color: palette.secondaryAccent,
                        ),
                        label: Text(
                          "Toma: ${take.name}",
                          style: TextStyle(
                            fontSize: 10.5,
                            color: palette.textColor,
                          ),
                        ),
                        backgroundColor: palette.cardBackground,
                        side: BorderSide(color: palette.surfaceBorderColor),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onPressed: () {
                          final notation = _extractNotationFromPitchTrack(
                            take.pitchTrack,
                          );
                          setState(() {
                            _titleController.text = "${take.name} (Stems)";
                            _bpm = widget.viewModel.multiTrackSession.bpm.clamp(
                              40,
                              220,
                            );
                            _notationController.text = notation;
                          });
                        },
                      ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Fila de Título y Compositor
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _buildTextField(
                controller: _titleController,
                label: "Título de la Obra",
                hint: "Ej. Canon Didáctico",
                palette: palette,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _buildTextField(
                controller: _composerController,
                label: "Compositor",
                hint: "Tu nombre / Autor",
                palette: palette,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Fila de Métricas: BPM y Compás
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.scaffoldBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.surfaceBorderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Tempo (BPM)",
                          style: TextStyle(
                            color: palette.textMutedColor,
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          "$_bpm BPM",
                          style: TextStyle(
                            color: palette.textColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 3,
                        activeTrackColor: palette.primaryAccent,
                        thumbColor: palette.primaryAccent,
                        inactiveTrackColor: palette.surfaceBorderColor,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                      ),
                      child: Slider(
                        value: _bpm.toDouble(),
                        min: 40,
                        max: 220,
                        divisions: 90,
                        onChanged: (val) => setState(() => _bpm = val.round()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.scaffoldBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.surfaceBorderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Métrica",
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 4),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<TimeSignature>(
                        value: _timeSignature,
                        isDense: true,
                        dropdownColor: palette.cardBackground,
                        icon: StudioIcon(
                          StudioIconId.uiAddRemove,
                          tintCustomAsset: true,
                          color: palette.primaryAccent,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: TimeSignature.commonTime44,
                            child: Text(
                              "4/4 (Común)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          DropdownMenuItem(
                            value: TimeSignature.waltzTime34,
                            child: Text(
                              "3/4 (Vals)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          DropdownMenuItem(
                            value: TimeSignature(2, 4),
                            child: Text(
                              "2/4 (Binario)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          DropdownMenuItem(
                            value: TimeSignature(6, 8),
                            child: Text(
                              "6/8 (Compuesto)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                        onChanged: (newVal) {
                          if (newVal != null) {
                            setState(() => _timeSignature = newVal);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Campo de Notación Textual
        Text(
          "Notación Melódica (Sintaxis Libre)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          "Formato: Nota + Octava:Duración (ej. Do4:4 Re4:4 | Sol4:8) o letras (C4 D4 E4)",
          style: TextStyle(color: palette.textMutedColor, fontSize: 10),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _notationController,
          maxLines: 2,
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontFamily: 'monospace',
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: palette.scaffoldBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.primaryAccent),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),

        // Teclado interactivo de notas y modificadores
        _buildQuickNoteKeypad(palette),
        const SizedBox(height: 14),

        // Selector de Ensamble Multi-Instrumento
        Text(
          "Ensamble Multi-Instrumento (Particellas y Claves)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              key: const Key('ensemble_preset_standard'),
              label: const Text(
                "Capas Estandar",
                style: TextStyle(fontSize: 11),
              ),
              selected:
                  _selectedEnsemblePresetId == null &&
                  _selectedCustomInstruments.isEmpty,
              onSelected: (_) => setState(() {
                _selectedEnsemblePresetId = null;
                _selectedCustomInstruments.clear();
              }),
            ),
            for (final preset in EnsemblePresetEntity.standardPresets)
              ChoiceChip(
                key: Key('ensemble_preset_${preset.id}'),
                label: Text(preset.name, style: const TextStyle(fontSize: 11)),
                selected:
                    _selectedEnsemblePresetId == preset.id &&
                    _selectedCustomInstruments.isEmpty,
                onSelected: (_) => setState(() {
                  _selectedEnsemblePresetId = preset.id;
                  _selectedCustomInstruments.clear();
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          "Biblioteca de Instrumentos (${_selectedCustomInstruments.length} seleccionados)",
          style: TextStyle(
            color: palette.textMutedColor,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                key: const Key('instrument_family_all'),
                label: const Text('Todos', style: TextStyle(fontSize: 10)),
                selected: _selectedInstrumentFamilyFilter == null,
                visualDensity: VisualDensity.compact,
                onSelected: (_) =>
                    setState(() => _selectedInstrumentFamilyFilter = null),
              ),
              for (final family in InstrumentFamily.values) ...[
                const SizedBox(width: 4),
                ChoiceChip(
                  key: Key('instrument_family_${family.name}'),
                  label: Text(
                    family.displayName,
                    style: const TextStyle(fontSize: 10),
                  ),
                  selected: _selectedInstrumentFamilyFilter == family,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      setState(() => _selectedInstrumentFamilyFilter = family),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final inst
                    in InstrumentProfileEntity.standardInstruments.where(
                      (i) =>
                          _selectedInstrumentFamilyFilter == null ||
                          i.family == _selectedInstrumentFamilyFilter,
                    ))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      key: Key('custom_instrument_${inst.id}'),
                      label: Text(
                        '${inst.name} (${inst.clef.symbol})',
                        style: const TextStyle(fontSize: 10),
                      ),
                      selected: _selectedCustomInstruments.any(
                        (s) => s.id == inst.id,
                      ),
                      visualDensity: VisualDensity.compact,
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            if (!_selectedCustomInstruments.any(
                              (s) => s.id == inst.id,
                            )) {
                              _selectedCustomInstruments.add(inst);
                            }
                            _selectedEnsemblePresetId = null;
                          } else {
                            _selectedCustomInstruments.removeWhere(
                              (s) => s.id == inst.id,
                            );
                          }
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Opciones de descomposición de capas (Stems)
        Text(
          "Capas a Generar en la Descomposición",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildLayerFilterChip(
              "Voz / Lead",
              _includeLead,
              (v) => setState(() => _includeLead = v),
              palette,
            ),
            _buildLayerFilterChip(
              "Armonía / Piano",
              _includePiano,
              (v) => setState(() => _includePiano = v),
              palette,
            ),
            _buildLayerFilterChip(
              "Bajo / Cello",
              _includeBass,
              (v) => setState(() => _includeBass = v),
              palette,
            ),
            _buildLayerFilterChip(
              "Ritmo / Batería",
              _includeRhythm,
              (v) => setState(() => _includeRhythm = v),
              palette,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (_includeLead)
              ActionChip(
                key: const Key('decomposer_audition_lead_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Lead ($totalNotes notas)",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('lead', parsedPreview),
              ),
            if (_includePiano)
              ActionChip(
                key: const Key('decomposer_audition_harmony_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Armonía",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('harmony', parsedPreview),
              ),
            if (_includeBass)
              ActionChip(
                key: const Key('decomposer_audition_bass_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Bajo",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('bass', parsedPreview),
              ),
            if (_includeRhythm)
              ActionChip(
                key: const Key('decomposer_audition_rhythm_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Ritmo",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('rhythm', parsedPreview),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Tarjeta de Previsualización en Vivo
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.primaryAccent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: palette.primaryAccent.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatMetric("Compases", "${parsedPreview.length}", palette),
              _buildStatMetric("Notas Melódicas", "$totalNotes", palette),
              _buildStatMetric(
                "Capas Activas",
                "${[_includeLead, _includePiano, _includeBass, _includeRhythm].where((b) => b).length}",
                palette,
              ),
              _buildStatMetric(
                "Ticks/Compás",
                "${_timeSignature.totalTicks}",
                palette,
              ),
            ],
          ),
        ),
      ],
    );
  }

  StudioDragPayload _buildTemplatePayload(SongDecompositionTemplate tpl) {
    final normalizedId = tpl.title.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '_',
    );
    return StudioDragPayload(
      id: 'template_$normalizedId',
      kind: StudioDragPayloadKind.alexandriaSong,
      title: tpl.title,
      subtitle:
          '${tpl.composer} • ${tpl.bpm} BPM • ${tpl.timeSignature.numerator}/${tpl.timeSignature.denominator}',
      extension: 'tunner.seq',
      bpm: tpl.bpm > 0 ? tpl.bpm.toDouble() : null,
      metadata: <String, Object?>{
        'source': 'song_decomposer_templates',
        'composer': tpl.composer,
        'bpm': tpl.bpm,
      },
    );
  }

  StudioDragPayload _resolveTemplateDragPayload(
    SongDecompositionTemplate tpl,
    List<SongDecompositionTemplate> templates,
  ) {
    if (_selectedTemplateTitles.contains(tpl.title) &&
        _selectedTemplateTitles.length > 1) {
      final batchItems = templates
          .where((item) => _selectedTemplateTitles.contains(item.title))
          .map(_buildTemplatePayload)
          .toList(growable: false);
      if (batchItems.length > 1) {
        return StudioDragPayload.batch(
          id: 'song_templates_batch_${batchItems.length}',
          items: batchItems,
          title: '${batchItems.length} obras seleccionadas',
          subtitle: 'Plantillas de Alejandría',
        );
      }
    }
    return _buildTemplatePayload(tpl);
  }

  StudioDragPayload _buildPrerecordedPayload(SongPackage pkg) {
    return StudioDragPayload(
      id: pkg.id,
      kind: StudioDragPayloadKind.scoreFile,
      title: pkg.title,
      subtitle: '${pkg.defaultBpm} BPM • ${pkg.initialTimeSignature}',
      filePath: '/library/${pkg.id}.musicxml',
      extension: 'musicxml',
      bpm: pkg.defaultBpm > 0 ? pkg.defaultBpm.toDouble() : null,
      metadata: <String, Object?>{
        'source': 'prerecorded_rhythm_bass',
        'packageId': pkg.id,
        'bpm': pkg.defaultBpm,
      },
    );
  }

  StudioDragPayload _resolvePrerecordedDragPayload(
    SongPackage pkg,
    List<SongPackage> packages,
  ) {
    if (_selectedPrerecordedIds.contains(pkg.id) &&
        _selectedPrerecordedIds.length > 1) {
      final batchItems = packages
          .where((item) => _selectedPrerecordedIds.contains(item.id))
          .map(_buildPrerecordedPayload)
          .toList(growable: false);
      if (batchItems.length > 1) {
        return StudioDragPayload.batch(
          id: 'prerecorded_batch_${batchItems.length}',
          items: batchItems,
          title: '${batchItems.length} partituras seleccionadas',
          subtitle: 'Beats de Bajo y Ritmos',
        );
      }
    }
    return _buildPrerecordedPayload(pkg);
  }

  Widget _buildTemplatesTab(TunnerThemePalette palette, bool isDark) {
    final templates = SongDecomposerService.getDecompositionTemplates();
    final prerecorded = SongDecomposerService.getPrerecordedRhythmBassLibrary();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Selecciona una obra curada para cargarla instantáneamente con todas sus capas:",
          style: TextStyle(color: palette.textMutedColor, fontSize: 12),
        ),
        const SizedBox(height: 12),
        ...templates.map((tpl) {
          final isSelected = _selectedTemplateTitles.contains(tpl.title);
          final dragPayload = _resolveTemplateDragPayload(tpl, templates);
          return StudioDraggableCard(
            key: ValueKey<String>('template_draggable_${tpl.title}'),
            payload: dragPayload,
            child: Card(
              margin: const EdgeInsets.only(bottom: 10),
              color: palette.scaffoldBackground,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isSelected
                      ? palette.primaryAccent
                      : palette.surfaceBorderColor,
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              elevation: 0,
              child: InkWell(
                onTap: () => _applyTemplate(tpl),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        key: ValueKey<String>(
                          'template_select_toggle_${tpl.title}',
                        ),
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedTemplateTitles.remove(tpl.title);
                            } else {
                              _selectedTemplateTitles.add(tpl.title);
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: 20,
                          height: 20,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? palette.primaryAccent
                                : palette.cardBackground,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isSelected
                                  ? palette.primaryAccent
                                  : palette.surfaceBorderColor,
                            ),
                          ),
                          child: isSelected
                              ? StudioIcon(
                                  StudioIconId.uiCloseConfirm,
                                  size: 13,
                                  color: isDark ? Colors.black : Colors.white,
                                  tintCustomAsset: true,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: palette.primaryAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: StudioIcon(
                          StudioIconId.fileMusicXmlMidi,
                          tintCustomAsset: true,
                          color: palette.primaryAccent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tpl.title,
                              style: TextStyle(
                                color: palette.textColor,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              "${tpl.composer} • ${tpl.bpm} BPM • ${tpl.timeSignature.numerator}/${tpl.timeSignature.denominator}",
                              style: TextStyle(
                                color: palette.textMutedColor,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => _applyTemplate(tpl),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.primaryAccent,
                          foregroundColor: isDark ? Colors.black : Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          elevation: 0,
                        ),
                        child: const Text(
                          "Cargar",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        Text(
          "Partituras Pregrabadas (Beats de Bajo y Ritmos)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        ...prerecorded.map((pkg) {
          final isSelected = _selectedPrerecordedIds.contains(pkg.id);
          final dragPayload = _resolvePrerecordedDragPayload(pkg, prerecorded);
          return StudioDraggableCard(
            key: ValueKey<String>('prerecorded_draggable_${pkg.id}'),
            payload: dragPayload,
            child: Card(
              margin: const EdgeInsets.only(bottom: 10),
              color: palette.scaffoldBackground,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isSelected
                      ? palette.primaryAccent
                      : palette.primaryAccent.withValues(alpha: 0.35),
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    InkWell(
                      key: ValueKey<String>(
                        'prerecorded_select_toggle_${pkg.id}',
                      ),
                      onTap: () {
                        setState(() {
                          if (isSelected) {
                            _selectedPrerecordedIds.remove(pkg.id);
                          } else {
                            _selectedPrerecordedIds.add(pkg.id);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? palette.primaryAccent
                              : palette.cardBackground,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isSelected
                                ? palette.primaryAccent
                                : palette.surfaceBorderColor,
                          ),
                        ),
                        child: isSelected
                            ? StudioIcon(
                                StudioIconId.uiCloseConfirm,
                                size: 13,
                                color: isDark ? Colors.black : Colors.white,
                                tintCustomAsset: true,
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.primaryAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: StudioIcon(
                        StudioIconId.moduleSpectrogram,
                        color: palette.primaryAccent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pkg.title,
                            style: TextStyle(
                              color: palette.textColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            "${pkg.defaultBpm} BPM • ${pkg.initialTimeSignature} • Bajo en Clave de Fa + Grand Staff",
                            style: TextStyle(
                              color: palette.textMutedColor,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      key: Key('prerecorded_load_${pkg.id}'),
                      onPressed: () {
                        widget.viewModel.addSongPackage(pkg);
                        widget.viewModel.loadSongPackage(pkg);
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primaryAccent,
                        foregroundColor: isDark ? Colors.black : Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        "Usar Beat",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        Text(
          "Catálogo Alejandría (Arrastrable y Selección en Lote)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        AlexandriaSongCatalogList(
          presets: AlexandriaLibraryCatalog.presets,
          onSelectPreset: (preset) {
            setState(() {
              _titleController.text = preset.title;
              _composerController.text = 'Alejandría • ${preset.genre}';
              _bpm = preset.bpm.round().clamp(40, 220);
              _selectedTab = 0;
            });
          },
        ),
      ],
    );
  }

  Widget _buildQuickNoteKeypad(TunnerThemePalette palette) {
    final notes = ['Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Si', 'R'];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.scaffoldBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.surfaceBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Selectores de Octava, Alteración y Duración
          Row(
            children: [
              // Octava (rango completo 0..8)
              Text(
                "Octava:",
                style: TextStyle(color: palette.textMutedColor, fontSize: 11),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final oct in [0, 1, 2, 3, 4, 5, 6, 7, 8])
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ChoiceChip(
                            label: Text(
                              "$oct",
                              style: const TextStyle(fontSize: 10),
                            ),
                            selected: _selectedOctave == oct,
                            onSelected: (_) =>
                                setState(() => _selectedOctave = oct),
                            selectedColor: palette.primaryAccent,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Alteración
              for (final acc in ['', '#', 'b'])
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: ChoiceChip(
                    label: Text(
                      acc.isEmpty ? "Natural" : acc,
                      style: const TextStyle(fontSize: 10),
                    ),
                    selected: _selectedAccidental == acc,
                    onSelected: (_) =>
                        setState(() => _selectedAccidental = acc),
                    selectedColor: palette.primaryAccent,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),

          // Duraciones (Figuras)
          Row(
            children: [
              Text(
                "Figura:",
                style: TextStyle(color: palette.textMutedColor, fontSize: 11),
              ),
              const SizedBox(width: 4),
              _buildDurationChip("Negra (1/4)", 4, palette),
              const SizedBox(width: 4),
              _buildDurationChip("Blanca (1/2)", 8, palette),
              const SizedBox(width: 4),
              _buildDurationChip("Corchea (1/8)", 2, palette),
              const SizedBox(width: 4),
              _buildDurationChip("Redonda (1)", 16, palette),
            ],
          ),
          const SizedBox(height: 8),

          // Teclado de notas
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final n in notes)
                ElevatedButton(
                  onPressed: () => _appendNote(n),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: n == 'R'
                        ? palette.surfaceBorderColor
                        : palette.cardBackground,
                    foregroundColor: palette.textColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    elevation: 0,
                    side: BorderSide(color: palette.surfaceBorderColor),
                  ),
                  child: Text(
                    n == 'R' ? 'Silencio' : n,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: n == 'R'
                          ? palette.textMutedColor
                          : palette.textColor,
                    ),
                  ),
                ),
              ElevatedButton.icon(
                onPressed: _appendBar,
                icon: const StudioIcon(
                  StudioIconId.moduleScoreEditor,
                  size: 14,
                  tintCustomAsset: true,
                ),
                label: const Text("| Compás", style: TextStyle(fontSize: 11)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.cardBackground,
                  foregroundColor: palette.primaryAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: BorderSide(color: palette.surfaceBorderColor),
                  elevation: 0,
                ),
              ),
              IconButton(
                icon: StudioIcon(
                  StudioIconId.uiCloseConfirm,
                  tintCustomAsset: true,
                  size: 16,
                  color: palette.textMutedColor,
                ),
                onPressed: _backspaceNote,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDurationChip(
    String label,
    int ticks,
    TunnerThemePalette palette,
  ) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 10)),
      selected: _selectedDuration == ticks,
      onSelected: (_) => setState(() => _selectedDuration = ticks),
      selectedColor: palette.primaryAccent,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildLayerFilterChip(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
    TunnerThemePalette palette,
  ) {
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: value,
      onSelected: onChanged,
      selectedColor: palette.primaryAccent.withValues(alpha: 0.25),
      checkmarkColor: palette.primaryAccent,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: value ? palette.primaryAccent : palette.surfaceBorderColor,
        ),
      ),
    );
  }

  Widget _buildStatMetric(
    String label,
    String value,
    TunnerThemePalette palette,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: palette.primaryAccent,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(color: palette.textMutedColor, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required TunnerThemePalette palette,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textMutedColor, fontSize: 11),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          style: TextStyle(color: palette.textColor, fontSize: 12),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: palette.textMutedColor.withValues(alpha: 0.6),
              fontSize: 12,
            ),
            filled: true,
            fillColor: palette.scaffoldBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.primaryAccent),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMinusOneTab(TunnerThemePalette palette, bool isDark) {
    return AnimatedBuilder(
      animation: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final package = vm.activePackage;
        final isMinusOne = vm.isMinusOneActive;
        final session = vm.activeMinusOneSession;
        final userTrackId =
            vm.minusOneUserTrackId ??
            (package.tracks.isNotEmpty ? package.tracks.first.id : '');
        final guideVolume = session?.guideTrackVolume ?? 0.0;
        final isPlaying = vm.isMetronomePlaying;

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header descriptivo
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.scaffoldBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.surfaceBorderColor),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.primaryAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: StudioIcon(
                        StudioIconId.moduleScoreSheet,
                        tintCustomAsset: true,
                        color: palette.primaryAccent,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Ensamble Virtual Minus-One",
                            style: TextStyle(
                              color: palette.textColor,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Silencia tu instrumento en la obra y practica sobre el acompañamiento con evaluación en vivo.",
                            style: TextStyle(
                              color: palette.textMutedColor,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Switch maestro Minus-One
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.scaffoldBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isMinusOne
                        ? palette.primaryAccent.withValues(alpha: 0.5)
                        : palette.surfaceBorderColor,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Modo Minus-One",
                          style: TextStyle(
                            color: palette.textColor,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          isMinusOne
                              ? "Pista de instrumento silenciada"
                              : "Todas las pistas audibles",
                          style: TextStyle(
                            color: isMinusOne
                                ? palette.primaryAccent
                                : palette.textMutedColor,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    Switch(
                      key: const Key('minus_one_mode_switch'),
                      value: isMinusOne,
                      activeThumbColor: palette.primaryAccent,
                      onChanged: (_) {
                        vm.toggleMinusOneMode(targetTrackId: userTrackId);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Selector de pista de instrumento
              Text(
                "Pista de tu Instrumento a Silenciar:",
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              if (package.tracks.isEmpty)
                Text(
                  "No hay pistas detectadas en el arreglo.",
                  style: TextStyle(color: palette.textMutedColor, fontSize: 11),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: package.tracks.map((track) {
                    final isSelected = track.id == userTrackId;
                    return ChoiceChip(
                      key: Key('minus_one_track_chip_${track.id}'),
                      label: Text(track.title),
                      selected: isSelected,
                      selectedColor: palette.primaryAccent,
                      backgroundColor: palette.scaffoldBackground,
                      labelStyle: TextStyle(
                        color: isSelected
                            ? (isDark ? Colors.black : Colors.white)
                            : palette.textColor,
                        fontSize: 11,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      onSelected: (_) {
                        vm.setMinusOneUserTrack(track.id);
                      },
                    );
                  }).toList(),
                ),
              const SizedBox(height: 14),

              // Control de ganancia pista guía
              Text(
                "Volumen Pista Guía Solista: ${(guideVolume * 100).toInt()}%",
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                guideVolume <= 0.0
                    ? "Silencio total (0%): práctica como solista puro."
                    : "Pista atenuada (${(guideVolume * 100).toInt()}%): sirve como referencia auditiva.",
                style: TextStyle(color: palette.textMutedColor, fontSize: 10),
              ),
              Slider(
                key: const Key('minus_one_guide_volume_slider'),
                value: guideVolume.clamp(0.0, 0.40),
                min: 0.0,
                max: 0.40,
                divisions: 8,
                activeColor: palette.primaryAccent,
                inactiveColor: palette.surfaceBorderColor,
                onChanged: (val) {
                  vm.setMinusOneGuideVolume(val);
                },
              ),
              const SizedBox(height: 12),

              // Métricas de desempeño en vivo
              if (session != null && session.evaluations.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.scaffoldBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.surfaceBorderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Evaluación Acústica en Vivo",
                            style: TextStyle(
                              color: palette.textColor,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.primaryAccent.withValues(
                                alpha: 0.2,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "Grado ${session.sessionGrade}",
                              style: TextStyle(
                                color: palette.primaryAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildMinusOneMetric(
                            "Aciertos",
                            "${session.hitNotesCount}/${session.totalNotesEvaluated}",
                            palette,
                          ),
                          _buildMinusOneMetric(
                            "Afinación",
                            "±${session.averageCentsDeviation.toStringAsFixed(1)}c",
                            palette,
                          ),
                          _buildMinusOneMetric(
                            "On-Time",
                            "${session.onTimeCount}",
                            palette,
                          ),
                          _buildMinusOneMetric(
                            "Rushing",
                            "${session.rushingCount}",
                            palette,
                          ),
                          _buildMinusOneMetric(
                            "Dragging",
                            "${session.draggingCount}",
                            palette,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Botón de Inicio / Detención de Práctica
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('start_minus_one_practice_btn'),
                  onPressed: () {
                    vm.toggleMetronome();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isPlaying
                        ? Colors.redAccent
                        : palette.primaryAccent,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: StudioIcon(
                    isPlaying
                        ? StudioIconId.transportStop
                        : StudioIconId.transportPlay,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    isPlaying
                        ? "Detener Práctica"
                        : "Iniciar Práctica Minus-One",
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMinusOneMetric(
    String label,
    String value,
    TunnerThemePalette palette,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: palette.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(color: palette.textMutedColor, fontSize: 10),
        ),
      ],
    );
  }
}
