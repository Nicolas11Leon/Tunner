import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/print_preview_config.dart';

/// Multi-page print preview modal supporting A4/Letter paper switching and
/// continuous rastral staff-size scaling.
class ScorePrintPreviewModal extends StatefulWidget {
  final String title;
  final int measureCount;
  final void Function(PrintPreviewSummary summary)? onConfirmPrint;

  const ScorePrintPreviewModal({
    super.key,
    required this.title,
    required this.measureCount,
    this.onConfirmPrint,
  });

  @override
  State<ScorePrintPreviewModal> createState() => _ScorePrintPreviewModalState();
}

class _ScorePrintPreviewModalState extends State<ScorePrintPreviewModal> {
  PrintPaperSize _paperSize = PrintPaperSize.a4;
  double _staffSpacePt = 8.0;
  int _selectedPage = 1;

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final summary = PrintPreviewLayoutCalculator.compute(
      measureCount: widget.measureCount,
      paperSize: _paperSize,
      staffSpacePt: _staffSpacePt,
    );
    final activePage = _selectedPage.clamp(1, summary.totalPages);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.elevatedSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                StudioIcon(
                  StudioIconId.fileSave,
                  size: 18,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Vista Previa · ${widget.title}',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${summary.totalPages} págs.',
                  style: TextStyle(
                    color: tokens.accentPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final size in PrintPaperSize.values)
                  ChoiceChip(
                    label: Text(size.label),
                    selected: _paperSize == size,
                    onSelected: (_) => setState(() => _paperSize = size),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Escala Rastral (${_staffSpacePt.toStringAsFixed(1)} pt)',
                  style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                ),
                Expanded(
                  child: Slider(
                    value: _staffSpacePt,
                    min: PrintPreviewLayoutCalculator.minStaffSpacePt,
                    max: PrintPreviewLayoutCalculator.maxStaffSpacePt,
                    divisions: 12,
                    onChanged: (v) => setState(() => _staffSpacePt = v),
                  ),
                ),
              ],
            ),
            Container(
              height: 110,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: activePage > 1
                            ? () =>
                                  setState(() => _selectedPage = activePage - 1)
                            : null,
                        child: const Text('<'),
                      ),
                      Text(
                        'Página $activePage de ${summary.totalPages} · ${summary.paperSize.name.toUpperCase()}',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      TextButton(
                        onPressed: activePage < summary.totalPages
                            ? () =>
                                  setState(() => _selectedPage = activePage + 1)
                            : null,
                        child: const Text('>'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${summary.systemsPerPage} sistemas/pág · ${summary.measuresPerSystem} compases/sistema',
                    style: TextStyle(color: tokens.textSecondary, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () {
                widget.onConfirmPrint?.call(summary);
                Navigator.of(context).pop(summary);
              },
              child: const Text('Exportar PDF'),
            ),
          ],
        ),
      ),
    );
  }
}
