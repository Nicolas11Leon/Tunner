import 'package:flutter/material.dart';

import 'media_vault_viewmodel.dart';

class MediaVaultOverdubControls extends StatelessWidget {
  final MediaVaultViewModel viewModel;

  const MediaVaultOverdubControls({super.key, required this.viewModel});

  Future<void> _calibrate(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Calibrar retorno de audio'),
        content: const Text(
          'Conecta una salida de línea a la entrada seleccionada con un nivel '
          'moderado. Selecciona dispositivos concretos en la matriz de audio. '
          'Se reproducirá una señal breve para medir el retardo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Medir retorno'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await viewModel.calibrateOverdub();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!viewModel.overdubAvailable) return const SizedBox.shrink();
    final enabled = !viewModel.overdubBusy && !viewModel.isPlaying;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<int>(
          value: viewModel.overdubCountInBars,
          hint: const Text('Conteo'),
          items: const [
            DropdownMenuItem(value: 0, child: Text('Sin conteo')),
            DropdownMenuItem(value: 1, child: Text('Conteo: 1 compás')),
            DropdownMenuItem(value: 2, child: Text('Conteo: 2 compases')),
          ],
          onChanged: enabled && !viewModel.overdubTaking
              ? (value) {
                  if (value != null) viewModel.setOverdubCountInBars(value);
                }
              : null,
        ),
        TextButton(
          onPressed: enabled && !viewModel.overdubTaking
              ? () => _calibrate(context)
              : null,
          child: const Text('Calibrar retorno'),
        ),
        TextButton(
          onPressed: viewModel.overdubTaking
              ? viewModel.stopOverdub
              : enabled
              ? viewModel.startOverdub
              : null,
          child: Text(
            viewModel.overdubCountingIn
                ? 'Cancelar conteo'
                : viewModel.overdubTaking
                ? 'Guardar toma'
                : 'Grabar toma',
          ),
        ),
      ],
    );
  }
}
