import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../tuner/domain/tuning_preset_entity.dart';
import '../../tuner_viewmodel.dart';

class StudioNewTuningPresetDialog extends StatefulWidget {
  final TunerViewModel viewModel;
  final void Function(TuningPresetEntity preset)? onSavePreset;

  const StudioNewTuningPresetDialog({
    super.key,
    required this.viewModel,
    this.onSavePreset,
  });

  @override
  State<StudioNewTuningPresetDialog> createState() =>
      _StudioNewTuningPresetDialogState();
}

class _StudioNewTuningPresetDialogState
    extends State<StudioNewTuningPresetDialog> {
  final TextEditingController _nameCtrl = TextEditingController(
    text: 'Mi Calibración A4',
  );
  double _selectedHz = 440.0;

  @override
  void initState() {
    super.initState();
    _selectedHz = widget.viewModel.referencePitch;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _savePreset() {
    final name = _nameCtrl.text.trim().isEmpty
        ? 'Calibración A4'
        : _nameCtrl.text.trim();
    final preset = TuningPresetEntity(
      id: 'preset_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      referencePitchHz: _selectedHz,
      temperamentId: widget.viewModel.selectedTemperament.id,
      rootKey: widget.viewModel.temperamentRootKey,
      createdAt: DateTime.now(),
    );
    widget.viewModel.saveCustomTuningPreset(preset);
    widget.viewModel.applyTuningPreset(preset);
    widget.onSavePreset?.call(preset);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return Dialog(
      backgroundColor: tokens.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMedium),
        side: BorderSide(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Container(
        width: 380,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                StudioIcon(
                  StudioIconId.filePreset,
                  size: 18,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'NUEVO PRESET DE AFINACIÓN',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiCloseConfirm,
                    size: 16,
                    color: tokens.textMuted,
                    tintCustomAsset: true,
                  ),
                  splashRadius: 14,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Text(
              'Nombre del Preset',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                border: Border.all(
                  color: tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: TextField(
                controller: _nameCtrl,
                style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Ej. Orquestal Viena 443 Hz',
                ),
              ),
            ),
            const SizedBox(height: 14),

            Text(
              'Frecuencia de Concierto A4: ${_selectedHz.toInt()} Hz',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            Slider(
              value: _selectedHz,
              min: 415.0,
              max: 466.0,
              divisions: 51,
              activeColor: tokens.accentPrimary,
              onChanged: (val) => setState(() => _selectedHz = val),
            ),
            const SizedBox(height: 16),

            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.textSecondary,
                    side: BorderSide(color: tokens.borderHairline),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  child: const Text('Cancelar', style: TextStyle(fontSize: 11)),
                ),
                ElevatedButton(
                  onPressed: _savePreset,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accentPrimary,
                    foregroundColor: tokens.textOnAccent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  child: const Text(
                    'Guardar Preset',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
