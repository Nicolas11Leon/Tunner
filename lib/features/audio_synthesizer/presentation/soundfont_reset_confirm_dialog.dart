import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';

/// Muestra un diálogo de confirmación antes de descartar el SoundFont externo
/// activo y restaurar el banco integrado por defecto.
Future<bool> showSoundFontResetConfirmDialog(BuildContext context) async {
  final tokens = StudioThemeScope.tokensOf(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('reset_sf2_confirm_dialog'),
      backgroundColor: tokens.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.borderHairline),
      ),
      title: Text(
        'Restaurar banco integrado',
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Text(
        '¿Deseas restablecer el banco por defecto? Se descartará el SoundFont externo activo.',
        style: TextStyle(color: tokens.textSecondary, fontSize: 13),
      ),
      actions: [
        TextButton(
          key: const Key('reset_sf2_cancel_btn'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(
            'Cancelar',
            style: TextStyle(color: tokens.textSecondary),
          ),
        ),
        ElevatedButton(
          key: const Key('reset_sf2_confirm_btn'),
          style: ElevatedButton.styleFrom(
            backgroundColor: tokens.accentPrimary,
            foregroundColor: tokens.textOnAccent,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Restablecer'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
