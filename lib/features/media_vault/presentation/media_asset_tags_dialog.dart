import 'package:flutter/material.dart';

import '../domain/media_asset_query.dart';

class MediaAssetTagsDialog extends StatefulWidget {
  final List<String> initialTags;
  const MediaAssetTagsDialog({super.key, required this.initialTags});

  @override
  State<MediaAssetTagsDialog> createState() => _MediaAssetTagsDialogState();
}

class _MediaAssetTagsDialogState extends State<MediaAssetTagsDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialTags.join(', '),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final tags = MediaAssetTags.parse(_controller.text);
      Navigator.of(context).pop(tags);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar etiquetas'),
    content: TextField(
      controller: _controller,
      decoration: InputDecoration(
        labelText: 'Etiquetas separadas por comas',
        errorText: _error,
      ),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      TextButton(onPressed: _save, child: const Text('Guardar')),
    ],
  );
}
