import 'package:flutter/material.dart';

import '../domain/dj_beatgrid.dart';
import 'dj_console_view_model.dart';

Future<void> showDjBeatGridEditor(
  BuildContext context,
  DjConsoleViewModel vm,
  String deckId,
) async {
  final deck = deckId == 'A' ? vm.deckA : vm.deckB;
  final result = await showDialog<DjBeatGrid>(
    context: context,
    builder: (_) => _BeatGridDialog(
      initial: deck.beatGrid,
      positionMs: () => (deckId == 'A' ? vm.deckA : vm.deckB).currentPositionMs,
      deckId: deckId,
    ),
  );
  final current = deckId == 'A' ? vm.deckA : vm.deckB;
  if (result != null &&
      current.audioPath == deck.audioPath &&
      current.trackTitle == deck.trackTitle) {
    vm.setBeatGrid(deckId, result);
  }
}

class _BeatGridDialog extends StatefulWidget {
  final DjBeatGrid initial;
  final int Function() positionMs;
  final String deckId;

  const _BeatGridDialog({
    required this.initial,
    required this.positionMs,
    required this.deckId,
  });

  @override
  State<_BeatGridDialog> createState() => _BeatGridDialogState();
}

class _BeatGridDialogState extends State<_BeatGridDialog> {
  late final _bpm = TextEditingController(text: widget.initial.bpm.toString());
  late final _offset = TextEditingController(
    text: widget.initial.offsetMs.toString(),
  );
  final _clock = Stopwatch()..start();
  final _tapTempo = DjBeatGridTapTempo();

  DjBeatGrid? get _draft {
    final bpm = double.tryParse(_bpm.text);
    final offset = double.tryParse(_offset.text);
    if (bpm == null || offset == null) return null;
    final grid = DjBeatGrid(bpm: bpm, offsetMs: offset);
    return grid.isValid ? grid : null;
  }

  void _replace(DjBeatGrid grid) {
    if (!grid.isValid) return;
    setState(() {
      _bpm.text = grid.bpm.toStringAsFixed(3);
      _offset.text = grid.offsetMs.toStringAsFixed(3);
    });
  }

  @override
  void dispose() {
    _bpm.dispose();
    _offset.dispose();
    _clock.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return AlertDialog(
      title: Text('Beatgrid · Deck ${widget.deckId}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _bpm,
              decoration: const InputDecoration(labelText: 'BPM'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _offset,
              decoration: const InputDecoration(labelText: 'Origen (ms)'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: draft == null
                      ? null
                      : () => _replace(draft.scaled(0.5)),
                  child: const Text('½ BPM'),
                ),
                TextButton(
                  onPressed: draft == null
                      ? null
                      : () => _replace(draft.scaled(2)),
                  child: const Text('2× BPM'),
                ),
                for (final shift in [-10.0, 10.0])
                  TextButton(
                    onPressed: draft == null
                        ? null
                        : () => _replace(
                            DjBeatGrid(
                              bpm: draft.bpm,
                              offsetMs: draft.offsetMs + shift,
                            ),
                          ),
                    child: Text('${shift > 0 ? '+' : ''}${shift.toInt()} ms'),
                  ),
              ],
            ),
            FilledButton(
              onPressed: () {
                final grid = _tapTempo.tap(
                  _clock.elapsedMilliseconds,
                  widget.positionMs().toDouble(),
                );
                if (grid != null) _replace(grid);
              },
              child: const Text('Marcar pulso'),
            ),
            if (draft == null)
              const Text('Introduce un origen válido y BPM entre 20 y 400.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: draft == null ? null : () => Navigator.pop(context, draft),
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}
