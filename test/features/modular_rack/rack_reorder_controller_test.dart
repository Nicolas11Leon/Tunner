import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/rack_reorder_controller.dart';

void main() {
  group('RackModuleOrderController (MODULAR-14)', () {
    test('reorders and swaps rack modules cleanly', () {
      final ctrl = RackModuleOrderController<String>([
        'lfo',
        'filter',
        'adsr',
        'scope',
      ]);

      expect(ctrl.reorder(0, 3), isTrue); // move 'lfo' after 'adsr' -> index 2
      expect(ctrl.modules, ['filter', 'adsr', 'lfo', 'scope']);

      ctrl.swap(0, 3);
      expect(ctrl.modules, ['scope', 'adsr', 'lfo', 'filter']);

      expect(ctrl.reorder(-1, 2), isFalse);
    });
  });
}
