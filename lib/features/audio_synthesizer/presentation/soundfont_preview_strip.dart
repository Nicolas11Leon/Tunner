import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';

/// Tira horizontal de notas de prueba contextual según el timbre SoundFont activo.
class SoundFontPreviewStrip extends StatelessWidget {
  final int selectedPatch;
  final int activeMidiPitch;
  final bool isSynthesizing;
  final ValueChanged<int> onPreviewPitch;

  const SoundFontPreviewStrip({
    super.key,
    required this.selectedPatch,
    required this.activeMidiPitch,
    required this.isSynthesizing,
    required this.onPreviewPitch,
  });

  List<(String, int)> _pitchesForPatch(int patch) {
    if (patch == 33) {
      return const <(String, int)>[
        ('Mi2 (4ª Cuerda)', 40),
        ('La2 (3ª Cuerda)', 45),
        ('Re3 (2ª Cuerda)', 50),
        ('Sol3 (1ª Cuerda)', 55),
        ('Do4', 60),
      ];
    }
    if (patch == 24 || patch == 25 || patch == 27) {
      return const <(String, int)>[
        ('Mi2 (6ª)', 40),
        ('La2 (5ª)', 45),
        ('Re3 (4ª)', 50),
        ('Sol3 (3ª)', 55),
        ('Si3 (2ª)', 59),
        ('Mi4 (1ª)', 64),
      ];
    }
    return const <(String, int)>[
      ('Do4', 60),
      ('Mi4', 64),
      ('Sol4', 67),
      ('La4', 69),
      ('Do5', 72),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final pitches = _pitchesForPatch(selectedPatch);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Probar Tono con el Instrumento Activo:',
          style: TextStyle(
            color: tokens.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < pitches.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildPitchButton(
                  tokens: tokens,
                  name: pitches[i].$1,
                  midi: pitches[i].$2,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPitchButton({
    required StudioDesignTokens tokens,
    required String name,
    required int midi,
  }) {
    final isPlaying = isSynthesizing && activeMidiPitch == midi;

    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: isPlaying
            ? tokens.accentPrimary
            : tokens.elevatedSurface,
        foregroundColor: isPlaying ? tokens.textOnAccent : tokens.textPrimary,
        side: BorderSide(
          color: isPlaying ? tokens.accentPrimary : tokens.borderHairline,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () => onPreviewPitch(midi),
      child: Text(
        name,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }
}
