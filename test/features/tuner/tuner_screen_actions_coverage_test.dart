import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_screen.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/workspaces/domain/workspace_type.dart';

class _PitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _MetronomeService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

class _PushCounter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TunerScreen action routing', () {
    late _PitchService pitchService;
    late TunerViewModel viewModel;
    late _PushCounter routeObserver;

    setUp(() {
      pitchService = _PitchService();
      viewModel = TunerViewModel(
        pitchService: pitchService,
        metronomeService: _MetronomeService(),
        persistenceService: MemoryPersistenceService(
          const AppUserSettingsEntity(
            displayMode: AppDisplayMode.conservatoryPro,
          ),
        ),
      );
      viewModel.setDisplayMode(AppDisplayMode.conservatoryPro);
      routeObserver = _PushCounter();
      addTearDown(viewModel.dispose);
    });

    Widget app() => ChangeNotifierProvider<TunerViewModel>.value(
      value: viewModel,
      child: MaterialApp(
        navigatorObservers: [routeObserver],
        home: const TunerScreen(),
      ),
    );

    Future<void> expectRoutePush(WidgetTester tester, Finder action) async {
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump(const Duration(milliseconds: 350));
      expect(routeObserver.pushes, greaterThan(1));
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(TunerScreen))).pop();
      await tester.pumpAndSettle();
    }

    testWidgets('Pro toolbar opens library, mixer, and customization', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app());
      await tester.pump(const Duration(milliseconds: 250));

      for (final tooltip in [
        'Biblioteca & Descompositor de Canciones',
        'Consola Mezcladora de Pistas (Stems)',
        'Personalización Estética y Compás',
        'Editor de Partituras SMuFL & Exportación',
        'Laboratorio de Armónicos y Timbre',
        'Generador Algorítmico de Ejercicios y Escalas',
      ]) {
        await expectRoutePush(tester, find.byTooltip(tooltip));
      }
      await expectRoutePush(
        tester,
        find.byKey(const Key('pro_drone_modal_btn')),
      );
      await expectRoutePush(
        tester,
        find.byKey(const Key('pro_chord_modal_btn')),
      );
      await expectRoutePush(tester, find.text('440.0Hz'));
    });

    testWidgets('DSP quick menu dispatches each tool to a route', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app());
      await tester.pump(const Duration(milliseconds: 250));

      const menu = Key('tuner_ergonomic_quick_tools_menu_btn');
      const options = [
        'DSP · Calibración y Rigor de Micrófono',
        'Afinación · Temperamentos Históricos (12-EDO)',
        'Referencia · Dron Armónico de Pedal',
        'Acústica · Laboratorio de Armónicos y Timbre',
        'Mezcla · Consola de Pistas (Stems)',
        'Notación · Editor de Partituras SMuFL',
      ];

      for (final label in options) {
        await tester.tap(find.byKey(menu));
        await tester.pumpAndSettle();
        final pushesBeforeSelection = routeObserver.pushes;
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(routeObserver.pushes, greaterThan(pushesBeforeSelection));
        expect(tester.takeException(), isNull, reason: 'DSP option: $label');
        Navigator.of(tester.element(find.byType(TunerScreen))).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('capture error banner is presented and can be dismissed', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pump(const Duration(milliseconds: 250));

      pitchService.onCaptureError?.call(
        StateError('Microphone permission denied'),
        null,
      );
      await tester.pump();

      expect(
        find.byKey(const Key('pro_tuner_capture_error_banner')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('pro_tuner_capture_error_dismiss_btn')),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('pro_tuner_capture_error_banner')),
        findsNothing,
      );
    });

    testWidgets(
      'composition and production workspaces dispatch library/mixer',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        viewModel.setWorkspace(WorkspaceType.composition);
        await tester.pumpWidget(app());
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(
          find.byKey(const Key('score_workspace_song_picker_btn')),
        );
        await tester.pumpAndSettle();
        final pushesBeforeLibrary = routeObserver.pushes;
        await tester.tap(
          find.byKey(const Key('song_picker_import_from_disk_btn')),
        );
        await tester.pumpAndSettle();
        expect(routeObserver.pushes, greaterThan(pushesBeforeLibrary));
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.byType(TunerScreen))).pop();
        await tester.pumpAndSettle();

        final pushesBeforeCompositionMixer = routeObserver.pushes;
        await tester.tap(find.text('Mezclador Stems'));
        await tester.pumpAndSettle();
        expect(routeObserver.pushes, greaterThan(pushesBeforeCompositionMixer));
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.byType(TunerScreen))).pop();
        await tester.pumpAndSettle();

        viewModel.setWorkspace(WorkspaceType.production);
        await tester.pumpAndSettle();
        final pushesBeforeProductionMixer = routeObserver.pushes;
        final productionMixer = find.text('Mezclador Multipista');
        await tester.ensureVisible(productionMixer);
        await tester.tap(productionMixer);
        await tester.pumpAndSettle();
        expect(routeObserver.pushes, greaterThan(pushesBeforeProductionMixer));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
