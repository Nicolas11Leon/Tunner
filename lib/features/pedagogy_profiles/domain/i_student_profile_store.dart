import 'student_profile.dart';

abstract interface class IStudentProfileStore {
  Future<StudentLibrary?> load();
  Future<void> save(StudentLibrary library);
}

class NoOpStudentProfileStore implements IStudentProfileStore {
  const NoOpStudentProfileStore();
  @override
  Future<StudentLibrary?> load() async => null;
  @override
  Future<void> save(StudentLibrary library) async {}
}
