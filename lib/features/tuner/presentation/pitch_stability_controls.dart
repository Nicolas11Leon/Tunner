import 'package:flutter/material.dart';

/// Tiempo de respuesta del filtro posterior a MPM, expresado como constante.
class PitchStabilityControls extends StatelessWidget {
  const PitchStabilityControls({
    super.key,
    required this.valueMs,
    required this.onChanged,
  });
  final double valueMs;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Estabilidad de lectura: ${valueMs.toStringAsFixed(0)} ms'),
        const Text(
          'Más estabilidad retrasa los cambios pequeños. No garantiza una precisión determinada con ruido.',
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final option in const [
              (0.0, 'Directa'),
              (50.0, 'Moderada'),
              (150.0, 'Estable'),
            ])
              ChoiceChip(
                label: Text(option.$2),
                selected: valueMs == option.$1,
                onSelected: (_) => onChanged(option.$1),
              ),
          ],
        ),
        Slider(
          key: const Key('pitch_stability_slider'),
          value: valueMs.clamp(0, 500),
          min: 0,
          max: 500,
          divisions: 50,
          label: '${valueMs.toStringAsFixed(0)} ms',
          onChanged: onChanged,
        ),
      ],
    );
  }
}
