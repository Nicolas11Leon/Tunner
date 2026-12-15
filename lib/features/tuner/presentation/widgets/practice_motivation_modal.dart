import 'dart:async';

import 'package:flutter/material.dart';

import '../tuner_viewmodel.dart';
import '../../../../core/design_system/studio_design_system.dart';

class PracticeMotivationModal extends StatefulWidget {
  final TunerViewModel viewModel;
  const PracticeMotivationModal({super.key, required this.viewModel});

  static Future<void> show(BuildContext context, TunerViewModel viewModel) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => PracticeMotivationModal(viewModel: viewModel),
      );

  @override
  State<PracticeMotivationModal> createState() =>
      _PracticeMotivationModalState();
}

class _PracticeMotivationModalState extends State<PracticeMotivationModal> {
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await widget.viewModel.loadPracticeMotivation();
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _goal(int value) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.viewModel.setWeeklyPracticeGoal(value);
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final ledger = widget.viewModel.practiceMotivation;
    final now = DateTime.now();
    final count = ledger.weeklySessions(now);
    final goal = ledger.weeklyGoal;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Progreso de práctica',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Text('Racha actual: ${ledger.currentStreak(now)} días'),
            Text('Mejor racha: ${ledger.longestStreak()} días'),
            Text('Sesiones totales: ${ledger.totalSessions}'),
            const SizedBox(height: 16),
            Text('Meta semanal: $count / $goal sesiones'),
            LinearProgressIndicator(value: (count / goal).clamp(0.0, 1.0)),
            Row(
              children: [
                IconButton(
                  tooltip: 'Reducir meta',
                  onPressed: !_busy && goal > 1 ? () => _goal(goal - 1) : null,
                  icon: const StudioIcon(StudioIconId.uiAddRemove, size: 20),
                ),
                Text('$goal'),
                IconButton(
                  tooltip: 'Aumentar meta',
                  onPressed: !_busy && goal < 21 ? () => _goal(goal + 1) : null,
                  icon: const StudioIcon(StudioIconId.uiAddRemove, size: 20),
                ),
              ],
            ),
            Text('Logros', style: Theme.of(context).textTheme.titleMedium),
            if (ledger.unlockedAchievements.isEmpty)
              const Text('Completa una sesión para obtener tu primer logro.'),
            Wrap(
              spacing: 8,
              children: [
                for (final achievement in ledger.unlockedAchievements)
                  Chip(
                    avatar: const StudioIcon(
                      StudioIconId.modulePedagogy,
                      size: 20,
                    ),
                    label: Text(achievement),
                  ),
              ],
            ),
            if (_error != null ||
                widget.viewModel.practiceMotivationError != null)
              Text(_error ?? widget.viewModel.practiceMotivationError!),
          ],
        ),
      ),
    );
  }
}
