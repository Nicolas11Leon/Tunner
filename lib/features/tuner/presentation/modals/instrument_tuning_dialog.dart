import 'package:flutter/material.dart';

import '../../../../core/design_system/atoms/studio_icon.dart';
import '../../../../core/design_system/domain/studio_icon_catalog.dart';

import '../../domain/instrument_tuning_catalog.dart';

/// Plays individual concert pitches using the tuner's local synthesizer.
class InstrumentTuningDialog extends StatefulWidget {
  final String profileId;
  final String instrumentName;
  final double referencePitch;
  final Future<void> Function(int) onPlay;

  const InstrumentTuningDialog({
    super.key,
    required this.profileId,
    required this.instrumentName,
    required this.referencePitch,
    required this.onPlay,
  });

  static Future<void> show(
    BuildContext context, {
    required String profileId,
    required String instrumentName,
    required double referencePitch,
    required Future<void> Function(int) onPlay,
    required Future<void> Function() onStop,
  }) async {
    var played = false;
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => InstrumentTuningDialog(
          profileId: profileId,
          instrumentName: instrumentName,
          referencePitch: referencePitch,
          onPlay: (note) {
            played = true;
            return onPlay(note);
          },
        ),
      );
    } finally {
      if (played) await onStop();
    }
  }

  @override
  State<InstrumentTuningDialog> createState() => _InstrumentTuningDialogState();
}

class _InstrumentTuningDialogState extends State<InstrumentTuningDialog> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final tunings = InstrumentTuningCatalog.forProfile(widget.profileId);
    return AlertDialog(
      title: Text('Afinaciones · ${widget.instrumentName}'),
      content: SingleChildScrollView(
        child: tunings.isEmpty
            ? const Text('No hay referencias de cuerdas para este instrumento.')
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButton<int>(
                    isExpanded: true,
                    value: _selected,
                    items: [
                      for (var i = 0; i < tunings.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(tunings[i].name),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _selected = value);
                    },
                  ),
                  for (final note in tunings[_selected].midiNotes)
                    ListTile(
                      title: Text(InstrumentTuning.noteName(note)),
                      subtitle: Text(
                        '${InstrumentTuning.frequency(note, widget.referencePitch).toStringAsFixed(2)} Hz',
                      ),
                      trailing: const StudioIcon(
                        StudioIconId.audioVolumeOn,
                        size: 20,
                        tintCustomAsset: true,
                      ),
                      onTap: () => widget.onPlay(note),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
