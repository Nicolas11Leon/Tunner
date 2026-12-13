import 'package:flutter/material.dart';
import '../domain/pdf_import_options.dart';
import '../domain/omr_recognition_options.dart';

/// Controles para la siguiente importación; conservan valores mientras la
/// pestaña permanece abierta.
class PdfImportOptionsPanel extends StatelessWidget {
  final ValueChanged<String> onFirstPage;
  final ValueChanged<String> onLastPage;
  final ValueChanged<PdfRepeatPolicy> onPolicy;
  final PdfRepeatPolicy policy;
  final OmrRecognitionOptions omrOptions;
  final ValueChanged<OmrRecognitionOptions> onOmrOptions;
  final String? diagnostic;
  const PdfImportOptionsPanel({
    super.key,
    required this.onFirstPage,
    required this.onLastPage,
    required this.onPolicy,
    required this.policy,
    required this.omrOptions,
    required this.onOmrOptions,
    this.diagnostic,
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
      if (diagnostic != null)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            diagnostic!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      DropdownButtonFormField<OmrRecognitionProfile>(
        key: const Key('omr_profile'),
        initialValue: omrOptions.profile,
        decoration: const InputDecoration(
          labelText: 'Perfil de reconocimiento',
        ),
        items: const [
          DropdownMenuItem(
            value: OmrRecognitionProfile.speed,
            child: Text('Rapidez'),
          ),
          DropdownMenuItem(
            value: OmrRecognitionProfile.balanced,
            child: Text('Equilibrio'),
          ),
          DropdownMenuItem(
            value: OmrRecognitionProfile.precision,
            child: Text('Precisión'),
          ),
        ],
        onChanged: (value) {
          if (value != null) {
            onOmrOptions(OmrRecognitionOptions.forProfile(value));
          }
        },
      ),
      SwitchListTile(
        key: const Key('omr_group_staves'),
        title: const Text('Agrupar pentagramas acoplados'),
        value: omrOptions.groupStaves,
        onChanged: (value) => onOmrOptions(
          OmrRecognitionOptions(
            profile: omrOptions.profile,
            groupStaves: value,
            detectVoices: omrOptions.detectVoices,
            requireReviewBelowThreshold: omrOptions.requireReviewBelowThreshold,
            confidenceThreshold: omrOptions.confidenceThreshold,
          ),
        ),
      ),
      SwitchListTile(
        key: const Key('omr_detect_voices'),
        title: const Text('Reconocer acordes y voces simultáneas'),
        value: omrOptions.detectVoices,
        onChanged: (value) => onOmrOptions(
          OmrRecognitionOptions(
            profile: omrOptions.profile,
            groupStaves: omrOptions.groupStaves,
            detectVoices: value,
            requireReviewBelowThreshold: omrOptions.requireReviewBelowThreshold,
            confidenceThreshold: omrOptions.confidenceThreshold,
          ),
        ),
      ),
      SwitchListTile(
        key: const Key('omr_review_low_confidence'),
        title: const Text('Pedir revisión de detecciones débiles'),
        value: omrOptions.requireReviewBelowThreshold,
        onChanged: (value) => onOmrOptions(
          OmrRecognitionOptions(
            profile: omrOptions.profile,
            groupStaves: omrOptions.groupStaves,
            detectVoices: omrOptions.detectVoices,
            requireReviewBelowThreshold: value,
            confidenceThreshold: omrOptions.confidenceThreshold,
          ),
        ),
      ),
      Slider(
        key: const Key('omr_confidence_threshold'),
        value: omrOptions.sanitized().confidenceThreshold,
        min: 0,
        max: 1,
        divisions: 20,
        label: 'Revisión: ${(omrOptions.confidenceThreshold * 100).round()}%',
        onChanged: (value) => onOmrOptions(
          OmrRecognitionOptions(
            profile: omrOptions.profile,
            groupStaves: omrOptions.groupStaves,
            detectVoices: omrOptions.detectVoices,
            requireReviewBelowThreshold: omrOptions.requireReviewBelowThreshold,
            confidenceThreshold: value,
          ),
        ),
      ),
    ],
  );
}
