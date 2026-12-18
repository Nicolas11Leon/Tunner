import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/microtonal_scale_entity.dart';

/// Modal for configuring custom microtonal scales (12+ divisions per octave)
/// with per-degree cent offsets and JSON export/import.
class MicrotonalScaleModal extends StatefulWidget {
  final MicrotonalScale initialScale;
  final ValueChanged<MicrotonalScale>? onScaleApplied;

  const MicrotonalScaleModal({
    super.key,
    required this.initialScale,
    this.onScaleApplied,
  });

  static Future<MicrotonalScale?> show(
    BuildContext context, {
    MicrotonalScale? initialScale,
    ValueChanged<MicrotonalScale>? onScaleApplied,
  }) {
    return showModalBottomSheet<MicrotonalScale>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MicrotonalScaleModal(
        initialScale: initialScale ?? MicrotonalScaleCatalog.edo24,
        onScaleApplied: onScaleApplied,
      ),
    );
  }

  @override
  State<MicrotonalScaleModal> createState() => _MicrotonalScaleModalState();
}

class _MicrotonalScaleModalState extends State<MicrotonalScaleModal> {
  late MicrotonalScale _scale;
  final TextEditingController _jsonController = TextEditingController();
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _scale = widget.initialScale;
    _jsonController.text = _scale.toJsonString();
  }

  @override
  void dispose() {
    _jsonController.dispose();
    super.dispose();
  }

  void _selectScale(MicrotonalScale next) {
    setState(() {
      _scale = next;
      _jsonController.text = next.toJsonString();
      _statusMessage = null;
      _isError = false;
    });
  }

  void _updateDivisions(int divisions) {
    _selectScale(
      MicrotonalScale.equalDivisions(
        id: 'custom_${divisions}_edo',
        name: 'Custom $divisions-EDO',
        description: '$divisions divisiones personalizadas por octava.',
        divisions: divisions,
        a4RefHz: _scale.a4RefHz,
      ),
    );
  }

  Future<void> _exportJson() async {
    final json = _scale.toJsonString();
    _jsonController.text = json;
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    setState(() {
      _statusMessage =
          'Escala JSON copiada al portapapeles (${_scale.divisionsPerOctave} grados).';
      _isError = false;
    });
  }

  void _importJson() {
    try {
      final parsed = MicrotonalScale.fromJsonString(_jsonController.text);
      _selectScale(parsed);
      setState(() {
        _statusMessage =
            'Escala "${parsed.name}" importada (${parsed.divisionsPerOctave} grados).';
        _isError = false;
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'JSON inválido: $e';
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.elevatedSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                StudioIcon(
                  StudioIconId.moduleTuner,
                  size: 20,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Escalas Microtonales (${_scale.divisionsPerOctave} div/oct)',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Exportar JSON',
                  onPressed: _exportJson,
                  icon: StudioIcon(
                    StudioIconId.fileSave,
                    size: 18,
                    color: tokens.accentPrimary,
                    tintCustomAsset: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final preset in MicrotonalScaleCatalog.presets)
                  ChoiceChip(
                    label: Text('${preset.divisionsPerOctave}-EDO'),
                    selected: _scale.id == preset.id,
                    onSelected: (_) => _selectScale(preset),
                  ),
                for (final customDiv in const [12, 17, 22, 53])
                  ChoiceChip(
                    label: Text('$customDiv div'),
                    selected:
                        _scale.divisionsPerOctave == customDiv &&
                        _scale.id.startsWith('custom_'),
                    onSelected: (_) => _updateDivisions(customDiv),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: _scale.degrees.length,
                itemBuilder: (context, index) {
                  final degree = _scale.degrees[index];
                  return Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(
                          degree.label,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: degree.centsFromRoot.clamp(
                            0.0,
                            _scale.periodCents - 0.01,
                          ),
                          min: 0.0,
                          max: _scale.periodCents - 0.01,
                          onChanged: (val) =>
                              _selectScale(_scale.withDegreeCents(index, val)),
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          '${degree.centsFromRoot.toStringAsFixed(1)} c',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _jsonController,
              maxLines: 3,
              style: TextStyle(color: tokens.textPrimary, fontSize: 11),
              decoration: InputDecoration(
                labelText: 'JSON de escala microtonal',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                _statusMessage!,
                style: TextStyle(
                  color: _isError ? tokens.accentDanger : tokens.accentSuccess,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _importJson,
                    child: const Text('Importar JSON'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      widget.onScaleApplied?.call(_scale);
                      Navigator.of(context).pop(_scale);
                    },
                    child: const Text('Aplicar Escala'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
