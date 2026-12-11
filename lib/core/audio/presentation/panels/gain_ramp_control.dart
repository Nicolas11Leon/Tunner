import 'package:flutter/material.dart';

import '../../domain/gain_ramp_preferences.dart';
import '../../domain/i_studio_audio_device_matrix_service.dart';

/// Envía un cambio al soltar el control y permite reintentar una escritura fallida.
class GainRampControl extends StatefulWidget {
  final IStudioAudioDeviceMatrixService matrixService;
  final int milliseconds;

  const GainRampControl({
    super.key,
    required this.matrixService,
    required this.milliseconds,
  });

  @override
  State<GainRampControl> createState() => _GainRampControlState();
}

class _GainRampControlState extends State<GainRampControl> {
  int? _preview;
  bool _saving = false;
  String? _error;
  int? _retryMs;

  Future<void> _commit(double value) async {
    setState(() {
      _saving = true;
      _error = null;
      _retryMs = value.round();
    });
    try {
      await widget.matrixService.setGainRampMs(value.round());
    } on StateError {
      _error = 'No se pudo aplicar el cambio al motor de audio.';
    } catch (_) {
      _error = 'El cambio está activo pero no se pudo guardar.';
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _preview = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = _preview ?? widget.milliseconds;
    final enabled = !_saving && widget.matrixService.canSetGainRamp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Transición de ganancia y silencio · $value ms'),
        Slider(
          key: const Key('gain_ramp_duration'),
          value: value.toDouble(),
          min: GainRampPreferences.minMs.toDouble(),
          max: GainRampPreferences.maxMs.toDouble(),
          divisions: GainRampPreferences.maxMs - GainRampPreferences.minMs,
          semanticFormatterCallback: (val) => '${val.round()} milisegundos',
          onChanged: enabled
              ? (val) => setState(() => _preview = val.round())
              : null,
          onChangeEnd: enabled ? _commit : null,
        ),
        if (_error != null)
          TextButton(
            onPressed: enabled ? () => _commit(_retryMs!.toDouble()) : null,
            child: Text('$_error Reintentar'),
          )
        else if (!widget.matrixService.canSetGainRamp)
          const Text('Este ajuste requiere el motor de audio nativo.'),
      ],
    );
  }
}
