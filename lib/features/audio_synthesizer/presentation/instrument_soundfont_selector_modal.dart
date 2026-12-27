import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../domain/sf2/i_soundfont_synthesizer_service.dart';
import '../domain/sf2/sf2_models.dart';
import 'soundfont_preview_strip.dart';
import 'soundfont_reset_confirm_dialog.dart';

/// Modal bottom sheet para explorar y seleccionar timbres acústicos SoundFont SF2
/// y probar su afinación con retorno auditivo inmediato.
class InstrumentSoundFontSelectorModal extends StatefulWidget {
  final ISoundFontSynthesizerService synthService;
  final IPlatformFileGateway? fileGateway;
  final void Function(int patch, String name)? onInstrumentSelected;
  final void Function(Uint8List wavBytes)? onPlayPreviewWav;

  const InstrumentSoundFontSelectorModal({
    super.key,
    required this.synthService,
    this.fileGateway,
    this.onInstrumentSelected,
    this.onPlayPreviewWav,
  });

  static Future<void> show(
    BuildContext context, {
    required ISoundFontSynthesizerService synthService,
    IPlatformFileGateway? fileGateway,
    void Function(int patch, String name)? onInstrumentSelected,
    void Function(Uint8List wavBytes)? onPlayPreviewWav,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: StudioThemeScope.tokensOf(context).panelBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => InstrumentSoundFontSelectorModal(
        synthService: synthService,
        fileGateway: fileGateway,
        onInstrumentSelected: onInstrumentSelected,
        onPlayPreviewWav: onPlayPreviewWav,
      ),
    );
  }

  @override
  State<InstrumentSoundFontSelectorModal> createState() =>
      _InstrumentSoundFontSelectorModalState();
}

class _InstrumentSoundFontSelectorModalState
    extends State<InstrumentSoundFontSelectorModal> {
  late int _selectedPatch;
  int _previewMidiPitch = 60; // C4
  bool _isSynthesizing = false;
  bool _isLoadingSoundFont = false;
  String? _loadedSoundFontFileName;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedPatch = widget.synthService.activePatch;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _activeBankLabel {
    final loaded = _loadedSoundFontFileName?.trim();
    if (loaded != null && loaded.isNotEmpty) {
      return loaded;
    }
    final soundFontName = widget.synthService.activeSoundFont.soundFontName
        .trim();
    if (soundFontName.isEmpty ||
        soundFontName == 'Tunner Procedural Essentials' ||
        soundFontName == 'SoundFont Memory Bank') {
      return 'Banco Integrado';
    }
    return soundFontName;
  }

  bool get _isBuiltInBank => _activeBankLabel == 'Banco Integrado';

  List<Sf2Preset> _filterPresets(List<Sf2Preset> presets) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return presets;
    return presets
        .where((preset) {
          final nameMatch = preset.name.toLowerCase().contains(query);
          final patchStr = '${preset.patch}';
          final patchHashStr = '#$patchStr';
          final bankPatchStr = '${preset.bank}:$patchStr';
          return nameMatch ||
              patchStr.contains(query) ||
              patchHashStr.contains(query) ||
              bankPatchStr.contains(query);
        })
        .toList(growable: false);
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  void _showFeedbackSnackBar(String message, {required Color accentColor}) {
    final tokens = StudioThemeScope.tokensOf(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: tokens.elevatedSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: accentColor),
        ),
        behavior: SnackBarBehavior.floating,
        content: Text(
          message,
          style: TextStyle(color: tokens.textPrimary, fontSize: 13),
        ),
      ),
    );
  }

  StudioIconId _iconForPatch(int patch) {
    switch (patch) {
      case 0:
        return StudioIconId.modulePianoRoll;
      case 73:
        return StudioIconId.moduleDrone;
      case 40:
      case 42:
        return StudioIconId.fileMusicXmlMidi;
      case 24:
        return StudioIconId.fileMusicXmlMidi;
      case 25:
        return StudioIconId.moduleDjConsole;
      case 27:
        return StudioIconId.uiAutomations;
      case 33:
        return StudioIconId.audioVolumeOn;
      default:
        return StudioIconId.moduleSpectrogram;
    }
  }

  void _previewNote(int midiPitch) {
    setState(() {
      _previewMidiPitch = midiPitch;
      _isSynthesizing = true;
    });

    final wavBytes = widget.synthService.synthesizeNoteWav(
      midiPitch: midiPitch,
      durationSeconds: 0.8,
    );
    if (wavBytes.isNotEmpty) {
      widget.onPlayPreviewWav?.call(wavBytes);
    }

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() => _isSynthesizing = false);
      }
    });
  }

  Future<void> _pickAndLoadSoundFont() async {
    if (_isLoadingSoundFont) return;
    final gateway = widget.fileGateway;
    if (gateway == null) {
      if (mounted) {
        final tokens = StudioThemeScope.tokensOf(context);
        _showFeedbackSnackBar(
          'Gateway de archivos no inyectado para cargar .sf2.',
          accentColor: tokens.accentWarning,
        );
      }
      return;
    }
    setState(() => _isLoadingSoundFont = true);
    try {
      final picked = await gateway.pickFile(allowedExtensions: const ['sf2']);
      if (picked != null) {
        Uint8List? bytes = picked.bytes;
        if ((bytes == null || bytes.isEmpty) &&
            picked.path != null &&
            picked.path!.isNotEmpty &&
            gateway is IStudioFileBytesReader) {
          bytes = await (gateway as IStudioFileBytesReader).readFileBytes(
            picked.path!,
          );
        }
        if (bytes == null || bytes.isEmpty) {
          if (mounted) {
            final tokens = StudioThemeScope.tokensOf(context);
            _showFeedbackSnackBar(
              'No se pudieron leer los bytes del SoundFont.',
              accentColor: tokens.accentDanger,
            );
          }
          return;
        }

        // Parseo en Isolate secundario: el hilo de UI sigue animando el
        // indicador de progreso durante la carga de bancos grandes.
        await widget.synthService.loadSoundFontFromBytesAsync(bytes);
        if (mounted) {
          final tokens = StudioThemeScope.tokensOf(context);
          setState(() {
            _loadedSoundFontFileName = picked.name;
            _selectedPatch = widget.synthService.activePatch;
          });
          _showFeedbackSnackBar(
            'SoundFont cargado (${widget.synthService.availablePresets.length} presets)',
            accentColor: tokens.accentSuccess,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        final tokens = StudioThemeScope.tokensOf(context);
        _showFeedbackSnackBar(
          'Error al cargar SoundFont: $e',
          accentColor: tokens.accentDanger,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingSoundFont = false);
      }
    }
  }

  Future<void> _confirmAndResetBank() async {
    if (_isLoadingSoundFont) return;
    final confirmed = await showSoundFontResetConfirmDialog(context);
    if (confirmed && mounted) {
      widget.synthService.resetToEssentialsBank();
      setState(() {
        _loadedSoundFontFileName = null;
        _selectedPatch = widget.synthService.activePatch;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final allPresets = widget.synthService.availablePresets;
    final filteredPresets = _filterPresets(allPresets);
    final mediaQuery = MediaQuery.of(context);
    final bottomInset = mediaQuery.viewInsets.bottom;
    final availableHeight = (mediaQuery.size.height - bottomInset).clamp(
      220.0,
      mediaQuery.size.height,
    );
    final maxModalHeight = availableHeight * 0.85;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxModalHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(tokens),
              const SizedBox(height: 12),
              _buildActiveBankPill(tokens, allPresets.length),
              const SizedBox(height: 10),
              _buildActionsRow(tokens),
              if (_isLoadingSoundFont) ..._buildLoadingIndicator(tokens),
              const SizedBox(height: 10),
              _buildSearchField(tokens),
              const SizedBox(height: 10),
              _buildPresetListArea(tokens, allPresets, filteredPresets),
              const SizedBox(height: 14),
              SoundFontPreviewStrip(
                selectedPatch: _selectedPatch,
                activeMidiPitch: _previewMidiPitch,
                isSynthesizing: _isSynthesizing,
                onPreviewPitch: _previewNote,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(StudioDesignTokens tokens) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tokens.accentPrimary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: StudioIcon(
                  StudioIconId.modulePianoRoll,
                  color: tokens.accentPrimary,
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
                      'Timbres Acústicos SoundFont',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Motor SF2 Wavetable en Pure Dart',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: tokens.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: StudioIcon(
            StudioIconId.uiCloseConfirm,
            color: tokens.textMuted,
            tintCustomAsset: true,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildActiveBankPill(StudioDesignTokens tokens, int presetCount) {
    final isBuiltIn = _isBuiltInBank;
    final pillAccent = isBuiltIn ? tokens.textSecondary : tokens.accentPrimary;

    return Container(
      key: const Key('sf2_active_bank_pill'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.elevatedSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isBuiltIn
              ? tokens.borderHairline
              : tokens.accentPrimary.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StudioIcon(
            StudioIconId.filePreset,
            size: 14,
            color: pillAccent,
            tintCustomAsset: true,
          ),
          const SizedBox(width: 6),
          Text(
            'Banco:',
            style: TextStyle(color: tokens.textMuted, fontSize: 12),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              _activeBankLabel,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isBuiltIn ? tokens.textPrimary : tokens.accentPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '($presetCount)',
            style: TextStyle(color: tokens.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildActionsRow(StudioDesignTokens tokens) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            'Instrumentos Disponibles:',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              key: const Key('load_external_sf2_btn'),
              onPressed: _isLoadingSoundFont ? null : _pickAndLoadSoundFont,
              icon: StudioIcon(
                StudioIconId.fileOpen,
                size: 16,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              label: Text(
                'Cargar .SF2',
                style: TextStyle(color: tokens.accentPrimary, fontSize: 12),
              ),
            ),
            IconButton(
              key: const Key('reset_sf2_essentials_btn'),
              tooltip: 'Restablecer banco por defecto',
              icon: StudioIcon(
                StudioIconId.uiPower,
                size: 16,
                color: tokens.textMuted,
                tintCustomAsset: true,
              ),
              onPressed: _isLoadingSoundFont ? null : _confirmAndResetBank,
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildLoadingIndicator(StudioDesignTokens tokens) {
    return [
      LinearProgressIndicator(
        key: const Key('sf2_loading_progress'),
        color: tokens.accentPrimary,
        backgroundColor: tokens.borderSubtle,
        minHeight: 3,
      ),
      const SizedBox(height: 4),
      Text(
        'Procesando SoundFont en segundo plano...',
        key: const Key('sf2_loading_label'),
        style: TextStyle(color: tokens.textMuted, fontSize: 11),
      ),
    ];
  }

  Widget _buildSearchField(StudioDesignTokens tokens) {
    return TextField(
      key: const Key('sf2_preset_search_field'),
      controller: _searchController,
      onChanged: (value) => setState(() => _searchQuery = value),
      style: TextStyle(color: tokens.textPrimary, fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Buscar preset por nombre o número (#)...',
        hintStyle: TextStyle(color: tokens.textMuted, fontSize: 13),
        // El campo impone 48x48 a este hueco; centrado, el icono sigue midiendo 18.
        prefixIcon: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: StudioIcon(
            StudioIconId.uiSearch,
            size: 18,
            color: tokens.textMuted,
            tintCustomAsset: true,
          ),
        ),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                key: const Key('sf2_preset_search_clear_btn'),
                tooltip: 'Limpiar búsqueda',
                icon: StudioIcon(
                  StudioIconId.uiClose,
                  size: 18,
                  color: tokens.textMuted,
                  tintCustomAsset: true,
                ),
                onPressed: _clearSearch,
              )
            : null,
        filled: true,
        fillColor: tokens.inputSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.borderFocus, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildPresetListArea(
    StudioDesignTokens tokens,
    List<Sf2Preset> allPresets,
    List<Sf2Preset> filteredPresets,
  ) {
    if (filteredPresets.isEmpty) {
      final message = allPresets.isEmpty
          ? 'No hay instrumentos disponibles en este banco.'
          : 'Sin resultados para "$_searchQuery".';
      return Container(
        key: const Key('sf2_empty_presets_state'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        decoration: BoxDecoration(
          color: tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.textSecondary, fontSize: 13),
            ),
            if (_searchQuery.isNotEmpty) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: _clearSearch,
                child: Text(
                  'Limpiar búsqueda',
                  style: TextStyle(color: tokens.accentPrimary),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Flexible(
      child: ListView.separated(
        key: const Key('sf2_presets_list'),
        itemCount: filteredPresets.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final preset = filteredPresets[index];
          final isSelected = preset.patch == _selectedPatch;

          return ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: isSelected
                    ? tokens.accentPrimary
                    : tokens.borderHairline,
                width: isSelected ? 1.5 : 1.0,
              ),
            ),
            tileColor: isSelected
                ? tokens.accentPrimary.withValues(alpha: 0.12)
                : tokens.elevatedSurface,
            leading: StudioIcon(
              _iconForPatch(preset.patch),
              color: isSelected ? tokens.accentPrimary : tokens.textSecondary,
              tintCustomAsset: true,
            ),
            title: Text(
              preset.name,
              style: TextStyle(
                color: isSelected ? tokens.accentPrimary : tokens.textPrimary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            subtitle: Text(
              'General MIDI Patch #${preset.patch}',
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
            trailing: isSelected
                ? StudioIcon(
                    StudioIconId.uiLock,
                    color: tokens.accentPrimary,
                    tintCustomAsset: true,
                  )
                : null,
            onTap: () {
              setState(() => _selectedPatch = preset.patch);
              widget.synthService.selectPatch(preset.patch);
              widget.onInstrumentSelected?.call(preset.patch, preset.name);
              _previewNote(_previewMidiPitch);
            },
          );
        },
      ),
    );
  }
}
