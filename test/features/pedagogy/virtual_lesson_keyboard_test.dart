import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/guided_lessons/domain/guided_lesson_entity.dart';
import 'package:tunner/features/guided_lessons/domain/virtual_lesson_keys.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

void main() {
  test('mapa cromático y límites MIDI', () {
    expect(VirtualLessonKeys.midiFor(4, 0), 60);
    expect(VirtualLessonKeys.midiFor(4, 12), 72);
    expect(VirtualLessonKeys.midiFor(-1, 0), 0);
    expect(VirtualLessonKeys.midiFor(9, 0), isNull);
    expect(VirtualLessonKeys.offsetForKey('W'), 1);
    expect(VirtualLessonKeys.offsetForKey('k'), 12);
    expect(VirtualLessonKeys.offsetForKey('z'), isNull);
  });

  test('solo una nota virtual sostenida completa el paso', () {
    final vm = TunerViewModel();
    addTearDown(vm.dispose);
    const lesson = GuidedLessonEntity(
      id: 'virtual-test',
      title: 'La',
      description: '',
      category: GuidedLessonCategory.longTones,
      difficulty: 'Principiante',
      steps: [
        GuidedLessonStepEntity(
          stepIndex: 0,
          instruction: 'Sostener La4',
          targetNoteName: 'La4',
          targetFrequencyHz: 440,
          targetDurationSeconds: 0.2,
          feedbackTip: '',
        ),
      ],
    );
    vm.setVirtualLessonInput(true);
    vm.startGuidedLesson(lesson);
    vm.submitVirtualLessonNote(69, seconds: 0.1);
    expect(vm.activeLessonProgress!.sustainedSeconds, closeTo(0.1, 0.001));
    vm.releaseVirtualLessonNote();
    expect(vm.activeLessonProgress!.sustainedSeconds, 0);
    vm.submitVirtualLessonNote(68, seconds: 0.1);
    expect(vm.activeLessonProgress!.isLessonComplete, isFalse);
    vm.submitVirtualLessonNote(69, seconds: 0.1);
    vm.submitVirtualLessonNote(69, seconds: 0.1);
    expect(vm.activeLessonProgress!.isLessonComplete, isTrue);
    vm.setVirtualLessonInput(false);
  });
}
