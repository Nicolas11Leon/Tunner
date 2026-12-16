import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/audio/domain/i_audio_transcoder_port.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/features/tuner/presentation/controllers/tuner_score_drag_drop_handler.dart';
import 'package:tunner/features/tuner/presentation/controllers/tuner_vm_context.dart';
import 'package:tunner/features/universal_importer/domain/i_score_parser_service.dart';
import 'package:tunner/features/universal_importer/domain/parsed_score_result_entity.dart';

SongPackage _package(String id, String title, {int measureCount = 1}) =>
    SongPackage(
      id: id,
      title: title,
      composer: 'Test',
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.beginner,
      defaultBpm: 90,
      tracks: const [],
      score: HierarchicalScore(
        title: title,
        baseBpm: 90,
        measures: [
          for (var i = 0; i < measureCount; i++)
            MeasureEntity(
              index: i,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                ),
              ],
            ),
        ],
      ),
    );

class _MemoryFileGateway extends NoOpPlatformFileGateway
    implements IStudioFileBytesReader {
  final Map<String, Uint8List> files;
  _MemoryFileGateway(this.files);

  @override
  Future<Uint8List?> readFileBytes(String filePath) async => files[filePath];
}

class _MemoryAudioTranscoder implements IAudioTranscoderPort {
  Uint8List? output = Uint8List.fromList([10, 11]);
  String? requestedExtension;

  @override
  bool isSupportedCompressedExtension(String extension) =>
      const {'mp3', 'flac'}.contains(extension.toLowerCase());

  @override
  Future<Uint8List?> transcodeToWav16BitPcm(
    Uint8List inputBytes, {
    required String fileExtension,
    int targetSampleRate = 44100,
    int channels = 1,
  }) async {
    requestedExtension = fileExtension;
    return output;
  }
}

class _MemoryScoreParser implements IScoreParserService {
  final ParsedScoreResult result;
  Uint8List? parsedBytes;
  String? parsedFileName;
  bool throwOnParse = false;

  _MemoryScoreParser(this.result);

  @override
  bool canParse(String fileName, Uint8List bytes) => true;

  @override
  Future<ParsedScoreResult> parseScoreData({
    required Uint8List bytes,
    required String fileName,
  }) async {
    parsedBytes = bytes;
    parsedFileName = fileName;
    if (throwOnParse) throw StateError('invalid score');
    return result;
  }
}

class _MemoryFileSystemRepository extends NoOpStudioFileSystemRepository {
  final Map<String, Uint8List> files;
  bool throwOnRead = false;

  _MemoryFileSystemRepository(this.files);

  @override
  Future<Uint8List> readFile(String relativePath) async {
    if (throwOnRead) throw StateError('missing virtual file');
    return files[relativePath] ?? Uint8List(0);
  }
}

class _MemoryWorkspaceFileSystem extends NoOpStudioWorkspaceFileSystem {
  @override
  final _MemoryFileSystemRepository fileSystemRepository;

  _MemoryWorkspaceFileSystem(this.fileSystemRepository);
}

void main() {
  group('QA-01 TunerScoreDragDropHandler', () {
    late TunerVmContext context;
    late TunerScoreDragDropHandler handler;
    late List<SongPackage> loaded;
    late List<SongPackage> added;
    late List<(Uint8List, String)> imported;
    late Map<String, Uint8List> fileBytes;
    late Map<String, Uint8List> workspaceBytes;
    late _MemoryAudioTranscoder transcoder;
    late _MemoryScoreParser parser;
    late _MemoryFileSystemRepository workspaceRepository;
    late ParsedScoreResult? importResult;
    var commits = 0;

    setUp(() {
      loaded = [];
      added = [];
      imported = [];
      fileBytes = {};
      workspaceBytes = {};
      transcoder = _MemoryAudioTranscoder();
      final parsedPackage = _package('parsed', 'Importada', measureCount: 2);
      parser = _MemoryScoreParser(
        ParsedScoreResult(
          package: parsedPackage,
          format: 'MusicXML',
          totalMeasures: 2,
          totalNotes: 2,
        ),
      );
      workspaceRepository = _MemoryFileSystemRepository(workspaceBytes);
      importResult = ParsedScoreResult(
        package: parsedPackage,
        format: 'MusicXML',
        totalMeasures: 2,
        totalNotes: 2,
      );
      commits = 0;
      context = TunerVmContext(
        platformFileGateway: _MemoryFileGateway(fileBytes),
        workspaceFileSystem: _MemoryWorkspaceFileSystem(workspaceRepository),
        audioTranscoder: transcoder,
        scoreImporterService: parser,
      );
      context.activePackage = _package('active', 'Activa');
      handler = TunerScoreDragDropHandler(
        context: context,
        commitActiveScoreMutation: () => commits++,
        loadSongPackage: loaded.add,
        addSongPackage: added.add,
        importScoreFromBytes: (bytes, name) async {
          imported.add((bytes, name));
          return importResult;
        },
      );
    });

    tearDown(() => context.dispose());

    StudioDropAction action(String id) =>
        StudioDropAction(actionId: id, label: id, description: '');

    test(
      'appending an empty score is a no-op; appended measures are reindexed',
      () {
        final initialMeasures = context.activePackage.score.measures;
        expect(
          handler.appendMeasuresFromScore(
            HierarchicalScore(title: 'Empty', baseBpm: 90, measures: const []),
          ),
          0,
        );
        expect(commits, 0);

        final incoming = _package('incoming', 'Nueva', measureCount: 2).score;
        expect(handler.appendMeasuresFromScore(incoming), 2);
        expect(context.activePackage.score.measures, hasLength(3));
        expect(context.activePackage.score.measures.map((m) => m.index), [
          0,
          1,
          2,
        ]);
        expect(initialMeasures, hasLength(1));
        expect(commits, 1);
      },
    );

    test(
      'drop bytes prefer inline data and fall back to local file reader',
      () async {
        const inline = [1, 2, 3];
        final inlinePayload = StudioDragPayload(
          id: 'inline',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'score',
          bytes: Uint8List.fromList(inline),
          filePath: '/ignored.musicxml',
        );
        expect(await handler.resolveDropPayloadBytes(inlinePayload), inline);

        fileBytes['/scores/song.musicxml'] = Uint8List.fromList([4, 5]);
        workspaceBytes['virtual/song.musicxml'] = Uint8List.fromList([6, 7]);
        final pathPayload = StudioDragPayload(
          id: 'path',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Song',
          filePath: '/scores/song.musicxml',
          metadata: {'relativePath': 'virtual/song.musicxml'},
        );
        expect(await handler.resolveDropPayloadBytes(pathPayload), [6, 7]);
        workspaceRepository.throwOnRead = true;
        expect(await handler.resolveDropPayloadBytes(pathPayload), [4, 5]);
        expect(await handler.resolveDropPayloadBytes(inlinePayload), inline);
      },
    );

    test(
      'package lookup accepts direct metadata, IDs and normalized title',
      () {
        final pkg = _package('workspace-id', 'Nocturno');
        context.workspaceScores.add(pkg);

        expect(
          handler.resolveSongPackageFromPayload(
            StudioDragPayload(
              id: 'direct',
              kind: StudioDragPayloadKind.alexandriaSong,
              title: 'Directo',
              metadata: {'songPackage': pkg},
            ),
          ),
          same(pkg),
        );
        expect(
          handler.resolveSongPackageFromPayload(
            StudioDragPayload(
              id: 'missing',
              kind: StudioDragPayloadKind.scoreFile,
              title: 'Otro',
              metadata: {'packageId': 'workspace-id'},
            ),
          ),
          same(pkg),
        );
        expect(
          handler.resolveSongPackageFromPayload(
            StudioDragPayload(
              id: 'missing',
              kind: StudioDragPayloadKind.scoreFile,
              title: '  NOCTURNO ',
            ),
          ),
          same(pkg),
        );
        expect(
          handler.resolveSongPackageFromPayload(
            StudioDragPayload(
              id: 'none',
              kind: StudioDragPayloadKind.scoreFile,
              title: 'No existe',
            ),
          ),
          isNull,
        );
      },
    );

    test(
      'Alexandria drop loads or appends the package according to action',
      () async {
        final pkg = _package('alexandria', 'Preludio', measureCount: 2);
        final payload = StudioDragPayload(
          id: 'alexandria',
          kind: StudioDragPayloadKind.alexandriaSong,
          title: pkg.title,
          metadata: {'songPackage': pkg},
        );

        final openResult = await handler.handleNotationDrop(
          payload,
          action('open_score'),
          StudioDropModifier.none,
        );
        expect(openResult.success, isTrue);
        expect(loaded.single, same(pkg));

        final appendResult = await handler.handleNotationDrop(
          payload,
          action('append_score_editor'),
          StudioDropModifier.none,
        );
        expect(appendResult.success, isTrue);
        expect(appendResult.undoLabel, 'Deshacer anexado');
        expect(context.activePackage.score.measures, hasLength(3));
        expect(commits, 1);
      },
    );

    test(
      'unresolved notation payload returns a failure without side effects',
      () async {
        final result = await handler.handleNotationDrop(
          StudioDragPayload(
            id: 'unknown',
            kind: StudioDragPayloadKind.scoreFile,
            title: 'missing.musicxml',
          ),
          action('open_score'),
          StudioDropModifier.none,
        );

        expect(result.success, isFalse);
        expect(result.message, contains('No se encontró contenido'));
        expect(loaded, isEmpty);
        expect(commits, 0);
      },
    );

    test('notation bytes are opened with a normalized filename', () async {
      final result = await handler.handleNotationDrop(
        StudioDragPayload(
          id: 'xml',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Score',
          bytes: Uint8List.fromList([2, 3]),
          filePath: r'C:\imports\Score.MusicXML',
        ),
        action('open_score'),
        StudioDropModifier.none,
      );

      expect(result.success, isTrue);
      expect(imported.single.$2, 'Score.MusicXML');
      expect(
        result.message,
        contains('Partitura "Importada" abierta (2 compases)'),
      );
    });

    test('notation bytes append when Shift modifier requests it', () async {
      final result = await handler.handleNotationDrop(
        StudioDragPayload(
          id: 'append-xml',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Score',
          bytes: Uint8List.fromList([2, 3]),
          filePath: '/imports/Score.musicxml',
        ),
        action('open_score'),
        StudioDropModifier.shiftAppend,
      );

      expect(result.success, isTrue);
      expect(result.message, contains('Anexados 2 compases'));
      expect(context.activePackage.score.measures, hasLength(3));
      expect(commits, 1);
    });

    test('notation parser failures return the importer error', () async {
      importResult = null;
      context.lastImportError = 'parser rechazó el archivo';

      final result = await handler.handleNotationDrop(
        StudioDragPayload(
          id: 'bad-xml',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Broken',
          bytes: Uint8List.fromList([2]),
        ),
        action('open_score'),
        StudioDropModifier.none,
      );

      expect(result.success, isFalse);
      expect(result.message, 'parser rechazó el archivo');
    });

    test(
      'audio transcription resolves extension and imports payload bytes',
      () async {
        final bytes = Uint8List.fromList([7, 8, 9]);
        final result = await handler.handleAudioTranscriptionDrop(
          StudioDragPayload(
            id: 'audio',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Take',
            filePath: r'C:\takes\Take.WAV',
            bytes: bytes,
          ),
          action('transcribe'),
          StudioDropModifier.none,
        );

        expect(result.success, isTrue);
        expect(imported.single.$1, bytes);
        expect(imported.single.$2, 'Take.WAV');
        expect(result.message, contains('2 compases, 2 notas'));
        expect(added, isEmpty);
      },
    );

    test('Alexandria drops load the package for audio transcription', () async {
      final pkg = _package('audio-alexandria', 'Etude');
      final result = await handler.handleAudioTranscriptionDrop(
        StudioDragPayload(
          id: pkg.id,
          kind: StudioDragPayloadKind.alexandriaSong,
          title: pkg.title,
          metadata: {'songPackage': pkg},
        ),
        action('transcribe'),
        StudioDropModifier.none,
      );

      expect(result.success, isTrue);
      expect(loaded, [same(pkg)]);
      expect(imported, isEmpty);
    });

    test('audio import errors use the handler fallback message', () async {
      importResult = null;
      final result = await handler.handleAudioTranscriptionDrop(
        StudioDragPayload(
          id: 'bad-audio',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Bad take',
          bytes: Uint8List.fromList([1]),
        ),
        action('transcribe'),
        StudioDropModifier.none,
      );

      expect(result.success, isFalse);
      expect(result.message, contains('No se pudo transcribir'));
    });

    test(
      'parse-and-append clears importing state and records parser failures',
      () async {
        parser.throwOnParse = true;
        final result = await handler.parseAndAppendScoreFromBytes(
          Uint8List.fromList([1]),
          'broken.musicxml',
        );

        expect(result, isNull);
        expect(context.isImportingFile, isFalse);
        expect(context.lastImportError, contains('No se pudo anexar'));
      },
    );

    test(
      'compressed audio is transcoded before score parsing and appended',
      () async {
        final compressed = Uint8List.fromList([1, 2, 3]);
        final result = await handler.parseAndAppendScoreFromBytes(
          compressed,
          'Voice.MP3',
        );

        expect(result, same(parser.result));
        expect(transcoder.requestedExtension, 'mp3');
        expect(parser.parsedBytes, [10, 11]);
        expect(parser.parsedFileName, 'Voice.wav');
        expect(context.isImportingFile, isFalse);
        expect(context.activePackage.score.measures, hasLength(3));
        expect(commits, 1);
      },
    );

    test(
      'empty transcode result returns a decoding error and resets state',
      () async {
        transcoder.output = Uint8List(0);
        final result = await handler.parseAndAppendScoreFromBytes(
          Uint8List.fromList([1]),
          'voice.mp3',
        );

        expect(result, isNull);
        expect(context.lastImportError, contains('No se pudo decodificar'));
        expect(context.isImportingFile, isFalse);
        expect(parser.parsedBytes, isNull);
      },
    );
  });
}
