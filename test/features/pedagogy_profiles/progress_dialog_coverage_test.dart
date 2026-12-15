import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/practice_motivation.dart';
import 'package:tunner/features/pedagogy_profiles/domain/learner_profile_entity.dart';
import 'package:tunner/features/pedagogy_profiles/domain/student_profile.dart';
import 'package:tunner/features/pedagogy_profiles/presentation/student_profiles_dialog.dart';
import 'package:tunner/features/tuner/presentation/controllers/student_profile_session.dart';
import 'package:tunner/features/tuner/presentation/widgets/practice_motivation_modal.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _Motivation implements TunerViewModel {
  @override
  PracticeMotivationLedger practiceMotivation = PracticeMotivationLedger();
  @override
  String? practiceMotivationError;
  bool fail = false;

  @override
  Future<void> loadPracticeMotivation() async {
    if (fail) throw StateError('load failed');
  }

  @override
  Future<void> setWeeklyPracticeGoal(int goal) async {
    if (fail) throw StateError('save failed');
    practiceMotivation = practiceMotivation.withGoal(goal);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Profiles implements StudentProfileSession {
  final progress = StudentProgress(learningStyle: LearnerProfileEntity.adult());
  @override
  StudentLibrary? library;
  @override
  String? error;

  _Profiles() {
    library = StudentLibrary('a', [
      StudentProfile('a', 'Ana', progress),
      StudentProfile('b', 'Bruno', progress),
    ]);
  }

  @override
  Future<void> select(String id) async {
    library = StudentLibrary(id, library!.students);
  }

  @override
  Future<void> create(String name) async {
    if (name.trim().isEmpty) throw const FormatException('Nombre inválido');
    library = StudentLibrary('c', [
      ...library!.students,
      StudentProfile('c', name, progress),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('adjusts weekly goal and displays storage errors', (
    tester,
  ) async {
    final vm = _Motivation();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PracticeMotivationModal(viewModel: vm)),
      ),
    );
    await tester.pump();
    expect(find.text('Progreso de práctica'), findsOneWidget);
    expect(find.textContaining('Meta semanal: 0 / 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Aumentar meta'));
    await tester.pump();
    expect(vm.practiceMotivation.weeklyGoal, 4);
    await tester.tap(find.byTooltip('Reducir meta'));
    await tester.pump();
    expect(vm.practiceMotivation.weeklyGoal, 3);
    vm.fail = true;
    await tester.tap(find.byTooltip('Aumentar meta'));
    await tester.pump();
    expect(find.textContaining('save failed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PracticeMotivationModal(viewModel: vm)),
      ),
    );
    await tester.pump();
    expect(find.textContaining('load failed'), findsOneWidget);
  });

  testWidgets('selects and creates students with validation', (tester) async {
    final session = _Profiles();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StudentProfilesDialog(session: session)),
      ),
    );
    expect(find.text('Ana'), findsOneWidget);
    await tester.tap(find.text('Bruno'));
    await tester.pump();
    expect(session.library!.activeId, 'b');
    await tester.tap(find.text('Crear estudiante'));
    await tester.pump();
    expect(find.textContaining('Nombre inválido'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Carla');
    await tester.tap(find.text('Crear estudiante'));
    await tester.pump();
    expect(session.library!.activeId, 'c');
    expect(find.text('Carla'), findsOneWidget);
    expect(find.textContaining('Nombre inválido'), findsNothing);
  });
}
