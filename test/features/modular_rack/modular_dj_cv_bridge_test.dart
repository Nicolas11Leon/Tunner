import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/modular_dj_cv_bridge.dart';

void main() {
  test('ModularDjCvBridge routes CV to Deck A/B filter & FX with clamping', () {
    final bridge = ModularDjCvBridge();
    bridge.addRoute(
      const ModularDjCvRoute(
        sourceModuleId: 'lfo_1',
        sourcePortId: 'cv_out',
        targetDeck: DjCvTargetDeck.deckA,
        targetParam: DjCvTargetParam.filterCutoff,
        amount: 0.8,
        baseValue: 0.5,
      ),
    );
    bridge.addRoute(
      const ModularDjCvRoute(
        sourceModuleId: 'env_1',
        sourcePortId: 'cv_out',
        targetDeck: DjCvTargetDeck.deckB,
        targetParam: DjCvTargetParam.fxWetDry,
        amount: -1.0,
        baseValue: 0.5,
      ),
    );

    final out = bridge.evaluate({'lfo_1:cv_out': 1.0, 'env_1:cv_out': 1.0});
    expect(
      out[(DjCvTargetDeck.deckA, DjCvTargetParam.filterCutoff)],
      closeTo(0.9, 1e-6),
    );
    expect(
      out[(DjCvTargetDeck.deckB, DjCvTargetParam.fxWetDry)],
      closeTo(0.0, 1e-6),
    );

    bridge.removeRoutesForModule('lfo_1');
    expect(bridge.routes.length, 1);
  });
}
