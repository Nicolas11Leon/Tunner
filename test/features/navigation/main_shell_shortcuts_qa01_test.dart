import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_shortcuts.dart';
import 'package:tunner/features/navigation/presentation/studio_keyboard_intents.dart';

void main() {
  test('global and DJ shortcut maps expose their intended key routes', () {
    final global = MainShellShortcuts.globalShortcuts;
    final dj = MainShellShortcuts.djShortcuts;

    expect(global, isNotEmpty);
    expect(dj, isNotEmpty);
    expect(global.values.whereType<TogglePlayIntent>(), hasLength(1));
    expect(global.values.whereType<OpenEarTrainerIntent>(), hasLength(1));
    expect(global.values.whereType<OpenChordAnalyzerIntent>(), hasLength(1));
    expect(
      global.values.whereType<SwitchTabIntent>(),
      hasLength(greaterThan(5)),
    );
    expect(dj.values.whereType<SwitchTabIntent>(), hasLength(11));
    expect(
      dj.keys.any(
        (key) => key == const SingleActivator(LogicalKeyboardKey.f12),
      ),
      isTrue,
    );
    expect(
      global.keys.any(
        (key) => key == const SingleActivator(LogicalKeyboardKey.space),
      ),
      isTrue,
    );
  });
}
