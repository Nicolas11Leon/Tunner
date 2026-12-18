import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/audio/domain/audio_device_entity.dart';
import '../../../core/audio/domain/audio_profile_preset_entity.dart';
import '../../../core/audio/domain/i_studio_audio_device_matrix_service.dart';
import '../domain/audio_onboarding_store.dart';

/// Abre la guía después del primer frame cuando aún está pendiente.
class AudioOnboardingHost extends StatefulWidget {
  final Widget child;
  const AudioOnboardingHost({super.key, required this.child});

  @override
  State<AudioOnboardingHost> createState() => _AudioOnboardingHostState();
}

class _AudioOnboardingHostState extends State<AudioOnboardingHost> {
  bool _checked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checked) return;
    _checked = true;
    final store = context.read<AudioOnboardingStore?>();
    if (store == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_check(store));
    });
  }

  Future<void> _check(AudioOnboardingStore store) async {
    var completed = false;
    try {
      completed = await store.isCompleted();
    } catch (_) {
      // La guía permite reintentar el guardado si el almacenamiento falla.
    }
    if (mounted && !completed) await AudioOnboardingDialog.show(context);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AudioOnboardingDialog extends StatefulWidget {
  final AudioOnboardingStore store;
  final IStudioAudioDeviceMatrixService matrix;

  const AudioOnboardingDialog({
    super.key,
    required this.store,
    required this.matrix,
  });

  static Future<void> show(BuildContext context) {
    final store = context.read<AudioOnboardingStore>();
    final matrix = context.read<IStudioAudioDeviceMatrixService>();
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AudioOnboardingDialog(store: store, matrix: matrix),
    );
  }

  @override
  State<AudioOnboardingDialog> createState() => _AudioOnboardingDialogState();
}

class _AudioOnboardingDialogState extends State<AudioOnboardingDialog> {
  int _step = 0;
  bool _busy = false;
  String? _error;
  String? _profileId;

  @override
  void initState() {
    super.initState();
    widget.matrix.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.matrix.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool close = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      if (close) {
        Navigator.of(context).pop();
      } else {
        setState(() => _busy = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'No se pudo completar la operación. Inténtalo de nuevo.';
      });
    }
  }

  Widget _devices(
    List<AudioDeviceEntity> available,
    AudioDeviceEntity active,
    Future<void> Function(String) select,
  ) {
    final devices = <String, AudioDeviceEntity>{
      for (final device in available) device.id: device,
    };
    if (devices.isEmpty) devices[active.id] = active;
    return DropdownButton<String>(
      isExpanded: true,
      value: devices.containsKey(active.id) ? active.id : null,
      hint: const Text('Seleccionar dispositivo'),
      items: [
        for (final device in devices.values)
          DropdownMenuItem(value: device.id, child: Text(device.label)),
      ],
      onChanged: _busy
          ? null
          : (id) {
              if (id != null) unawaited(_run(() => select(id)));
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final matrix = widget.matrix.matrix;
    final titles = ['Entrada de audio', 'Salida de audio', 'Perfil de audio'];
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text('Configuración inicial: ${_step + 1} de 3'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: (_step + 1) / 3),
                const SizedBox(height: 16),
                Text(
                  titles[_step],
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (_step == 0) ...[
                  const Text(
                    'Elige el micrófono o la entrada que usarás para practicar.',
                  ),
                  _devices(
                    matrix.availableInputs,
                    matrix.activeInputDevice,
                    widget.matrix.selectInputDevice,
                  ),
                ] else if (_step == 1) ...[
                  const Text('Elige los altavoces o auriculares de salida.'),
                  _devices(
                    matrix.availableOutputs,
                    matrix.activeOutputDevice,
                    widget.matrix.selectOutputDevice,
                  ),
                ] else ...[
                  const Text(
                    'Conserva la configuración actual o aplica un perfil.',
                  ),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: _profileId ?? '',
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Actual')),
                      for (final preset
                          in AudioProfilePresetEntity.builtInPresets)
                        DropdownMenuItem(
                          value: preset.id,
                          child: Text(preset.name),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (id) => setState(() => _profileId = id),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!),
                ],
                if (_busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          if (_error != null)
            TextButton(
              key: const Key('audio_onboarding_continue_without_saving_btn'),
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Continuar sin guardar'),
            ),
          TextButton(
            onPressed: _busy
                ? null
                : () => _run(widget.store.markCompleted, close: true),
            child: const Text('Omitir'),
          ),
          if (_step > 0)
            TextButton(
              onPressed: _busy ? null : () => setState(() => _step--),
              child: const Text('Atrás'),
            ),
          FilledButton(
            onPressed: _busy
                ? null
                : () {
                    if (_step < 2) {
                      setState(() {
                        _step++;
                        _error = null;
                      });
                    } else {
                      unawaited(
                        _run(() async {
                          final id = _profileId;
                          if (id != null && id.isNotEmpty) {
                            final preset = AudioProfilePresetEntity
                                .builtInPresets
                                .firstWhere((item) => item.id == id);
                            await widget.matrix.applyAudioProfilePreset(preset);
                          }
                          await widget.store.markCompleted();
                        }, close: true),
                      );
                    }
                  },
            child: Text(_step == 2 ? 'Finalizar' : 'Siguiente'),
          ),
        ],
      ),
    );
  }
}
