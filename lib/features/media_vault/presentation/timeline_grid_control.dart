import 'package:flutter/material.dart';

import '../domain/timeline_project_entity.dart';

/// Selects the grid resolution and the meter used for bar boundaries.
class TimelineGridControl extends StatelessWidget {
  const TimelineGridControl({
    super.key,
    required this.timeline,
    required this.onModeChanged,
    required this.onMeterChanged,
  });

  final TimelineProjectEntity timeline;
  final ValueChanged<TimelineGridMode> onModeChanged;
  final void Function(int, int) onMeterChanged;

  static const _meters = [
    (2, 4),
    (3, 4),
    (4, 4),
    (5, 4),
    (6, 8),
    (9, 8),
    (12, 8),
  ];
  static const _labels = {
    TimelineGridMode.bar: 'Compás',
    TimelineGridMode.beat: 'Negra',
    TimelineGridMode.free: 'Libre',
  };

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PopupMenuButton<TimelineGridMode>(
        tooltip: 'Resolución de rejilla',
        initialValue: timeline.gridMode,
        onSelected: onModeChanged,
        itemBuilder: (_) => [
          for (final mode in TimelineGridMode.values)
            PopupMenuItem(value: mode, child: Text(_labels[mode]!)),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text('Rejilla: ${_labels[timeline.gridMode]}'),
        ),
      ),
      PopupMenuButton<(int, int)>(
        tooltip: 'Métrica del proyecto',
        initialValue: (timeline.meterNumerator, timeline.meterDenominator),
        onSelected: (meter) => onMeterChanged(meter.$1, meter.$2),
        itemBuilder: (_) => [
          for (final meter in _meters)
            PopupMenuItem(value: meter, child: Text('${meter.$1}/${meter.$2}')),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            '${timeline.meterNumerator}/${timeline.meterDenominator}',
          ),
        ),
      ),
    ],
  );
}
