import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/offline_wav_decoder.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/file_system/data/local_disk_studio_file_system_repository.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_live_mix_recorder_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/dj_session_cue_sheet.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_session_recorder_controls.dart';

void main() {
  group('DJ-13: 24-bit WAV Session Recording & Cue Sheet Tests', () {
    test('DjSessionCueMarker formats MM:SS:FF at 75 CD frames/sec', () {
      expect(DjSessionCueMarker.formatCueTimestamp(0), '00:00:00');
      expect(DjSessionCueMarker.formatCueTimestamp(-500), '00:00:00');
      expect(DjSessionCueMarker.formatCueTimestamp(1000), '00:01:00');
      expect(DjSessionCueMarker.formatCueTimestamp(60500), '01:00:37');
      expect(DjSessionCueMarker.formatCueTimestamp(3661999), '61:01:74');
    });

    test(
      'DjSessionCueSheet renders valid CDRWIN .cue content and sanitizes fields',
      () {
        final sheet = DjSessionCueSheet(
          audioFileName: 'night_set.wav',
          sessionTitle: 'Live "Warehouse" Set\nPart 1',
          sessionPerformer: 'DJ Tunner',
          markers: const [
            DjSessionCueMarker(
              deckId: 'A',
              title: 'Opening "Deep" Track',
              performer: 'Artist A',
              offsetMs: 0,
              source: 'initial',
            ),
            DjSessionCueMarker(
              deckId: 'B',
              title: 'Peak Hour\r\nAnthem',
              performer: 'Artist B',
              offsetMs: 125500,
              source: 'crossfader',
            ),
          ],
        );

        final rendered = sheet.render();
        expect(rendered, contains('PERFORMER "DJ Tunner"'));
        expect(rendered, contains('TITLE "Live \'Warehouse\' Set Part 1"'));
        expect(rendered, contains('FILE "night_set.wav" WAVE'));
        expect(rendered, contains('  TRACK 01 AUDIO'));
        expect(rendered, contains('    TITLE "Opening \'Deep\' Track"'));
        expect(rendered, contains('    PERFORMER "Artist A"'));
        expect(rendered, contains('    INDEX 01 00:00:00'));
        expect(rendered, contains('  TRACK 02 AUDIO'));
        expect(rendered, contains('    TITLE "Peak Hour Anthem"'));
        expect(rendered, contains('    PERFORMER "Artist B"'));
        expect(rendered, contains('    INDEX 01 02:05:37'));
      },
    );

    test('DjSessionCueSheet.companionCuePath derives .cue path cleanly', () {
      expect(
        DjSessionCueSheet.companionCuePath('sessions/dj_mix_01.wav'),
        'sessions/dj_mix_01.cue',
      );
      expect(DjSessionCueSheet.companionCuePath('dj_mix_01'), 'dj_mix_01.cue');
    });

    test(
      'DjLiveMixRecorderEntity pause/resume excludes paused time and ignores paused chunks',
      () {
        var recorder = const DjLiveMixRecorderEntity().start(1000);
        expect(recorder.isRecording, isTrue);
        expect(recorder.isPaused, isFalse);
        expect(recorder.isActivelyRecording, isTrue);
        expect(recorder.format, DjSessionRecordingFormat.wav24Bit);

        recorder = recorder.appendChunk(
          Float32List.fromList([0.25, -0.25]),
          3000,
        );
        expect(recorder.durationMs, 2000);
        expect(recorder.totalRecordedSamples, 2);

        // Pause at t=4000 (elapsed 3000ms)
        recorder = recorder.pause(4000);
        expect(recorder.isRecording, isTrue);
        expect(recorder.isPaused, isTrue);
        expect(recorder.isActivelyRecording, isFalse);
        expect(recorder.durationMs, 3000);

        // Chunks while paused must be ignored
        recorder = recorder.appendChunk(Float32List.fromList([0.9, 0.9]), 6000);
        expect(recorder.totalRecordedSamples, 2);
        expect(recorder.currentOffsetMs(6000), 3000);

        // Resume at t=9000 (paused for 5000ms)
        recorder = recorder.resume(9000);
        expect(recorder.isPaused, isFalse);
        expect(recorder.isActivelyRecording, isTrue);
        expect(recorder.pausedAccumulatedMs, 5000);

        // At t=11000, active duration = 11000 - 1000 - 5000 = 5000ms
        recorder = recorder.appendChunk(Float32List.fromList([0.5]), 11000);
        expect(recorder.durationMs, 5000);
        expect(recorder.totalRecordedSamples, 3);
      },
    );

    test(
      'DjPerformanceOrchestrator records automatic track-load and crossfader cue markers',
      () {
        int fakeClockMs = 10000;
        final orchestrator = DjPerformanceOrchestrator(
          deckA: const DjDeckEntity(
            deckId: 'A',
            trackTitle: 'Intro Pad',
            artist: 'Solis',
            isPlaying: true,
          ),
          deckB: const DjDeckEntity(
            deckId: 'B',
            trackTitle: 'Bassline Drop',
            artist: 'Vega',
            isPlaying: true,
          ),
          recordingClock: () => fakeClockMs,
        );

        // Start on Deck A side
        orchestrator.setCrossfaderPosition(-0.8);
        orchestrator.startRecording(fakeClockMs);
        expect(orchestrator.recorder.cueMarkers, hasLength(1));
        expect(orchestrator.recorder.cueMarkers.first.title, 'Intro Pad');
        expect(orchestrator.recorder.cueMarkers.first.offsetMs, 0);

        // Crossfade to Deck B at +30s
        fakeClockMs = 40000;
        orchestrator.setCrossfaderPosition(0.6);
        expect(orchestrator.recorder.cueMarkers, hasLength(2));
        expect(orchestrator.recorder.cueMarkers[1].deckId, 'B');
        expect(orchestrator.recorder.cueMarkers[1].title, 'Bassline Drop');
        expect(orchestrator.recorder.cueMarkers[1].performer, 'Vega');
        expect(orchestrator.recorder.cueMarkers[1].offsetMs, 30000);
        expect(orchestrator.recorder.cueMarkers[1].source, 'crossfader');

        // Load a new track onto audible Deck B at +75.5s
        fakeClockMs = 85500;
        orchestrator.loadTrack(
          'B',
          title: 'Closing Horizon',
          artist: 'Nova',
          bpm: 126.0,
          durationMs: 240000,
        );
        expect(orchestrator.recorder.cueMarkers, hasLength(3));
        expect(orchestrator.recorder.cueMarkers[2].title, 'Closing Horizon');
        expect(orchestrator.recorder.cueMarkers[2].performer, 'Nova');
        expect(orchestrator.recorder.cueMarkers[2].offsetMs, 75500);
        expect(orchestrator.recorder.cueMarkers[2].source, 'track_load');

        final cueText = orchestrator.buildRecordingCueSheet(
          audioFileName: 'club_set.wav',
        );
        expect(cueText, contains('INDEX 01 00:00:00'));
        expect(cueText, contains('INDEX 01 00:30:00'));
        expect(cueText, contains('INDEX 01 01:15:37'));
      },
    );

    test(
      'DjConsoleViewModel encodes 24-bit PCM WAV and saves companion .cue file',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'tunner_dj13_test_',
        );
        final vm = DjConsoleViewModel(
          fileSystemRepository: LocalDiskStudioFileSystemRepository(
            customRootPath: tempDir.path,
          ),
        );

        try {
          vm.loadTrackSimple(
            'A',
            title: 'Deep Horizon',
            bpm: 124.0,
            artist: 'Kairo',
            reloadAudioPlayer: false,
          );
          vm.startRecording();
          expect(vm.recorder.format, DjSessionRecordingFormat.wav24Bit);

          final pcmChunk = Float32List.fromList([0.0, 0.5, -0.5, 0.25, -0.75]);
          vm.orchestrator.appendRecordingChunk(
            pcmChunk,
            vm.recorder.startTimeMs + 2000,
          );
          vm.addRecordingCueMarker(
            deckId: 'B',
            title: 'Second Chapter',
            performer: 'Lyra',
          );

          final wavBytes = vm.stopRecording();
          expect(wavBytes, isNotNull);

          // Verify 24-bit RIFF/WAVE header (44 bytes + 5 samples * 3 bytes = 59 bytes)
          expect(wavBytes!.length, 44 + pcmChunk.length * 3);
          expect(String.fromCharCodes(wavBytes.sublist(0, 4)), 'RIFF');
          expect(String.fromCharCodes(wavBytes.sublist(8, 12)), 'WAVE');

          final view = ByteData.sublistView(wavBytes);
          expect(view.getUint16(20, Endian.little), 1); // PCM
          expect(view.getUint16(22, Endian.little), 1); // Mono
          expect(
            view.getUint16(32, Endian.little),
            3,
          ); // BlockAlign = 3 bytes/frame
          expect(view.getUint16(34, Endian.little), 24); // 24-bit PCM
          expect(view.getUint32(40, Endian.little), pcmChunk.length * 3);

          final decoded = OfflineWavDecoder.decodeStrict(wavBytes);
          expect(decoded.bitsPerSample, 24);
          expect(decoded.frameCount, pcmChunk.length);
          for (int i = 0; i < pcmChunk.length; i++) {
            expect(decoded.samples[i], closeTo(pcmChunk[i], 1e-4));
          }

          final saved = await vm.saveRecordingToDisk(
            'sessions/dj13_mix.wav',
            includeCueSheet: true,
          );
          expect(saved, isTrue);

          final wavFile = File('${tempDir.path}/sessions/dj13_mix.wav');
          final cueFile = File('${tempDir.path}/sessions/dj13_mix.cue');
          expect(wavFile.existsSync(), isTrue);
          expect(cueFile.existsSync(), isTrue);

          final cueContent = cueFile.readAsStringSync();
          expect(cueContent, contains('FILE "dj13_mix.wav" WAVE'));
          expect(cueContent, contains('TITLE "Deep Horizon"'));
          expect(cueContent, contains('TITLE "Second Chapter"'));
        } finally {
          vm.dispose();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        }
      },
    );

    testWidgets(
      'DjSessionRecorderControls wires start, pause, resume, cue, format, and export',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('tunner_dj13_ui_');
        final vm = DjConsoleViewModel(
          fileSystemRepository: LocalDiskStudioFileSystemRepository(
            customRootPath: tempDir.path,
          ),
        );
        addTearDown(() {
          vm.dispose();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListenableBuilder(
                listenable: vm,
                builder: (context, _) => DjSessionRecorderControls(
                  viewModel: vm,
                  tokens: StudioDesignTokens.studioDark,
                ),
              ),
            ),
          ),
        );

        // Toggle format 24b -> 16b -> 24b
        expect(find.text('24b'), findsOneWidget);
        await tester.tap(find.byKey(const Key('toggle_recording_format_btn')));
        await tester.pump();
        expect(vm.recorder.format, DjSessionRecordingFormat.wav16Bit);
        expect(find.text('16b'), findsOneWidget);
        await tester.tap(find.byKey(const Key('toggle_recording_format_btn')));
        await tester.pump();
        expect(vm.recorder.format, DjSessionRecordingFormat.wav24Bit);

        // Start recording
        await tester.tap(find.byKey(const Key('toggle_live_recording_btn')));
        await tester.pump();
        expect(vm.recorder.isRecording, isTrue);
        expect(
          find.byKey(const Key('pause_resume_recording_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('add_recording_cue_marker_btn')),
          findsOneWidget,
        );

        // Pause & resume
        await tester.tap(find.byKey(const Key('pause_resume_recording_btn')));
        await tester.pump();
        expect(vm.recorder.isPaused, isTrue);
        await tester.tap(find.byKey(const Key('pause_resume_recording_btn')));
        await tester.pump();
        expect(vm.recorder.isPaused, isFalse);

        // Add manual cue marker and append audio
        vm.orchestrator.appendRecordingChunk(
          Float32List.fromList([0.1, -0.1, 0.2]),
          vm.recorder.startTimeMs + 1000,
        );
        await tester.tap(find.byKey(const Key('add_recording_cue_marker_btn')));
        await tester.pump();
        expect(vm.recorder.cueMarkers.length, 2);

        // Stop recording -> export button appears
        await tester.tap(find.byKey(const Key('toggle_live_recording_btn')));
        await tester.pump();
        expect(vm.recorder.isRecording, isFalse);
        expect(
          find.byKey(const Key('export_recording_session_btn')),
          findsOneWidget,
        );
      },
    );
  });
}
