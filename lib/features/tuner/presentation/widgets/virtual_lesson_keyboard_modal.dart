import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../guided_lessons/domain/guided_lesson_entity.dart';
import '../../../guided_lessons/domain/virtual_lesson_keys.dart';
import '../tuner_viewmodel.dart';

/// Teclado local para completar lecciones sin micrófono.
class VirtualLessonKeyboardModal extends StatefulWidget {
  final TunerViewModel viewModel;
  const VirtualLessonKeyboardModal({super.key, required this.viewModel});

  static Future<void> show(BuildContext context, TunerViewModel viewModel) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => VirtualLessonKeyboardModal(viewModel: viewModel),
      );

  @override
  State<VirtualLessonKeyboardModal> createState() =>
      _VirtualLessonKeyboardModalState();
}

class _VirtualLessonKeyboardModalState
    extends State<VirtualLessonKeyboardModal> {
  static const _tick = Duration(milliseconds: 50);
  final _clock = Stopwatch();
  Timer? _timer;
  Object? _source;
  int? _note;
  int _lastMicros = 0;
  int _octave = 4;
  bool _started = false;
  String? _selectedId;
  Future<void> _audio = Future<void>.value();

  void _tone(int? midi) {
    final viewModel = widget.viewModel;
    _audio = _audio
        .then((_) async {
          if (midi == null) {
            await viewModel.stopReferenceTone();
          } else {
            await viewModel.playMidiNoteTone(midi);
          }
        })
        .catchError((Object _) {});
  }

  void _press(int offset, Object source) {
    if (!_started ||
        !widget.viewModel.hasActiveGuidedLesson ||
        _source == source) {
      return;
    }
    final midi = VirtualLessonKeys.midiFor(_octave, offset);
    if (midi == null) return;
    if (_source != null) _release(_source!);
    _source = source;
    _note = midi;
    _lastMicros = 0;
    _clock
      ..reset()
      ..start();
    _tone(midi);
    _timer = Timer.periodic(_tick, (_) {
      final elapsed = _clock.elapsedMicroseconds;
      final seconds = ((elapsed - _lastMicros) / 1000000).clamp(0.0, 0.25);
      _lastMicros = elapsed;
      if (seconds > 0) {
        widget.viewModel.submitVirtualLessonNote(midi, seconds: seconds);
      }
      if (!widget.viewModel.hasActiveGuidedLesson) _release(source);
    });
    setState(() {});
  }

  void _release(Object source) {
    if (_source != source) return;
    _timer?.cancel();
    _clock.stop();
    _source = null;
    _note = null;
    widget.viewModel.releaseVirtualLessonNote();
    _tone(null);
    if (mounted) setState(() {});
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final offset = VirtualLessonKeys.offsetForKey(event.logicalKey.keyLabel);
    if (offset == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) _press(offset, event.logicalKey);
    if (event is KeyUpEvent) _release(event.logicalKey);
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock.stop();
    if (_source != null) {
      widget.viewModel.releaseVirtualLessonNote();
      _tone(null);
    }
    if (_started) widget.viewModel.setVirtualLessonInput(false);
    super.dispose();
  }

  Widget _keyTile(int offset, bool black) {
    final midi = VirtualLessonKeys.midiFor(_octave, offset);
    final active = midi == _note;
    final label = VirtualLessonKeys.noteLabels[offset];
    return Semantics(
      label: 'Nota $label, tecla ${VirtualLessonKeys.keyLabels[offset]}',
      button: true,
      child: Listener(
        onPointerDown: (e) => _press(offset, e.pointer),
        onPointerUp: (e) => _release(e.pointer),
        onPointerCancel: (e) => _release(e.pointer),
        child: Container(
          alignment: Alignment.bottomCenter,
          padding: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: active
                ? Theme.of(context).colorScheme.primary
                : (black ? Colors.black87 : Colors.white),
            border: Border.all(color: Colors.black54),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(5),
            ),
          ),
          child: Text(
            '$label\n${VirtualLessonKeys.keyLabels[offset].toUpperCase()}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: active
                  ? Theme.of(context).colorScheme.onPrimary
                  : (black ? Colors.white : Colors.black),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.viewModel,
    builder: (context, _) {
      final lessons = widget.viewModel.availableGuidedLessons;
      final selected = lessons.isEmpty
          ? null
          : lessons.firstWhere(
              (lesson) => lesson.id == _selectedId,
              orElse: () => lessons.first,
            );
      final progress = _started ? widget.viewModel.activeLessonProgress : null;
      const whiteOffsets = [0, 2, 4, 5, 7, 9, 11, 12];
      const width = 48.0;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Focus(
            autofocus: true,
            onKeyEvent: _key,
            onFocusChange: (focused) {
              if (!focused && _source != null) _release(_source!);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Teclado de práctica',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text('Mantén una tecla pulsada para sostener la nota.'),
                DropdownButton<GuidedLessonEntity>(
                  value: selected,
                  isExpanded: true,
                  items: [
                    for (final lesson in lessons)
                      DropdownMenuItem(
                        value: lesson,
                        child: Text(
                          lesson.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (lesson) =>
                      setState(() => _selectedId = lesson?.id),
                ),
                FilledButton(
                  onPressed: selected == null
                      ? null
                      : () {
                          if (_source != null) _release(_source!);
                          widget.viewModel.setVirtualLessonInput(true);
                          widget.viewModel.startGuidedLesson(selected);
                          setState(() => _started = true);
                        },
                  child: const Text('Iniciar lección'),
                ),
                if (progress != null) ...[
                  Text(
                    progress.isLessonComplete
                        ? 'Lección completada'
                        : progress.currentStep.instruction,
                  ),
                  Text('Objetivo: ${progress.currentStep.targetNoteName}'),
                  LinearProgressIndicator(
                    value: progress.overallLessonProgressRatio,
                  ),
                ],
                DropdownButton<int>(
                  value: _octave,
                  items: [
                    for (var i = -1; i <= 8; i++)
                      DropdownMenuItem(value: i, child: Text('Octava $i')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    if (_source != null) _release(_source!);
                    setState(() => _octave = value);
                  },
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: width * whiteOffsets.length,
                    height: 160,
                    child: Stack(
                      children: [
                        for (var i = 0; i < whiteOffsets.length; i++)
                          Positioned(
                            left: i * width,
                            top: 0,
                            bottom: 0,
                            width: width,
                            child: _keyTile(whiteOffsets[i], false),
                          ),
                        for (var i = 0; i < whiteOffsets.length - 1; i++)
                          if (VirtualLessonKeys.blackOffsets.contains(
                            whiteOffsets[i] + 1,
                          ))
                            Positioned(
                              left: (i + 1) * width - 15,
                              top: 0,
                              width: 30,
                              height: 96,
                              child: _keyTile(whiteOffsets[i] + 1, true),
                            ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
