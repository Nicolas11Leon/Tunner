import 'dart:io';
import '../../../features/instrument/domain/instrument_profile_entity.dart';
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../../features/project_format/data/local_project_storage_repository.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/song_library/domain/minus_one_orchestrator.dart';
import '../../../features/song_library/domain/minus_one_session_entity.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../../facade/tunner_headless_facade.dart';

class ProjectLibraryMcpContext {
  final TunnerHeadlessFacade facade;
  final LocalProjectStorageRepository storage;
  final MinusOneOrchestrator minusOneOrchestrator;
  SongPackage? activeSongPackage;
  MixerConsoleEntity activeMixerConsole = MixerConsoleEntity.defaultSetup();
  MinusOneSessionEntity? activeMinusOneSession;

  ProjectLibraryMcpContext({
    required this.facade,
    LocalProjectStorageRepository? storageRepository,
    this.minusOneOrchestrator = const MinusOneOrchestrator(),
  }) : storage =
           storageRepository ??
           LocalProjectStorageRepository(
             baseDirectoryPath: facade.pathGuard.canonicalRootPath,
           );

  static InstrumentProfileEntity? findInstrumentById(String rawId) {
    final normalized = rawId.trim().toLowerCase();
    for (final inst in InstrumentProfileEntity.standardInstruments) {
      if (inst.id.toLowerCase() == normalized ||
          inst.name.toLowerCase() == normalized) {
        return inst;
      }
    }
    return null;
  }

  static Map<String, dynamic> serializeMinusOneSession(
    MinusOneSessionEntity session,
  ) {
    return {
      'songId': session.songId,
      'userTrackId': session.userTrackId,
      'isMinusOneActive': session.isMinusOneActive,
      'isMutedUserTrack': session.isMutedUserTrack,
      'guideTrackVolume': session.guideTrackVolume,
      'totalNotesEvaluated': session.totalNotesEvaluated,
      'hitNotesCount': session.hitNotesCount,
      'accuracyPercentage': session.accuracyPercentage,
      'averageCentsDeviation': session.averageCentsDeviation,
      'rushingCount': session.rushingCount,
      'draggingCount': session.draggingCount,
      'onTimeCount': session.onTimeCount,
      'overallScore': session.overallScore,
      'sessionGrade': session.sessionGrade,
    };
  }

  static TimeSignature? parseTimeSignature(String? raw) {
    if (raw == null || raw.trim().isEmpty) return TimeSignature.commonTime44;
    final parts = raw.trim().split('/');
    if (parts.length != 2) return null;
    final numVal = int.tryParse(parts[0].trim());
    final denVal = int.tryParse(parts[1].trim());
    if (numVal == null || denVal == null) return null;
    if (numVal < 1 || numVal > 32) return null;
    if (denVal != 1 &&
        denVal != 2 &&
        denVal != 4 &&
        denVal != 8 &&
        denVal != 16) {
      return null;
    }
    return TimeSignature(numVal, denVal);
  }

  static String baseName(String path) {
    final sep = Platform.pathSeparator;
    final idx = path.lastIndexOf(sep);
    return idx >= 0 ? path.substring(idx + 1) : path;
  }

  static String toRelativePath(String root, String fullPath) {
    final sep = Platform.pathSeparator;
    final normalizedRoot = root.endsWith(sep) ? root : '$root$sep';
    if (fullPath.startsWith(normalizedRoot)) {
      return fullPath.substring(normalizedRoot.length);
    }
    return fullPath;
  }
}
