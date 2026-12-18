import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/vocal_vibrato_glissando_analyzer.dart';

/// Compact vocal practice telemetry card displaying vibrato rate (Hz),
/// vibrato amplitude (±cents), and melodic glissando slope (cents/s).
class VocalVibratoPracticeCard extends StatelessWidget {
  final VibratoAnalysisResult analysis;

  const VocalVibratoPracticeCard({super.key, required this.analysis});

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.audioMicOn,
                size: 16,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 8),
              Text(
                'Práctica Vocal · Vibrato & Glissando',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Vibrato Rate',
                  value: analysis.isVibratoDetected
                      ? '${analysis.vibratoRateHz.toStringAsFixed(1)} Hz'
                      : '-- Hz',
                  color: analysis.isVibratoDetected
                      ? tokens.accentSuccess
                      : tokens.textMuted,
                  tokens: tokens,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Amplitud',
                  value: '±${analysis.vibratoExtentCents.toStringAsFixed(0)} c',
                  color: tokens.accentPrimary,
                  tokens: tokens,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Glissando',
                  value: analysis.isGlissandoDetected
                      ? '${analysis.glissandoSlopeCentsPerSec >= 0 ? '+' : ''}${analysis.glissandoSlopeCentsPerSec.toStringAsFixed(0)} c/s'
                      : 'Estable',
                  color: analysis.isGlissandoDetected
                      ? tokens.accentWarning
                      : tokens.accentSuccess,
                  tokens: tokens,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final StudioDesignTokens tokens;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.inputSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: tokens.textMuted, fontSize: 10)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
