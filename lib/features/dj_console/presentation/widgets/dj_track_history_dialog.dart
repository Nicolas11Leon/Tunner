import 'package:flutter/material.dart';
import '../../domain/dj_track_history.dart';
import '../dj_console_view_model.dart';

class DjTrackHistoryDialog extends StatefulWidget {
  final DjConsoleViewModel viewModel;
  const DjTrackHistoryDialog({super.key, required this.viewModel});

  @override
  State<DjTrackHistoryDialog> createState() => _DjTrackHistoryDialogState();
}

class _DjTrackHistoryDialogState extends State<DjTrackHistoryDialog> {
  bool _saving = false;
  String? _message;

  Future<void> _export(DjTrackHistoryFormat format) async {
    setState(() {
      _saving = true;
      _message = null;
    });
    final saved = await widget.viewModel.exportTrackHistory(format);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _message = saved
          ? 'Listado guardado en el espacio de trabajo.'
          : 'No se pudo guardar el listado.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.viewModel.orchestrator.trackHistory;
    final entries = history.entries;
    return AlertDialog(
      title: const Text('Historial de sesión DJ'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (entries.isEmpty)
              const Text('Aún no hay pistas reproducidas.')
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  itemBuilder: (_, index) {
                    final entry = entries[index];
                    return ListTile(
                      title: Text(entry.title),
                      subtitle: Text(
                        '${entry.artist} · Deck ${entry.deckId} · ${entry.startedAt.toLocal().toIso8601String()}',
                      ),
                    );
                  },
                ),
              ),
            if (_message != null) Text(_message!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        TextButton(
          onPressed: entries.isEmpty || _saving
              ? null
              : () => _export(DjTrackHistoryFormat.txt),
          child: const Text('Exportar TXT'),
        ),
        TextButton(
          onPressed: !history.hasPlayablePaths || _saving
              ? null
              : () => _export(DjTrackHistoryFormat.m3u),
          child: const Text('Exportar M3U'),
        ),
      ],
    );
  }
}
