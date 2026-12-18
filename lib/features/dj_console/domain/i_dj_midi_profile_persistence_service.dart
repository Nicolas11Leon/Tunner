import 'dj_midi_mapping_entity.dart';

/// Domain contract for persisting and loading external USB MIDI controller profiles.
abstract class IDjMidiProfilePersistenceService {
  Future<DjMidiProfileEntity> loadActiveProfile();
  Future<void> saveActiveProfile(DjMidiProfileEntity profile);
  Future<List<DjMidiProfileEntity>> loadAllProfiles();
  Future<void> saveProfile(DjMidiProfileEntity profile);
  Future<void> deleteProfile(String profileId);
  Future<void> resetToDefault();
}

/// In-memory no-op implementation for headless initialization without disk I/O.
class NoOpDjMidiProfilePersistenceService
    implements IDjMidiProfilePersistenceService {
  const NoOpDjMidiProfilePersistenceService();

  @override
  Future<DjMidiProfileEntity> loadActiveProfile() async =>
      DjMidiProfileEntity.genericDjController();

  @override
  Future<void> saveActiveProfile(DjMidiProfileEntity profile) async {}

  @override
  Future<List<DjMidiProfileEntity>> loadAllProfiles() async =>
      DjMidiProfileEntity.factoryProfiles();

  @override
  Future<void> saveProfile(DjMidiProfileEntity profile) async {}

  @override
  Future<void> deleteProfile(String profileId) async {}

  @override
  Future<void> resetToDefault() async {}
}
