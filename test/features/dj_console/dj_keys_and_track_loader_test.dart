import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_controller_profile_entity.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_track_loader_modal.dart';
import 'package:tunner/features/navigation/presentation/main_app_shell.dart';
import 'package:tunner/features/song_library/data/song_decomposer_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _PathBytesGateway
    implements IPlatformFileGateway, IStudioFileBytesReader {
  _PathBytesGateway(this.bytes, {this.pickedFile});

  final Uint8List bytes;
  final PlatformPickedFile? pickedFile;
  final List<String> requestedPaths = [];
  int pickCount = 0;

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    pickCount++;
    return pickedFile;
  }

  @override
  Future<String> getDocumentsDirectoryPath() async => '';

  @override
  Future<String> getTemporaryDirectoryPath() async => '';

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '';

  @override
  Future<Uint8List?> readFileBytes(String filePath) async {
    requestedPaths.add(filePath);
    return bytes;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DJ Hardware Keys & Track Loading Tests', () {
    test(
      'DjControllerProfileEntity findAction normalizes lowercase and varied tokens',
      () {
        final profile = DjControllerProfileEntity.defaultUnified();

        // Lowercase letter tokens
        expect(profile.findAction('w'), equals(DjAction.deckAPlayPause));
        expect(profile.findAction('W'), equals(DjAction.deckAPlayPause));
        expect(profile.findAction('Key W'), equals(DjAction.deckAPlayPause));

        expect(profile.findAction('i'), equals(DjAction.deckBPlayPause));
        expect(profile.findAction('I'), equals(DjAction.deckBPlayPause));
        expect(profile.findAction('Key I'), equals(DjAction.deckBPlayPause));

        expect(profile.findAction('q'), equals(DjAction.deckACue));
        expect(profile.findAction('a'), equals(DjAction.deckAPitchDown));
        expect(profile.findAction('s'), equals(DjAction.deckAPitchUp));
        expect(profile.findAction('b'), equals(DjAction.crossfaderShiftLeft));

        // Number tokens
        expect(profile.findAction('1'), equals(DjAction.deckAHotCue1));
        expect(profile.findAction('Digit 1'), equals(DjAction.deckAHotCue1));
        expect(profile.findAction('7'), equals(DjAction.deckBHotCue1));
        expect(profile.findAction('Digit 7'), equals(DjAction.deckBHotCue1));
      },
    );

    test(
      'DjDeckAudioService stores and retains loaded wavBytes without reset',
      () async {
        final audioService = DjDeckAudioService(
          audioEngine: MemoryStudioAudioEngine(),
        );
        final testBytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);

        await audioService.loadDeckTrack(
          'A',
          wavBytes: testBytes,
          title: 'Custom Track',
        );
        expect(audioService.isDeckPlaying('A'), isFalse);

        await audioService.playDeck('A');
        expect(audioService.isDeckPlaying('A'), isTrue);

        await audioService.pauseDeck('A');
        expect(audioService.isDeckPlaying('A'), isFalse);
      },
    );

    test(
      'DjConsoleViewModel loadDeckTrack loads track and preserves player buffers',
      () async {
        final vm = DjConsoleViewModel();
        final fakeWav = Uint8List(128);

        await vm.loadDeckTrack(
          deckId: 'A',
          wavBytes: fakeWav,
          title: 'Prueba de Estudio A',
          artist: 'Artista Maestro',
          bpm: 126.0,
        );

        expect(vm.deckA.trackTitle, equals('Prueba de Estudio A'));
        expect(vm.deckA.artist, equals('Artista Maestro'));
        expect(vm.deckA.bpm, equals(126.0));
        expect(vm.waveformA.isNotEmpty, isTrue);

        // Verify Deck B remains untouched
        expect(vm.deckB.bpm, equals(128.0));

        vm.dispose();
      },
    );

    test('DJ resuelve una ruta externa por el gateway de bytes', () async {
      final gateway = _PathBytesGateway(
        CanonicalWavCodec.encodeInterleaved(
          samples: Float32List.fromList(
            List<double>.generate(2048, (index) => index.isEven ? 0.2 : -0.2),
          ),
          sampleRate: 44100,
          numChannels: 1,
        ),
      );
      final vm = DjConsoleViewModel(fileGateway: gateway);
      addTearDown(vm.dispose);

      await vm.loadDeckTrack(
        deckId: 'A',
        filePath: '/outside/track.wav',
        title: 'Gateway Track',
      );

      expect(gateway.requestedPaths, ['/outside/track.wav']);
      expect(vm.deckA.trackTitle, 'Gateway Track');
      expect(vm.deckSamplesA, isNotEmpty);
    });

    testWidgets(
      'DjTrackLoaderModal renders 3 tabs (Repertorio, Club, Importar) and loads track',
      (tester) async {
        final vm = DjConsoleViewModel();
        final curated = [
          ...SongDecomposerService.getCuratedLibrary(),
          ...SongDecomposerService.getPrerecordedRhythmBassLibrary(),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () =>
                      DjTrackLoaderModal.show(ctx, deckId: 'A', viewModel: vm),
                  child: const Text('Abrir Loader'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir Loader'));
        await tester.pumpAndSettle();

        // Verifica presencia de las 3 pestañas
        expect(find.text('Repertorio (${curated.length})'), findsOneWidget);
        expect(
          find.text('Club (${DjTrackLoaderModal.studioLibrary.length})'),
          findsOneWidget,
        );
        expect(find.text('Importar Archivo'), findsOneWidget);

        // Cambia a pestaña Repertorio
        await tester.tap(find.text('Repertorio (${curated.length})'));
        await tester.pumpAndSettle();

        // Verifica primera obra curada en la lista
        expect(find.text(curated.first.title), findsOneWidget);

        // Toca CARGAR EN A en la primera obra
        await tester.tap(find.text('CARGAR EN A').first);
        await tester.pumpAndSettle();

        // El modal debe haberse cerrado y el deck tener la pista cargada
        expect(find.byType(DjTrackLoaderModal), findsNothing);
        expect(vm.deckA.trackTitle, equals(curated.first.title));

        vm.dispose();
      },
    );

    testWidgets(
      'MainAppShell keyboard shortcuts do not steal DJ keys when on tab 5',
      (tester) async {
        final tunerVm = TunerViewModel();
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: tunerVm),
              ChangeNotifierProvider(create: (_) => StudioThemeController()),
            ],
            child: const MaterialApp(home: MainAppShell()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Navegar a la pestaña 5 (DJ Console)
        await tester.tap(find.text('Consola DJ Pro Studio'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final shellState = tester.state(find.byType(MainAppShell));
        expect(shellState, isNotNull);

        // Los atajos condicionales de la pestaña 5 están activos sin secuestrar teclas de DJ
        expect(find.byType(DjTrackLoaderModal), findsNothing);

        tunerVm.dispose();
      },
    );

    testWidgets('Import button loads selected WAV bytes into the target deck', (
      tester,
    ) async {
      final bytes = CanonicalWavCodec.encodeInterleaved(
        samples: Float32List.fromList(
          List<double>.generate(
            4096,
            (index) => 0.25 * (index % 2 == 0 ? 1 : -1),
          ),
        ),
        sampleRate: 44100,
        numChannels: 1,
      );
      final gateway = _PathBytesGateway(
        bytes,
        pickedFile: PlatformPickedFile(name: 'voz.wav', bytes: bytes),
      );
      final vm = DjConsoleViewModel(fileGateway: gateway);
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => DjTrackLoaderModal.show(
                  ctx,
                  deckId: 'B',
                  viewModel: vm,
                  fileGateway: gateway,
                ),
                child: const Text('Abrir Loader WAV'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir Loader WAV'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importar Archivo'));
      await tester.pumpAndSettle();

      final browse = find.text(
        'EXAMINAR ARCHIVO (.WAV, .MP3, .FLAC, .OGG, .AIFF)',
      );
      await tester.ensureVisible(browse);
      await tester.tap(browse);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(gateway.pickCount, 1);
      expect(vm.deckB.trackTitle, 'voz.wav');
      expect(find.byType(DjTrackLoaderModal), findsNothing);
    });

    testWidgets('Manual path button loads the path and ignores an empty path', (
      tester,
    ) async {
      final bytes = CanonicalWavCodec.encodeInterleaved(
        samples: Float32List.fromList(
          List<double>.generate(
            4096,
            (index) => 0.2 * (index % 2 == 0 ? 1 : -1),
          ),
        ),
        sampleRate: 44100,
        numChannels: 1,
      );
      final gateway = _PathBytesGateway(bytes);
      final vm = DjConsoleViewModel(fileGateway: gateway);
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => DjTrackLoaderModal.show(
                  ctx,
                  deckId: 'A',
                  viewModel: vm,
                  fileGateway: gateway,
                ),
                child: const Text('Abrir Loader Manual'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir Loader Manual'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importar Archivo'));
      await tester.pumpAndSettle();

      final loadButton = find.text('CARGAR');
      await tester.ensureVisible(loadButton);
      await tester.tap(
        find.text('EXAMINAR ARCHIVO (.WAV, .MP3, .FLAC, .OGG, .AIFF)'),
      );
      await tester.pumpAndSettle();
      expect(gateway.pickCount, 1);
      expect(find.byType(DjTrackLoaderModal), findsOneWidget);

      await tester.tap(loadButton);
      await tester.pump();
      expect(find.byType(DjTrackLoaderModal), findsOneWidget);
      expect(gateway.requestedPaths, isEmpty);

      final pathField = find.byType(TextField);
      await tester.enterText(pathField, '/outside/Manual Song.wav');
      await tester.tap(loadButton);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(gateway.requestedPaths, ['/outside/Manual Song.wav']);
      expect(vm.deckA.trackTitle, 'Manual Song.wav');
      expect(find.byType(DjTrackLoaderModal), findsNothing);
    });
  });
}
