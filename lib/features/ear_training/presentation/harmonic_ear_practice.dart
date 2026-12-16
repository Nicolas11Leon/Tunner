import 'dart:async';
import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../tuner_viewmodel.dart';
import '../domain/harmonic_ear_catalog.dart';

/// Local arpeggiated playback of harmonic identification exercises.
class HarmonicEarPractice extends StatefulWidget {
  final TunerViewModel viewModel;
  const HarmonicEarPractice({super.key, required this.viewModel});

  @override
  State<HarmonicEarPractice> createState() => _HarmonicEarPracticeState();
}

class _HarmonicEarPracticeState extends State<HarmonicEarPractice> {
  final _catalog = HarmonicEarCatalog();
  HarmonicExerciseKind _kind = HarmonicExerciseKind.triad;
  late HarmonicQuestion _question = _catalog.generate(_kind);
  Timer? _timer;
  int _generation = 0;
  int? _selected;
  bool _playing = false;

  void _stop() {
    _generation++;
    _timer?.cancel();
    unawaited(widget.viewModel.stopReferenceTone());
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _next(HarmonicExerciseKind kind) {
    _stop();
    setState(() {
      _kind = kind;
      _question = _catalog.generate(kind);
      _selected = null;
      _playing = false;
    });
  }

  void _play() {
    _stop();
    final generation = _generation;
    setState(() => _playing = true);
    void playNote(int index) {
      if (!mounted || generation != _generation) return;
      if (index == _question.frequencies.length) {
        _stop();
        setState(() => _playing = false);
        return;
      }
      unawaited(
        widget.viewModel.startReferencePitchTone(_question.frequencies[index]),
      );
      _timer = Timer(
        const Duration(milliseconds: 360),
        () => playNote(index + 1),
      );
    }

    playNote(0);
  }

  String _label(HarmonicExerciseKind kind) => switch (kind) {
    HarmonicExerciseKind.triad => 'Tríadas',
    HarmonicExerciseKind.seventh => 'Séptimas',
    HarmonicExerciseKind.progression => 'Progresiones',
  };

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.of(context);
    final correct =
        _selected != null && _question.options[_selected!] == _question.target;
    return AlertDialog(
      backgroundColor: tokens.panelBackground,
      title: Text(
        'Entrenamiento armónico',
        style: TextStyle(color: tokens.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButton<HarmonicExerciseKind>(
              value: _kind,
              items: [
                for (final kind in HarmonicExerciseKind.values)
                  DropdownMenuItem(value: kind, child: Text(_label(kind))),
              ],
              onChanged: (kind) {
                if (kind != null) _next(kind);
              },
            ),
            TextButton(
              onPressed: _play,
              child: Text(_playing ? 'Repetir estímulo' : 'Escuchar arpegio'),
            ),
            for (var i = 0; i < _question.options.length; i++)
              TextButton(
                onPressed: _selected == null
                    ? () => setState(() => _selected = i)
                    : null,
                child: Text(_question.options[i].label),
              ),
            if (_selected != null)
              Text(
                correct ? 'Correcto' : 'Respuesta: ${_question.target.label}',
                style: TextStyle(color: tokens.textPrimary),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        if (_selected != null)
          TextButton(
            onPressed: () => _next(_kind),
            child: const Text('Siguiente'),
          ),
      ],
    );
  }
}
