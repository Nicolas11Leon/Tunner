import 'package:flutter/material.dart';

import '../../domain/dj_deck_entity.dart';
import '../dj_console_view_model.dart';

class DjQuantizeButton extends StatelessWidget {
  final DjConsoleViewModel viewModel;
  final DjDeckEntity deck;

  const DjQuantizeButton({
    super.key,
    required this.viewModel,
    required this.deck,
  });

  @override
  Widget build(BuildContext context) => FilterChip(
    key: Key('deck_${deck.deckId}_quantize'),
    label: const Text('Quantize'),
    selected: deck.isQuantizeActive,
    onSelected: (active) => viewModel.setQuantize(deck.deckId, active),
  );
}
