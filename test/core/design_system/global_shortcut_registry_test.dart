import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/domain/global_shortcut_registry.dart';

void main() {
  test('GlobalShortcutRegistry detects conflicts and round-trips JSON', () {
    final reg = GlobalShortcutRegistry();
    final conflict = reg.tryReassign(
      StudioShortcutAction.cueDeckA,
      const KeyBindingSpec(keyLabel: 'SPACE'),
    );
    expect(conflict, StudioShortcutAction.playPause);

    final ok = reg.tryReassign(
      StudioShortcutAction.cueDeckA,
      const KeyBindingSpec(keyLabel: 'A', ctrl: true),
    );
    expect(ok, isNull);

    final restored = GlobalShortcutRegistry.fromJsonString(reg.toJsonString());
    expect(
      restored.bindingFor(StudioShortcutAction.cueDeckA).signature,
      'Ctrl+A',
    );
  });
}
