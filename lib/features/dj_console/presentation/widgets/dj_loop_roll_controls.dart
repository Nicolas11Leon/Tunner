import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/dj_loop_and_slip_engine.dart';
import '../dj_console_view_model.dart';

class DjLoopRollControls extends StatefulWidget {
  final DjConsoleViewModel viewModel;
  final String deckId;
  final double beats;

  const DjLoopRollControls({
    super.key,
    required this.viewModel,
    required this.deckId,
    required this.beats,
  });

  @override
  State<DjLoopRollControls> createState() => _DjLoopRollControlsState();
}

class _DjLoopRollControlsState extends State<DjLoopRollControls> {
  bool _held = false;

  String _label(double beats) {
    if (beats >= 4) {
      return '${(beats / 4).toInt()} compás${beats == 4 ? '' : 'es'}';
    }
    if (beats == 1) return '1 beat';
    if (beats < 1) return '${DjLoopAndSlipEngine.formatBeatLabel(beats)} beat';
    return '${beats.toInt()} beats';
  }

  void _begin() {
    if (_held) return;
    _held = true;
    widget.viewModel.beginLoopRoll(widget.deckId);
  }

  void _end() {
    if (!_held) return;
    _held = false;
    widget.viewModel.endLoopRoll(widget.deckId);
  }

  @override
  void dispose() {
    if (_held) {
      final vm = widget.viewModel;
      final deck = widget.deckId;
      scheduleMicrotask(() => vm.endLoopRoll(deck));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DropdownButtonHideUnderline(
        child: DropdownButton<double>(
          key: Key('deck_${widget.deckId}_loop_size'),
          value: kSupportedLoopBeatFractions.contains(widget.beats)
              ? widget.beats
              : null,
          hint: const Text('Tamaño'),
          isDense: true,
          items: [
            for (final beats in kSupportedLoopBeatFractions)
              DropdownMenuItem(value: beats, child: Text(_label(beats))),
          ],
          onChanged: (value) {
            if (value != null) {
              widget.viewModel.setLoopBeats(widget.deckId, value);
            }
          },
        ),
      ),
      Semantics(
        button: true,
        label: 'Loop Roll Deck ${widget.deckId}',
        child: GestureDetector(
          key: Key('deck_${widget.deckId}_loop_roll'),
          onTapDown: (_) => _begin(),
          onTapUp: (_) => _end(),
          onTapCancel: _end,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            color: widget.viewModel.isLoopRollActive(widget.deckId)
                ? Colors.amber
                : Colors.blueGrey,
            child: const Text(
              'ROLL',
              style: TextStyle(fontSize: 10, color: Colors.white),
            ),
          ),
        ),
      ),
    ],
  );
}
