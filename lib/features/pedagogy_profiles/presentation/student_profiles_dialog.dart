import 'package:flutter/material.dart';

import '../../tuner/presentation/controllers/student_profile_session.dart';

class StudentProfilesDialog extends StatefulWidget {
  final StudentProfileSession session;
  const StudentProfilesDialog({super.key, required this.session});

  @override
  State<StudentProfilesDialog> createState() => _StudentProfilesDialogState();
}

class _StudentProfilesDialogState extends State<StudentProfilesDialog> {
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      _name.clear();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.session.library;
    return AlertDialog(
      title: const Text('Estudiantes'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (library != null)
                for (final student in library.students)
                  ListTile(
                    title: Text(student.name),
                    subtitle: Text(
                      '${student.progress.reports.length} sesiones',
                    ),
                    selected: student.id == library.activeId,
                    onTap: _busy || student.id == library.activeId
                        ? null
                        : () => _run(() => widget.session.select(student.id)),
                  ),
              TextField(
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Nombre del estudiante',
                ),
              ),
              TextButton(
                onPressed: _busy || library == null
                    ? null
                    : () => _run(() => widget.session.create(_name.text)),
                child: const Text('Crear estudiante'),
              ),
              if (_error != null || widget.session.error != null)
                Text(_error ?? widget.session.error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
