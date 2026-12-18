import 'dart:convert';
import 'dart:io';

import '../../../core/logging/domain/i_studio_logger.dart';
import '../domain/dj_midi_mapping_entity.dart';
import '../domain/i_dj_midi_profile_persistence_service.dart';

/// Pure Dart JSON persistence for external USB MIDI controller profiles.
///
/// Stores the active profile ID and all custom saved profiles in a single JSON
/// document on disk (`dart:io`) with an in-memory cache for offline-first use.
class HeadlessDjMidiProfilePersistenceService
    implements IDjMidiProfilePersistenceService {
  final Future<String?> Function()? _documentsPathProvider;
  final String _fileName;
  final IStudioLogger _logger;

  String? _activeProfileId;
  final Map<String, DjMidiProfileEntity> _profiles = {};
  bool _isLoaded = false;

  HeadlessDjMidiProfilePersistenceService({
    Directory? rootDirectory,
    Future<String?> Function()? documentsPathProvider,
    String fileName = 'tunner_dj_midi_profiles.json',
    String? initialJson,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : _documentsPathProvider = rootDirectory != null
           ? (() async => rootDirectory.path)
           : documentsPathProvider,
       _fileName = fileName,
       _logger = logger {
    if (initialJson != null && initialJson.trim().isNotEmpty) {
      _decodeJson(initialJson);
      _isLoaded = true;
    }
  }

  Future<File?> _getTargetFile() async {
    final provider = _documentsPathProvider;
    if (provider == null) return null;
    try {
      final dir = await provider();
      if (dir == null || dir.trim().isEmpty) return null;
      final normalized = dir.endsWith('/') || dir.endsWith('\\')
          ? dir.substring(0, dir.length - 1)
          : dir;
      return File('$normalized/$_fileName');
    } catch (e, st) {
      _logger.warning(
        'HeadlessDjMidiProfilePersistenceService',
        'Error resolviendo ruta MIDI profiles: $e',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  Future<void> _ensureLoaded() async {
    if (_isLoaded) return;
    _isLoaded = true;
    final file = await _getTargetFile();
    if (file != null && await file.exists()) {
      try {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          _decodeJson(raw);
        }
      } catch (e, st) {
        _logger.warning(
          'HeadlessDjMidiProfilePersistenceService',
          'Error leyendo perfiles MIDI: $e',
          error: e,
          stackTrace: st,
        );
      }
    }
    if (_profiles.isEmpty) {
      for (final preset in DjMidiProfileEntity.factoryProfiles()) {
        _profiles[preset.id] = preset;
      }
      _activeProfileId ??= DjMidiProfileEntity.genericDjController().id;
    }
  }

  void _decodeJson(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _activeProfileId = map['activeProfileId'] as String?;
      final list = map['profiles'] as List<dynamic>? ?? const [];
      _profiles.clear();
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final profile = DjMidiProfileEntity.fromJson(item);
        _profiles[profile.id] = profile;
      }
    } catch (e, st) {
      _logger.warning(
        'HeadlessDjMidiProfilePersistenceService',
        'Error decodificando JSON MIDI: $e',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> _flushToDisk() async {
    final file = await _getTargetFile();
    if (file == null) return;
    final payload = jsonEncode({
      'activeProfileId': _activeProfileId,
      'profiles': _profiles.values.map((p) => p.toJson()).toList(),
    });
    try {
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }
      final tmpFile = File('${file.path}.tmp');
      await tmpFile.writeAsString(payload, flush: true);
      await tmpFile.rename(file.path);
    } catch (e, st) {
      _logger.warning(
        'HeadlessDjMidiProfilePersistenceService',
        'Error guardando perfiles MIDI en disco: $e',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<DjMidiProfileEntity> loadActiveProfile() async {
    await _ensureLoaded();
    final active = _activeProfileId != null
        ? _profiles[_activeProfileId]
        : null;
    return active ??
        _profiles.values.firstOrNull ??
        DjMidiProfileEntity.genericDjController();
  }

  @override
  Future<void> saveActiveProfile(DjMidiProfileEntity profile) async {
    await _ensureLoaded();
    _profiles[profile.id] = profile;
    _activeProfileId = profile.id;
    await _flushToDisk();
  }

  @override
  Future<List<DjMidiProfileEntity>> loadAllProfiles() async {
    await _ensureLoaded();
    return List.unmodifiable(_profiles.values);
  }

  @override
  Future<void> saveProfile(DjMidiProfileEntity profile) async {
    await _ensureLoaded();
    _profiles[profile.id] = profile;
    await _flushToDisk();
  }

  @override
  Future<void> deleteProfile(String profileId) async {
    await _ensureLoaded();
    _profiles.remove(profileId);
    if (_activeProfileId == profileId) {
      _activeProfileId = _profiles.keys.firstOrNull;
    }
    await _flushToDisk();
  }

  @override
  Future<void> resetToDefault() async {
    _profiles.clear();
    for (final preset in DjMidiProfileEntity.factoryProfiles()) {
      _profiles[preset.id] = preset;
    }
    _activeProfileId = DjMidiProfileEntity.genericDjController().id;
    _isLoaded = true;
    await _flushToDisk();
  }
}
