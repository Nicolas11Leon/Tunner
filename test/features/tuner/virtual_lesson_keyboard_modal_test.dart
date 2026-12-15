import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/guided_lessons/domain/guided_lesson_entity.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/presentation/widgets/virtual_lesson_keyboard_modal.dart';

void main() {
  testWidgets('inicia lección y libera notas de teclado y puntero', (
    tester,
  ) async {
    final vm = _Tuner();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: VirtualLessonKeyboardModal(viewModel: vm)),
      ),
    );
    expect(find.text('Teclado de práctica'), findsOneWidget);
    await tester.tap(find.text('Iniciar lección'));
    await tester.pump();
    expect(vm.virtual, isTrue);
    expect(find.text('Objetivo: Do'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(vm.notes, contains(60));
    expect(vm.releases, greaterThanOrEqualTo(1));

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Re\nS')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pump();
    expect(vm.notes, contains(62));

    await tester.tap(find.text('Octava 4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Octava 5').last);
    await tester.pumpAndSettle();
    final held = await tester.startGesture(
      tester.getCenter(find.text('Do\nA')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(vm.notes, contains(72));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(vm.virtual, isFalse);
    await held.up();
    vm.dispose();
  });

  testWidgets('abre el modal, cambia lección y cancela una pulsación', (
    tester,
  ) async {
    final vm = _Tuner();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => VirtualLessonKeyboardModal.show(context, vm),
              child: const Text('Abrir teclado'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir teclado'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lección').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Otra lección').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iniciar lección'));
    await tester.pump();
    expect(vm.selected, 'otra');
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Do\nA')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.cancel();
    await tester.pump();
    expect(vm.releases, 1);
    Navigator.of(tester.element(find.text('Iniciar lección'))).pop();
    await tester.pumpAndSettle();
    expect(vm.virtual, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
  });

  testWidgets('sin lecciones no permite iniciar ni emitir notas', (
    tester,
  ) async {
    final vm = _Tuner()..empty = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: VirtualLessonKeyboardModal(viewModel: vm)),
      ),
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Iniciar lección'),
    );
    expect(button.onPressed, isNull);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    expect(vm.notes, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
  });
}

class _Tuner extends ChangeNotifier implements TunerViewModel {
  static const lesson = GuidedLessonEntity(
    id: 'l',
    title: 'Lección',
    description: '',
    category: GuidedLessonCategory.fundamentals,
    difficulty: 'Inicial',
    steps: [
      GuidedLessonStepEntity(
        stepIndex: 0,
        instruction: 'Toca Do',
        targetNoteName: 'Do',
        targetFrequencyHz: 261.63,
        targetDurationSeconds: 2,
        feedbackTip: '',
      ),
    ],
  );
  static const secondLesson = GuidedLessonEntity(
    id: 'otra',
    title: 'Otra lección',
    description: '',
    category: GuidedLessonCategory.fundamentals,
    difficulty: 'Inicial',
    steps: [],
  );
  String? selected;
  bool empty = false;
  bool virtual = false;
  bool active = false;
  int releases = 0;
  final notes = <int>[];
  @override
  List<GuidedLessonEntity> get availableGuidedLessons =>
      empty ? [] : [lesson, secondLesson];
  @override
  bool get hasActiveGuidedLesson => active;
  @override
  GuidedLessonProgressEntity? get activeLessonProgress => active
      ? const GuidedLessonProgressEntity(
          lesson: lesson,
          currentStepIndex: 0,
          sustainedSeconds: 0,
          isStepComplete: false,
          isLessonComplete: false,
        )
      : null;
  @override
  void setVirtualLessonInput(bool enabled) {
    virtual = enabled;
  }

  @override
  void startGuidedLesson(GuidedLessonEntity lesson) {
    selected = lesson.id;
    active = true;
    notifyListeners();
  }

  @override
  void submitVirtualLessonNote(int midi, {required double seconds}) {
    notes.add(midi);
  }

  @override
  void releaseVirtualLessonNote() {
    releases++;
  }

  @override
  Future<void> playMidiNoteTone(int midiNote) async {}
  @override
  Future<void> stopReferenceTone() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
