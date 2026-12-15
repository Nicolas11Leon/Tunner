import 'package:flutter/material.dart';

import '../../domain/dj_hot_cue_bank.dart';

class DjHotCueStyleDialog extends StatefulWidget {
  final DjHotCueStyle style;
  const DjHotCueStyleDialog({super.key, required this.style});

  @override
  State<DjHotCueStyleDialog> createState() => _DjHotCueStyleDialogState();
}

class _DjHotCueStyleDialogState extends State<DjHotCueStyleDialog> {
  late final TextEditingController _label = TextEditingController(
    text: widget.style.label,
  );
  late int _color = widget.style.color;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar Hot Cue'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _label,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Etiqueta'),
        ),
        Wrap(
          children: [
            for (final color in DjHotCueStyle.colors)
              IconButton(
                tooltip: 'Color ${color.toRadixString(16)}',
                onPressed: () => setState(() => _color = color),
                icon: Icon(
                  _color == color ? Icons.check_circle : Icons.circle,
                  color: Color(color),
                ),
              ),
          ],
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      TextButton(
        onPressed: () {
          final label = _label.text.trim();
          if (label.isNotEmpty) {
            Navigator.pop(context, DjHotCueStyle(label: label, color: _color));
          }
        },
        child: const Text('Guardar'),
      ),
    ],
  );
}
