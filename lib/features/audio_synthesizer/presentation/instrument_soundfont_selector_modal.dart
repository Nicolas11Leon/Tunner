import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../domain/sf2/i_soundfont_synthesizer_service.dart';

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

  @override
  void initState() {
    super.initState();
    _selectedPatch = widget.synthService.activePatch;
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gateway de archivos no inyectado para cargar .sf2.'),
          ),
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
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No se pudieron leer los bytes del SoundFont.'),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
          return;
        }

        // Parseo en Isolate secundario: el hilo de UI sigue animando el
        // indicador de progreso durante la carga de bancos grandes.
        await widget.synthService.loadSoundFontFromBytesAsync(bytes);
        if (mounted) {
          setState(() {
            _selectedPatch = widget.synthService.activePatch;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'SoundFont cargado: ${picked.name} (${widget.synthService.availablePresets.length} presets)',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al cargar SoundFont: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingSoundFont = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = widget.synthService.availablePresets;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.amberAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const StudioIcon(
                      StudioIconId.modulePianoRoll,
                      color: Colors.amberAccent,
                      size: 24,
                      tintCustomAsset: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Timbres Acústicos SoundFont',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Motor SF2 Wavetable en Pure Dart',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
              IconButton(
                icon: const StudioIcon(
                  StudioIconId.uiCloseConfirm,
                  color: Colors.white54,
                  tintCustomAsset: true,
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Instrumentos Disponibles:',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Row(
                children: [
                  TextButton.icon(
                    key: const Key('load_external_sf2_btn'),
                    onPressed: _isLoadingSoundFont
                        ? null
                        : _pickAndLoadSoundFont,
                    icon: const StudioIcon(
                      StudioIconId.fileOpen,
                      size: 16,
                      color: Colors.amberAccent,
                      tintCustomAsset: true,
                    ),
                    label: const Text(
                      'Cargar .SF2',
                      style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                    ),
                  ),
                  IconButton(
                    key: const Key('reset_sf2_essentials_btn'),
                    tooltip: 'Restaurar banco base',
                    icon: const StudioIcon(
                      StudioIconId.uiPower,
                      size: 16,
                      color: Colors.white54,
                      tintCustomAsset: true,
                    ),
                    onPressed: _isLoadingSoundFont
                        ? null
                        : () {
                            widget.synthService.resetToEssentialsBank();
                            setState(() {
                              _selectedPatch = widget.synthService.activePatch;
                            });
                          },
                  ),
                ],
              ),
            ],
          ),
          if (_isLoadingSoundFont) ...[
            const LinearProgressIndicator(
              key: Key('sf2_loading_progress'),
              color: Colors.amberAccent,
              minHeight: 3,
            ),
            const SizedBox(height: 4),
            const Text(
              'Procesando SoundFont en segundo plano...',
              key: Key('sf2_loading_label'),
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
          const SizedBox(height: 12),

          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: presets.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final preset = presets[index];
              final isSelected = preset.patch == _selectedPatch;

              return ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isSelected ? Colors.amberAccent : Colors.white10,
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                tileColor: isSelected
                    ? Colors.amberAccent.withValues(alpha: 0.08)
                    : StudioThemeScope.tokensOf(context).elevatedSurface,
                leading: StudioIcon(
                  _iconForPatch(preset.patch),
                  color: isSelected ? Colors.amberAccent : Colors.white60,
                  tintCustomAsset: true,
                ),
                title: Text(
                  preset.name,
                  style: TextStyle(
                    color: isSelected ? Colors.amberAccent : Colors.white,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  'General MIDI Patch #${preset.patch}',
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
                trailing: isSelected
                    ? const StudioIcon(
                        StudioIconId.uiLock,
                        color: Colors.amberAccent,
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

          const SizedBox(height: 20),
          const Text(
            'Probar Tono con el Instrumento Activo:',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),

          // Mini teclado contextual de prueba
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: _selectedPatch == 33
                  ? [
                      _buildPitchButton(name: 'Mi2 (4ª Cuerda)', midi: 40),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'La2 (3ª Cuerda)', midi: 45),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'Re3 (2ª Cuerda)', midi: 50),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'Sol3 (1ª Cuerda)', midi: 55),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'Do4', midi: 60),
                    ]
                  : (_selectedPatch == 24 ||
                        _selectedPatch == 25 ||
                        _selectedPatch == 27)
                  ? [
                      _buildPitchButton(name: 'Mi2 (6ª)', midi: 40),
                      const SizedBox(width: 6),
                      _buildPitchButton(name: 'La2 (5ª)', midi: 45),
                      const SizedBox(width: 6),
                      _buildPitchButton(name: 'Re3 (4ª)', midi: 50),
                      const SizedBox(width: 6),
                      _buildPitchButton(name: 'Sol3 (3ª)', midi: 55),
                      const SizedBox(width: 6),
                      _buildPitchButton(name: 'Si3 (2ª)', midi: 59),
                      const SizedBox(width: 6),
                      _buildPitchButton(name: 'Mi4 (1ª)', midi: 64),
                    ]
                  : [
                      _buildPitchButton(name: 'Do4', midi: 60),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'Mi4', midi: 64),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'Sol4', midi: 67),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'La4', midi: 69),
                      const SizedBox(width: 8),
                      _buildPitchButton(name: 'Do5', midi: 72),
                    ],
            ),
          ),

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildPitchButton({required String name, required int midi}) {
    final isPlaying = _isSynthesizing && _previewMidiPitch == midi;

    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: isPlaying
            ? Colors.amberAccent
            : StudioThemeScope.tokensOf(context).borderHairline,
        foregroundColor: isPlaying ? Colors.black : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () => _previewNote(midi),
      child: Text(
        name,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }
}
