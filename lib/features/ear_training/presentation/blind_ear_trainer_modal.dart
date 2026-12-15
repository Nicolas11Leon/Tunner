import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/application/studio_drag_drop_router.dart';
import '../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../navigation/presentation/contextual_help_sheet.dart';
import '../../pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import '../../tuner_viewmodel.dart';
import '../domain/blind_ear_headless_session_controller.dart';
import '../domain/blind_ear_trainer_engine.dart';
import '../domain/ear_training_exercise.dart';
import '../domain/musical_interval.dart';
import 'harmonic_ear_practice.dart';

part 'blind_ear_trainer_views.dart';
part 'blind_ear_trainer_controls.dart';
part 'blind_ear_trainer_sync.dart';

/// Modal interactivo de Conservatorio para el Entrenamiento Auditivo de Intervalos a Ciegas.
///
/// Implementa atajos de teclado primarios:
/// - `1`, `2`, `3`, `4`: Selección rápida de opciones de intervalo.
/// - `Espacio`: Reproducir / Repetir el estímulo auditivo.
/// - `Enter`: Avanzar al siguiente ejercicio tras responder.
/// - `Escape`: Cerrar el modal.
class BlindEarTrainerModal extends StatefulWidget {
  static const String dropTargetId = 'ear_training_drop_target';

  final TunerViewModel viewModel;
  final StudioDragDropRouter? dropRouter;
  final StudioDragSessionController? dragSessionController;
  final ValueChanged<StudioDragPayload>? onPayloadDropped;

  const BlindEarTrainerModal({
    super.key,
    required this.viewModel,
    this.dropRouter,
    this.dragSessionController,
    this.onPayloadDropped,
  });

  static Future<void> show(
    BuildContext context,
    TunerViewModel viewModel, {
    StudioDragDropRouter? dropRouter,
    StudioDragSessionController? dragSessionController,
    ValueChanged<StudioDragPayload>? onPayloadDropped,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BlindEarTrainerModal(
        viewModel: viewModel,
        dropRouter: dropRouter,
        dragSessionController: dragSessionController,
        onPayloadDropped: onPayloadDropped,
      ),
    );
  }

  @override
  State<BlindEarTrainerModal> createState() => _BlindEarTrainerModalState();
}

class _BlindEarTrainerModalState extends State<BlindEarTrainerModal> {
  late final BlindEarTrainerEngine _engine;
  final FocusNode _focusNode = FocusNode();

  bool _isBlindModeActive = true;
  bool _isPlayingAudio = false;
  bool _isSungResponseMode = false;
  bool _prioritizeEbbinghausDueIntervals = true;
  String? _droppedWorkTitle;
  int _extractedIntervalsCount = 0;
  EarTrainingQuestion? _question;
  EarTrainingAnswerResult? _lastResult;
  DateTime? _questionStartTime;
  Timer? _note2Timer;
  Timer? _stopTimer;
  final List<double> _consecutiveSungSamples = [];
  double _lastDetectedSungFrequency = 0.0;

  @override
  void initState() {
    super.initState();
    _engine = BlindEarTrainerEngine();
    widget.viewModel.telemetryListenable.addListener(_onLiveTelemetry);
    _generateNextQuestion();
  }

  @override
  void dispose() {
    widget.viewModel.telemetryListenable.removeListener(_onLiveTelemetry);
    _note2Timer?.cancel();
    _stopTimer?.cancel();
    unawaited(widget.viewModel.stopReferenceTone());
    _focusNode.dispose();
    super.dispose();
  }

  void _onLiveTelemetry() {
    if (!mounted ||
        !_isSungResponseMode ||
        _lastResult != null ||
        _isPlayingAudio) {
      return;
    }
    final freq = widget.viewModel.telemetryListenable.value.frequency;
    if (freq <= 20.0) {
      _consecutiveSungSamples.clear();
      return;
    }

    _lastDetectedSungFrequency = freq;

    if (_consecutiveSungSamples.isNotEmpty) {
      final prevFreq = _consecutiveSungSamples.last;
      final deltaCents = MusicalInterval.calculateCentsDeviation(
        freq,
        prevFreq,
      ).abs();
      if (deltaCents >= 50.0) {
        _consecutiveSungSamples.clear();
      }
    }

    _consecutiveSungSamples.add(freq);
    setState(() {});

    if (_consecutiveSungSamples.length >= 3) {
      final avgFreq =
          _consecutiveSungSamples.reduce((a, b) => a + b) /
          _consecutiveSungSamples.length;
      _consecutiveSungSamples.clear();
      _submitSungTone(avgFreq);
    }
  }

  void _toggleSungResponseMode() {
    setState(() {
      _isSungResponseMode = !_isSungResponseMode;
      _consecutiveSungSamples.clear();
      _lastDetectedSungFrequency = 0.0;
    });
    if (_isSungResponseMode && !widget.viewModel.isRecording) {
      unawaited(widget.viewModel.toggleRecording());
    }
  }

  void _submitSungTone(double freq) {
    if (_lastResult != null) return;
    final q = _question;
    if (q == null || freq <= 20.0) return;
    _consecutiveSungSamples.clear();
    final elapsedMs = _questionStartTime != null
        ? DateTime.now().difference(_questionStartTime!).inMilliseconds
        : 1800;
    final result = _engine.submitSungFrequency(freq, responseTimeMs: elapsedMs);
    widget.viewModel.recordEarTrainingAnswer(q.targetInterval, result);
    setState(() {
      _lastResult = result;
    });
  }

  List<EarTrainingItemEntity> _getPriorityDueItems() {
    final now = DateTime.now();
    final engine = widget.viewModel.ebbinghausEngine;
    final dueItems = engine.getDueItems(now: now);

    // Prioriza intervalos con fallos activos sin racha recuperada para refuerzo inmediato.
    final lapsedItems =
        engine.allItems
            .where(
              (item) =>
                  item.category == EarTrainingCategory.interval &&
                  item.lapses > 0 &&
                  item.repetitions == 0,
            )
            .toList()
          ..sort((a, b) {
            final lapseCmp = b.lapses.compareTo(a.lapses);
            if (lapseCmp != 0) return lapseCmp;
            return a.stabilityDays.compareTo(b.stabilityDays);
          });

    final seenIds = <String>{};
    final combined = <EarTrainingItemEntity>[];

    for (final item in lapsedItems) {
      if (seenIds.add(item.id)) {
        combined.add(item);
      }
    }
    for (final item in dueItems) {
      if (item.category == EarTrainingCategory.interval &&
          seenIds.add(item.id)) {
        combined.add(item);
      }
    }
    return combined;
  }

  MusicalInterval? _resolveIntervalFromItem(EarTrainingItemEntity item) {
    final byCategory =
        BlindEarHeadlessSessionController.intervalFromEbbinghausItem(item);
    if (byCategory != null) return byCategory;

    for (final interval in MusicalInterval.values) {
      if (BlindEarHeadlessSessionController.ebbinghausIdForInterval(interval) ==
              item.id ||
          interval.name == item.id ||
          interval.displayName == item.name) {
        return interval;
      }
    }
    return null;
  }

  EarTrainingQuestion _buildAdaptiveQuestion() {
    if (!_prioritizeEbbinghausDueIntervals) {
      return _engine.generateNextQuestion();
    }

    final dueItems = _getPriorityDueItems();
    if (dueItems.isEmpty) {
      return _engine.generateNextQuestion();
    }

    final activeSet = _engine.config.activeIntervals.toSet();
    MusicalInterval? prioritizedInterval;
    for (final item in dueItems) {
      final resolved = _resolveIntervalFromItem(item);
      if (resolved != null && activeSet.contains(resolved)) {
        prioritizedInterval = resolved;
        break;
      }
    }

    if (prioritizedInterval == null) {
      return _engine.generateNextQuestion();
    }

    final originalConfig = _engine.config;
    _engine.config = EarTrainingConfig(
      activeIntervals: [prioritizedInterval],
      onlyAscending: originalConfig.onlyAscending,
      useJustIntonation: originalConfig.useJustIntonation,
      minBaseFrequencyHz: originalConfig.minBaseFrequencyHz,
      maxBaseFrequencyHz: originalConfig.maxBaseFrequencyHz,
    );
    try {
      return _engine.generateNextQuestion();
    } finally {
      _engine.config = originalConfig;
    }
  }

  void _generateNextQuestion() {
    setState(() {
      _question = _buildAdaptiveQuestion();
      _lastResult = null;
      _questionStartTime = DateTime.now();
      _consecutiveSungSamples.clear();
      _lastDetectedSungFrequency = 0.0;
    });
    _playIntervalStimulus();
  }

  void _playIntervalStimulus() {
    final q = _question;
    if (q == null) return;

    _note2Timer?.cancel();
    _stopTimer?.cancel();

    setState(() {
      _isPlayingAudio = true;
    });

    // Reproducir nota base
    unawaited(widget.viewModel.startReferencePitchTone(q.baseFrequencyHz));

    // Tras 650 ms, reproducir nota objetivo
    _note2Timer = Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      unawaited(widget.viewModel.startReferencePitchTone(q.targetFrequencyHz));

      // Silenciar tras 750 ms
      _stopTimer = Timer(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        unawaited(widget.viewModel.stopReferenceTone());
        setState(() {
          _isPlayingAudio = false;
        });
      });
    });
  }

  void _selectOption(int optionIndex) {
    if (_lastResult != null) return; // Ya respondido
    final q = _question;
    if (q == null || optionIndex < 0 || optionIndex >= q.options.length) return;

    final selectedInterval = q.options[optionIndex];
    final elapsedMs = _questionStartTime != null
        ? DateTime.now().difference(_questionStartTime!).inMilliseconds
        : 1500;

    final result = _engine.submitIntervalChoice(
      selectedInterval,
      responseTimeMs: elapsedMs,
      centsDeviation: 0.0,
      hasAcousticCents: false,
    );
    widget.viewModel.recordEarTrainingAnswer(q.targetInterval, result);

    setState(() {
      _lastResult = result;
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      _selectOption(0);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.digit2 ||
        key == LogicalKeyboardKey.numpad2) {
      _selectOption(1);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.digit3 ||
        key == LogicalKeyboardKey.numpad3) {
      _selectOption(2);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.digit4 ||
        key == LogicalKeyboardKey.numpad4) {
      _selectOption(3);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.space) {
      _playIntervalStimulus();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_lastResult != null) {
        _generateNextQuestion();
      }
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.escape) {
      unawaited(Navigator.of(context).maybePop());
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  List<MusicalInterval> _extractIntervalsFromPayload(
    StudioDragPayload payload,
  ) {
    final extracted = <MusicalInterval>[];

    final rawIntervals = payload.metadata['intervals'];
    if (rawIntervals is List) {
      for (final entry in rawIntervals) {
        if (entry is int) {
          final semitones = entry.abs().clamp(0, 12);
          final matched = MusicalInterval.values.firstWhere(
            (i) => i.semitones == semitones,
            orElse: () => MusicalInterval.perfectFifth,
          );
          if (!extracted.contains(matched)) extracted.add(matched);
        } else if (entry is String) {
          final lower = entry.trim().toLowerCase();
          for (final interval in MusicalInterval.values) {
            if (interval.name.toLowerCase() == lower ||
                interval.shortName.toLowerCase() == lower) {
              if (!extracted.contains(interval)) extracted.add(interval);
            }
          }
        }
      }
    }

    if (extracted.isNotEmpty) return extracted;

    final key = (payload.musicalKey ?? '').trim().toLowerCase();
    final isMinor =
        key.contains('minor') ||
        key.contains('menor') ||
        (key.endsWith('m') && !key.endsWith('dim'));

    if (isMinor) {
      return const <MusicalInterval>[
        MusicalInterval.minorThird,
        MusicalInterval.perfectFourth,
        MusicalInterval.perfectFifth,
        MusicalInterval.minorSixth,
      ];
    }

    return const <MusicalInterval>[
      MusicalInterval.majorThird,
      MusicalInterval.perfectFourth,
      MusicalInterval.perfectFifth,
      MusicalInterval.majorSixth,
    ];
  }

  Future<StudioDropExecutionResult> _handleDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final extracted = _extractIntervalsFromPayload(payload);
    final now = DateTime.now();
    final ebbinghaus = widget.viewModel.ebbinghausEngine;

    for (final interval in extracted) {
      final itemId = BlindEarHeadlessSessionController.ebbinghausIdForInterval(
        interval,
      );
      final existing = ebbinghaus.getItem(itemId);
      if (existing != null) {
        ebbinghaus.addItem(existing.copyWith(nextReviewDate: now));
      } else {
        ebbinghaus.addItem(
          EarTrainingItemEntity(
            id: itemId,
            name: interval.displayName,
            category: EarTrainingCategory.interval,
            semitones: interval.semitones.toDouble(),
            centsDeviation: interval.justCents,
            nextReviewDate: now,
          ),
        );
      }
    }

    final currentConfig = _engine.config;
    _engine.config = EarTrainingConfig(
      activeIntervals: extracted,
      onlyAscending: currentConfig.onlyAscending,
      useJustIntonation: currentConfig.useJustIntonation,
      minBaseFrequencyHz: currentConfig.minBaseFrequencyHz,
      maxBaseFrequencyHz: currentConfig.maxBaseFrequencyHz,
    );

    if (mounted) {
      setState(() {
        _droppedWorkTitle = payload.title;
        _extractedIntervalsCount = extracted.length;
        _prioritizeEbbinghausDueIntervals = true;
        if (action.actionId == 'start_blind_ear_training') {
          _isBlindModeActive = true;
        }
      });
      _generateNextQuestion();
    }
    widget.onPayloadDropped?.call(payload);

    return StudioDropExecutionResult.ok(
      'Sesión Ebbinghaus configurada con "${payload.title}" (${extracted.length} intervalos extraídos).',
      undoLabel: 'Deshacer sesión auditiva',
    );
  }

  void _updateView(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) =>
      _buildTrainerContent(context, StudioThemeScope.of(context));
}
