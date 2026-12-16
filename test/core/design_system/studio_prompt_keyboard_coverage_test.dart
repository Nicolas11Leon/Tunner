import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';

void main() {
  testWidgets('prompt supports keyboard selection, completion and help', (
    tester,
  ) async {
    String? executed;
    int help = 0;
    final suggestions = [
      PromptSuggestion(
        id: 'a',
        trigger: '/',
        command: '/afinar',
        title: 'Afinar',
        description: 'Tono',
        category: 'Audio',
        onExecute: (raw) => executed = raw,
      ),
      PromptSuggestion(
        id: 'b',
        trigger: '/',
        command: '/metro',
        title: 'Metro',
        description: 'Pulso',
        category: 'Audio',
        onExecute: (raw) => executed = raw,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudioCommandPromptBar(
            suggestions: suggestions,
            onOpenHelp: () => help++,
            onCommandExecuted: (raw) => executed = raw,
          ),
        ),
      ),
    );
    final input = find.byKey(const Key('studio_command_prompt_input'));
    await tester.enterText(input, '/');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.text('/metro '), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(executed, '/metro ');
    await tester.enterText(input, '/help');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(help, 1);
    await tester.enterText(input, 'comando desconocido');
    await tester.pump();
    expect(find.textContaining('No se encontraron comandos'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(executed, 'comando desconocido');
    await tester.enterText(input, '/');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('COMANDOS (2)'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
