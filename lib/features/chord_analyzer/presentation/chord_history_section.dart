import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../tuner_viewmodel.dart';

class ChordHistorySection extends StatelessWidget {
  final TunerViewModel viewModel;
  final StudioDesignTokens tokens;
  const ChordHistorySection({
    super.key,
    required this.viewModel,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    final history = viewModel.chordHistory;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Progresión Armónica Reciente',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (history.isNotEmpty)
                GestureDetector(
                  key: const Key('clear_chord_history_btn'),
                  onTap: () => viewModel.clearChordHistory(),
                  child: Text(
                    'Limpiar',
                    style: TextStyle(
                      color: tokens.accentSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (history.isEmpty)
            Text(
              'Aún no se han registrado progresiones.',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            )
          else
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: history.length,
                separatorBuilder: (_, _) => StudioIcon(
                  StudioIconId.transportForward,
                  size: 10,
                  color: tokens.textMuted,
                  tintCustomAsset: true,
                  fallbackOverride: Icons.arrow_forward_ios,
                ),
                itemBuilder: (ctx, i) {
                  final item = history[i];
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.elevatedSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Center(
                      child: Text(
                        item.symbol,
                        style: TextStyle(
                          color: tokens.accentPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
