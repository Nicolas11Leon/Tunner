part of 'song_decomposer_modal.dart';

abstract class _SongDecomposerStateBase extends State<SongDecomposerModal> {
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

  static const List<TimeSignature> _supportedEditorTimeSignatures = [
    TimeSignature.commonTime44,
    TimeSignature.waltzTime34,
    TimeSignature.marchTime24,
    TimeSignature.compoundTime68,
  ];

  void _applyTemplate(SongDecompositionTemplate template) {
    setState(() {
      _titleController.text = template.title;
      _composerController.text = template.composer;
      _bpm = template.bpm;
      _timeSignature = template.timeSignature;
      _notationController.text = template.melodyNotation;
      _selectedTab = 0;
    });

    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text("Plantilla '${template.title}' cargada en el editor."),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _applyAlexandriaPreset(AlexandriaSongPreset preset) {
    final serialized = ScoreNotationSerializer.serializeAlexandriaPreset(
      preset,
    );
    setState(() {
      _titleController.text = preset.title;
      _composerController.text = 'Alejandría • ${preset.genre}';
      _bpm = serialized.bpm;
      if (_supportedEditorTimeSignatures.contains(serialized.timeSignature)) {
        _timeSignature = serialized.timeSignature;
      }
      if (serialized.notation.isNotEmpty) {
        _notationController.text = serialized.notation;
      }
      _selectedTab = 0;
    });

    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          "Obra de Alejandría '${preset.title}' cargada en el editor.",
        ),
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
    final serializedNotation = ScoreNotationSerializer.serializeMeasures(
      score.measures,
    );

    setState(() {
      _titleController.text = customTitle ?? score.title;
      if (customComposer != null && customComposer.isNotEmpty) {
        _composerController.text = customComposer;
      }
      _bpm = (customBpm ?? score.baseBpm).clamp(40, 220);
      if (score.measures.isNotEmpty &&
          _supportedEditorTimeSignatures.contains(
            score.measures.first.timeSignature,
          )) {
        _timeSignature = score.measures.first.timeSignature;
      }
      if (serializedNotation.isNotEmpty) {
        _notationController.text = serializedNotation;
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
}
