import 'dart:async';

import '../../../pedagogy_profiles/domain/i_student_profile_store.dart';
import '../../../pedagogy/domain/practice_motivation.dart';
import '../../../pedagogy_profiles/domain/student_profile.dart';
import '../../../pedagogy_profiles/domain/learner_profile_entity.dart';
import 'tuner_vm_context.dart';

/// Coordinates the active student's progress with the shared practice state.
class StudentProfileSession {
  final TunerVmContext _ctx;
  final IStudentProfileStore _store;
  StudentLibrary? _library;
  Future<void>? _tail;
  bool _writable = false;
  String? error;

  StudentProfileSession(this._ctx, this._store);

  StudentLibrary? get library => _library;

  StudentProgress _capture() => StudentProgress(
    learningStyle: _ctx.learnerProfile,
    reports: List.of(_ctx.sessionHistory),
    earItems: _ctx.ebbinghausEngine.exportItemsJson(),
    taskStatuses: Map.of(_ctx.taskStatuses),
    completedLessons: List.of(_ctx.completedLessonIds),
    motivation: _ctx.motivationStore.ledger,
  );

  Future<void> _apply(StudentProgress progress) async {
    var motivation = progress.motivation ?? PracticeMotivationLedger();
    if (progress.motivation == null) {
      for (final report in progress.reports.where((r) => r.totalNotes > 0)) {
        motivation = motivation.withSession(report.timestamp);
      }
    }
    await _ctx.motivationStore.replace(motivation);
    _ctx.learnerProfile = progress.learningStyle;
    _ctx.isSmartWaitEnabled = progress.learningStyle.enableSmartWait;
    _ctx.sessionHistory
      ..clear()
      ..addAll(progress.reports);
    _ctx.lastReport = _ctx.sessionHistory.isEmpty
        ? null
        : _ctx.sessionHistory.last;
    _ctx.ebbinghausEngine.resetToCanonical();
    _ctx.ebbinghausEngine.restoreFromItemsJson(progress.earItems);
    _ctx.taskStatuses
      ..clear()
      ..addAll(progress.taskStatuses);
    _ctx.completedLessonIds
      ..clear()
      ..addAll(progress.completedLessons);
    _ctx.consecutiveSuccesses = 0;
    _ctx.consecutiveErrors = 0;
  }

  Future<void> load() async {
    try {
      await _ctx.motivationStore.load(
        _ctx.sessionHistory
            .where((r) => r.totalNotes > 0)
            .map((r) => r.timestamp),
      );
      final saved = await _store.load();
      _library =
          saved ??
          StudentLibrary('default', [
            StudentProfile('default', 'Estudiante principal', _capture()),
          ]);
      _writable = true;
      if (saved != null) {
        await _apply(
          saved.students.firstWhere((s) => s.id == saved.activeId).progress,
        );
      }
    } catch (e) {
      error = 'No se pudo leer la biblioteca de estudiantes: $e';
    }
    _ctx.notifyListeners();
  }

  Future<void> _save(StudentLibrary library) {
    final previous = _tail;
    final operation = previous == null
        ? Future<void>.sync(() => _store.save(library))
        : previous.then((_) => _store.save(library));
    _tail = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> persist() async {
    final current = _library;
    if (!_writable || current == null) return;
    await _ctx.motivationStore.load(const []);
    final next = StudentLibrary(current.activeId, [
      for (final s in current.students)
        s.id == current.activeId ? s.withProgress(_capture()) : s,
    ]);
    _library = next;
    try {
      await _save(next);
      error = null;
    } catch (e) {
      error = 'No se pudo guardar el progreso: $e';
      _ctx.notifyListeners();
    }
  }

  Future<void> select(String id) async {
    final current = _library;
    if (!_writable || current == null || current.activeId == id) return;
    final target = current.students.firstWhere((s) => s.id == id);
    await persist();
    if (error != null) throw StateError(error!);
    final next = StudentLibrary(id, _library!.students);
    await _save(next);
    _library = next;
    await _apply(target.progress);
    _ctx.notifyListeners();
    await _ctx.triggerAutoSave();
  }

  Future<void> create(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 80) {
      throw const FormatException('Nombre inválido.');
    }
    final current = _library;
    if (!_writable || current == null) {
      throw StateError(error ?? 'Biblioteca no disponible.');
    }
    if (current.students.length >= 32) {
      throw StateError('Límite de estudiantes alcanzado.');
    }
    await persist();
    if (error != null) throw StateError(error!);
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final profile = StudentProfile(
      id,
      trimmed,
      StudentProgress(learningStyle: LearnerProfileEntity.adult()),
    );
    final next = StudentLibrary(id, [..._library!.students, profile]);
    await _save(next);
    _library = next;
    await _apply(profile.progress);
    _ctx.notifyListeners();
    await _ctx.triggerAutoSave();
  }
}
