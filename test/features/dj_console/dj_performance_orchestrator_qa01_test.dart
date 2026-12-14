import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';

void main() {
  test('every mapped performance action dispatches without invalid state', () {
    final engine = DjPerformanceOrchestrator();

    for (final action in DjAction.values) {
      expect(action.displayName, isNotEmpty);
      engine.executeAction(action);
    }

    expect(engine.deckA.isPlaying, isTrue);
    expect(engine.deckB.isPlaying, isTrue);
    expect(engine.fxA.filterPosition, inInclusiveRange(-1.0, 1.0));
    expect(engine.fxB.filterPosition, inInclusiveRange(-1.0, 1.0));
    expect(engine.getEffectiveGains().effectiveGainA, inInclusiveRange(0, 1));
    expect(engine.getEffectiveGainDb('A'), lessThanOrEqualTo(24));
    expect(engine.getEffectiveGainDb('unknown'), lessThanOrEqualTo(24));
    expect(engine.harmonicCompatibility, isNotNull);

    engine.setCrossfaderPosition(-0.5);
    expect(engine.crossfader.position, -0.5);
    engine.setCrossfaderPosition(0.5);
    expect(engine.crossfader.position, 0.5);
  });
}
