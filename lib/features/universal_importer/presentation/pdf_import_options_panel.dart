import 'package:flutter/material.dart';
import '../domain/pdf_import_options.dart';

/// Controles para la siguiente importación; conservan valores mientras la
/// pestaña permanece abierta.
class PdfImportOptionsPanel extends StatelessWidget {
  final ValueChanged<String> onFirstPage;
  final ValueChanged<String> onLastPage;
  final ValueChanged<PdfRepeatPolicy> onPolicy;
  final PdfRepeatPolicy policy;
  const PdfImportOptionsPanel({
    super.key,
    required this.onFirstPage,
    required this.onLastPage,
    required this.onPolicy,
    required this.policy,
  });

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('Opciones avanzadas de PDF'),
    children: [
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('pdf_first_page'),
              keyboardType: TextInputType.number,
              onChanged: onFirstPage,
              decoration: const InputDecoration(
                labelText: 'Desde página (opcional)',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              key: const Key('pdf_last_page'),
              keyboardType: TextInputType.number,
              onChanged: onLastPage,
              decoration: const InputDecoration(
                labelText: 'Hasta página (opcional)',
              ),
            ),
          ),
        ],
      ),
      DropdownButtonFormField<PdfRepeatPolicy>(
        initialValue: policy,
        decoration: const InputDecoration(labelText: 'Repeticiones'),
        items: const [
          DropdownMenuItem(
            value: PdfRepeatPolicy.preserve,
            child: Text('Conservar marcas'),
          ),
          DropdownMenuItem(
            value: PdfRepeatPolicy.expand,
            child: Text('Expandir dos pasadas'),
          ),
        ],
        onChanged: (value) {
          if (value != null) onPolicy(value);
        },
      ),
    ],
  );
}
