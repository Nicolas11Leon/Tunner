import 'dart:async';

import 'package:flutter/material.dart';

import '../../tuner_viewmodel.dart';
import '../../pedagogy/domain/study_plan.dart';

/// Acciones de intercambio del catálogo de lecciones.
class StudyPlanControls extends StatefulWidget {
  final TunerViewModel viewModel;
  const StudyPlanControls({super.key, required this.viewModel});

  @override
  State<StudyPlanControls> createState() => _StudyPlanControlsState();
}

class _StudyPlanControlsState extends State<StudyPlanControls> {
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await widget.viewModel.loadStudyPlans();
    } catch (e) {
      _error = 'No se pudo cargar la biblioteca: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _run(bool importing, [StudyPlan? plan]) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (importing) {
        final imported = await widget.viewModel.importStudyPlan();
        if (imported && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Plan importado al catálogo.')),
          );
        }
      } else {
        final path = plan == null
            ? await widget.viewModel.exportStudyPlan()
            : await widget.viewModel.exportImportedStudyPlan(plan);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Plan guardado en $path')));
        }
      }
    } catch (e) {
      _error = 'No se pudo completar la operación: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run(true),
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Importar plan JSON'),
            ),
            if (widget.viewModel.importedStudyPlans.isNotEmpty)
              PopupMenuButton<StudyPlan>(
                enabled: !_busy,
                onSelected: (plan) => _run(false, plan),
                itemBuilder: (_) => [
                  for (final plan in widget.viewModel.importedStudyPlans)
                    PopupMenuItem(value: plan, child: Text(plan.title)),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Exportar plan importado'),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run(false),
              icon: const Icon(Icons.save_alt),
              label: const Text('Exportar catálogo JSON'),
            ),
          ],
        ),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: Colors.red)),
      ],
    ),
  );
}
