import 'timeline_project_entity.dart';

abstract interface class IMediaVaultSessionRecovery {
  Future<TimelineProjectEntity?> load();
  void schedule(TimelineProjectEntity timeline);
  Future<void> close();
}
