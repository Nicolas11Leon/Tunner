import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/tuner/data/tuning_statistics_file_store.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/tuning_session_statistics.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _DirectoryGateway extends NoOpPlatformFileGateway {
  final String directory;
  const _DirectoryGateway(this.directory);
  @override
  Future<String> getDocumentsDirectoryPath() async => directory;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'accumulates valid observations by instrument and bounds history',
    () async {
      final accumulator = TuningStatisticsAccumulator()
        ..start(DateTime.utc(2026));
      accumulator.observe('flute', 2);
      accumulator.observe('flute', -8);
      accumulator.observe('piano', 0);
      accumulator.observe('flute', double.nan);
      final session = accumulator.finish(DateTime.utc(2026, 1, 2))!;
      expect(session.instruments.first.accuracyPercent, 50);
      expect(session.instruments.first.meanAbsoluteCents, 5);
      expect(session.instruments.last.instrumentId, 'piano');
      expect(accumulator.finish(DateTime.utc(2026)), isNull);
      final store = MemoryTuningStatisticsStore();
      for (var i = 0; i < 205; i++) {
        await store.append(session);
      }
      expect(await store.load(), hasLength(200));
    },
  );

  test('file store serializes writes and preserves invalid files', () async {
    final dir = await Directory.systemTemp.createTemp('tunner_stats_');
    addTearDown(() => dir.delete(recursive: true));
    final store = TuningStatisticsFileStore(_DirectoryGateway(dir.path));
    final accumulator = TuningStatisticsAccumulator()
      ..start(DateTime.utc(2026));
    accumulator.observe('flute', 1);
    final session = accumulator.finish(DateTime.utc(2026, 1, 2))!;
    await Future.wait([store.append(session), store.append(session)]);
    expect(await store.load(), hasLength(2));
    final file = File('${dir.path}/${TuningStatisticsFileStore.fileName}');
    await file.writeAsString('invalid');
    await expectLater(store.append(session), throwsFormatException);
    expect(await file.readAsString(), 'invalid');
  });

  test(
    'capture lifecycle saves a session through the injected store',
    () async {
      final pitch = NoOpPitchDetectorService();
      final store = MemoryTuningStatisticsStore();
      final vm = TunerViewModel(
        pitchService: pitch,
        tuningStatisticsStore: store,
      );
      addTearDown(vm.dispose);
      await vm.toggleRecording();
      pitch.onPitchDetected!(440);
      pitch.onPitchDetected!(445);
      await vm.toggleRecording();
      final sessions = await vm.loadTuningStatistics();
      expect(sessions, hasLength(1));
      expect(sessions.single.instruments.single.observations, 2);
    },
  );
}
