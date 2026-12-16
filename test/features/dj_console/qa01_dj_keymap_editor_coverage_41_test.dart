import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_keymap_editor_modal.dart';

void main() {
  late DjConsoleViewModel viewModel;

  Future<void> mountEditor(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DjKeymapEditorModal(
            viewModel: viewModel,
            palette: TunnerThemePalette.obsidianStudio,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => viewModel = DjConsoleViewModel());
  tearDown(() => viewModel.dispose());

  testWidgets('category chips filter actions by category', (tester) async {
    await mountEditor(tester);
    expect(
      find.byKey(const Key('rebind_action_deckAPlayPause')),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Deck B'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('rebind_action_deckBPlayPause')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('rebind_action_deckAPlayPause')), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Crossfader'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('rebind_action_crossfaderCenter')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('rebind_action_deckBPlayPause')), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Master'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('rebind_action_toggleMixRecording')),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Todos'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('rebind_action_deckAPlayPause')),
      findsOneWidget,
    );
  });

  testWidgets('key capture ignores key up and assigns on key down', (
    tester,
  ) async {
    await mountEditor(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
    await tester.tap(find.byKey(const Key('rebind_action_deckAPlayPause')));
    await tester.pumpAndSettle();
    expect(find.text('Presiona una tecla'), findsOneWidget);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(find.text('Presiona una tecla'), findsOneWidget);
    expect(
      viewModel.keymapProfile.keyBindings['K'],
      isNot(DjAction.deckAPlayPause),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.text('Presiona una tecla'), findsNothing);
    expect(viewModel.keymapProfile.keyBindings['F12'], DjAction.deckAPlayPause);
  });

  testWidgets('canceling key capture keeps the profile unchanged', (
    tester,
  ) async {
    await mountEditor(tester);
    final originalBindings = Map<String, DjAction>.of(
      viewModel.keymapProfile.keyBindings,
    );
    await tester.tap(find.byKey(const Key('rebind_action_deckAPlayPause')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.text('Presiona una tecla'), findsNothing);
    expect(viewModel.keymapProfile.keyBindings, originalBindings);
  });

  testWidgets('capturing another key adds a binding to the selected action', (
    tester,
  ) async {
    await mountEditor(tester);
    final originalKey = viewModel.keymapProfile.keyBindings.entries
        .firstWhere((entry) => entry.value == DjAction.deckAPlayPause)
        .key;
    await tester.tap(find.widgetWithText(ChoiceChip, 'Deck B'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rebind_action_deckBPlayPause')));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
    expect(viewModel.keymapProfile.keyBindings['K'], DjAction.deckBPlayPause);
    expect(
      viewModel.keymapProfile.keyBindings[originalKey],
      DjAction.deckAPlayPause,
    );
  });

  testWidgets('unassigned actions show fallback and reset restores defaults', (
    tester,
  ) async {
    var profile = viewModel.keymapProfile;
    final playPauseKeys = profile.keyBindings.entries
        .where((entry) => entry.value == DjAction.deckAPlayPause)
        .map((entry) => entry.key)
        .toList();
    for (final key in playPauseKeys) {
      profile = profile.unbindKey(key);
    }
    viewModel.orchestrator.setKeymapProfile(profile);
    await mountEditor(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Deck A'));
    await tester.pumpAndSettle();
    expect(find.text('Sin asignar'), findsWidgets);
    await tester.tap(find.byKey(const Key('reset_keymap_btn')));
    await tester.pumpAndSettle();
    expect(
      viewModel.keymapProfile.keyBindings.values,
      contains(DjAction.deckAPlayPause),
    );
    expect(
      viewModel.keymapProfile.keyBindings.values,
      contains(DjAction.deckAPlayPause),
    );
  });
}
