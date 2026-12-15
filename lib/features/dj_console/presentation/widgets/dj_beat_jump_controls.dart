import 'package:flutter/material.dart';

import '../../../../core/design_system/studio_design_system.dart';

/// Controles de salto con una distancia independiente para cada deck.
class DjBeatJumpControls extends StatefulWidget {
  final String deckId;
  final ValueChanged<double> onJump;

  const DjBeatJumpControls({
    super.key,
    required this.deckId,
    required this.onJump,
  });

  @override
  State<DjBeatJumpControls> createState() => _DjBeatJumpControlsState();
}

class _DjBeatJumpControlsState extends State<DjBeatJumpControls> {
  int _beats = 4;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: Key('deck_${widget.deckId}_jump_back_btn'),
          tooltip: 'Beat Jump -$_beats',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          icon: const StudioIcon(
            StudioIconId.transportRewind,
            size: 15,
            color: Colors.white70,
            tintCustomAsset: true,
          ),
          onPressed: () => widget.onJump(-_beats.toDouble()),
        ),
        DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: Key('deck_${widget.deckId}_jump_beats'),
            value: _beats,
            isDense: true,
            dropdownColor: Colors.grey.shade900,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
            items: [
              for (final beats in const [1, 4, 8, 16])
                DropdownMenuItem(value: beats, child: Text('$beats')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _beats = value);
            },
          ),
        ),
        IconButton(
          key: Key('deck_${widget.deckId}_jump_fwd_btn'),
          tooltip: 'Beat Jump +$_beats',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          icon: const StudioIcon(
            StudioIconId.transportForward,
            size: 15,
            color: Colors.white70,
            tintCustomAsset: true,
          ),
          onPressed: () => widget.onJump(_beats.toDouble()),
        ),
      ],
    );
  }
}
