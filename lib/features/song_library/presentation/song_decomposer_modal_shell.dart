part of 'song_decomposer_modal.dart';

mixin _SongDecomposerShell
    on
        _SongDecomposerStateBase,
        _SongDecomposerEditor,
        _SongDecomposerTemplates,
        _SongDecomposerMinusOne {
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
}
