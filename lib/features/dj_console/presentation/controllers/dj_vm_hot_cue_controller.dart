import 'dart:async';

import '../../domain/dj_hot_cue_bank.dart';
import 'dj_vm_context.dart';

/// Coordinates asynchronous cue restoration with deck changes and edits.
class DjVmHotCueController {
  final DjVmContext ctx;
  final _generation = <String, int>{};
  final _pending = <String, Set<int>>{};

  DjVmHotCueController(this.ctx);

  Future<void> restore(String deckId) async {
    final deck = deckId == 'A' ? ctx.deckA : ctx.deckB;
    final path = deck.audioPath;
    final generation = _generation.update(
      deckId,
      (n) => n + 1,
      ifAbsent: () => 1,
    );
    _pending.remove(deckId);
    if (path == null || path.isEmpty) return;
    final touched = _pending[deckId] = <int>{};
    try {
      final bank = await ctx.hotCueStore.load(path);
      final current = deckId == 'A' ? ctx.deckA : ctx.deckB;
      if (ctx.isDisposed ||
          _generation[deckId] != generation ||
          current.audioPath != path) {
        return;
      }
      if (bank != null) {
        final positions = Map<int, int>.of(bank.positions);
        final styles = Map<int, DjHotCueStyle>.of(bank.styles);
        for (final slot in touched) {
          positions.remove(slot);
          styles.remove(slot);
          final position = current.hotCues[slot];
          if (position != null) positions[slot] = position;
          final style = current.hotCueStyles[slot];
          if (style != null) styles[slot] = style;
        }
        ctx.orchestrator.restoreHotCues(
          deckId,
          DjHotCueBank(positions: positions, styles: styles),
        );
      }
      _pending.remove(deckId);
      if (touched.isNotEmpty) _save(deckId);
      if (!ctx.isDisposed) ctx.notifyListeners();
    } catch (error, stack) {
      if (_generation[deckId] == generation) {
        _pending.remove(deckId);
        ctx.logger.warning(
          'DjHotCues',
          'No se pudieron restaurar los cues',
          error: error,
          stackTrace: stack,
        );
        if (touched.isNotEmpty) _save(deckId);
      }
    }
  }

  void persist(String deckId, int slot) {
    final pending = _pending[deckId];
    if (pending != null) {
      pending.add(slot);
      return;
    }
    _save(deckId);
  }

  void _save(String deckId) {
    final deck = deckId == 'A' ? ctx.deckA : ctx.deckB;
    final path = deck.audioPath;
    if (path == null || path.isEmpty) return;
    final bank = DjHotCueBank(
      positions: deck.hotCues,
      styles: deck.hotCueStyles,
    );
    unawaited(
      ctx.hotCueStore.save(path, bank).catchError((
        Object error,
        StackTrace stack,
      ) {
        ctx.logger.warning(
          'DjHotCues',
          'No se pudieron guardar los cues',
          error: error,
          stackTrace: stack,
        );
      }),
    );
  }
}
