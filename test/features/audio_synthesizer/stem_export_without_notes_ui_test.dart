import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/presentation/audio_midi_export_modal.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/presentation/studio_assets_export_modals.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _FakeMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

/// El Canon de fábrica solo tiene escrita la melodía.
const _sentence =
    'Pistas sin notas, no exportadas: Bajo Continuo / Cello, Clave / Armonía.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TunerViewModel viewModel;

  setUp(() {
    viewModel = TunerViewModel(
      pitchService: _FakePitchService(),
      metronomeService: _FakeMetroService(),
    );
    viewModel.loadSongPackage(SongDecomposerService.getCuratedLibrary().first);
  });

  Future<void> open(WidgetTester tester, Widget Function() dialog) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => Material(child: dialog()),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> export(WidgetTester tester, Finder button) async {
    await tester.runAsync(() async {
      await tester.ensureVisible(button);
      await tester.tap(button);
      do {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      } while (viewModel.isExportingStems);
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('la ventana de exportación nombra las pistas sin notas', (
    tester,
  ) async {
    await open(tester, () => AudioMidiExportModal(viewModel: viewModel));
    const key = Key('export_tracks_without_notes');
    expect(find.byKey(key), findsNothing);
    await export(tester, find.byKey(const Key('export_generate_btn')));
    expect(
      tester.widget<Text>(find.byKey(key, skipOffstage: false)).data,
      _sentence,
    );
  });

  testWidgets('el diálogo de guardar copia lo añade a su aviso', (
    tester,
  ) async {
    await open(tester, () => StudioExportDialog(viewModel: viewModel));
    await export(tester, find.textContaining('Stems'));
    expect(find.textContaining(_sentence), findsOneWidget);
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).duration,
      const Duration(seconds: 8),
    );
  });
}
