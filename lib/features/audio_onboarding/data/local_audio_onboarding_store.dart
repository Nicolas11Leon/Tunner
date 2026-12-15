import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../core/file_system/data/atomic_file_writer.dart';
import '../domain/audio_onboarding_store.dart';

class LocalAudioOnboardingStore implements AudioOnboardingStore {
  final Future<Directory> Function() directoryProvider;
  final AtomicFileWriter writer;

  LocalAudioOnboardingStore({
    Future<Directory> Function()? directoryProvider,
    this.writer = const AtomicFileWriter(),
  }) : directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  Future<File> _file() async {
    final directory = await directoryProvider();
    return File(
      '${directory.path}${Platform.pathSeparator}audio_onboarding_v1',
    );
  }

  @override
  Future<bool> isCompleted() async {
    final file = await _file();
    if (!await file.exists()) return false;
    return (await file.readAsString()).trim() == 'completed';
  }

  @override
  Future<void> markCompleted() async {
    final file = await _file();
    await writer.writeStringAtomically(
      file.path,
      'completed',
      keepBackup: false,
    );
  }
}
