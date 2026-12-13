// ignore_for_file: deprecated_member_use_from_same_package
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/presentation/instrument_soundfont_selector_modal.dart';

class _PickingGateway implements IPlatformFileGateway, IStudioFileBytesReader {
  _PickingGateway(this.picked, {this.readBytes});

  final PlatformPickedFile? picked;
  final Uint8List? readBytes;
  int readCalls = 0;
  String? readPath;

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async => picked;

  @override
  Future<String> getDocumentsDirectoryPath() async => '/tmp';

  @override
  Future<String> getTemporaryDirectoryPath() async => '/tmp';

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '/tmp/$fileName';

  @override
  Future<Uint8List?> readFileBytes(String filePath) async {
    readCalls++;
    readPath = filePath;
    return readBytes;
  }
}

class _PickerOnlyGateway implements IPlatformFileGateway {
  _PickerOnlyGateway(this.picked);

  final PlatformPickedFile? picked;

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async => picked;

  @override
  Future<String> getDocumentsDirectoryPath() async => '/tmp';

  @override
  Future<String> getTemporaryDirectoryPath() async => '/tmp';

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '/tmp/$fileName';
}

/// Servicio espia: la ruta sincrona falla la prueba y la asincrona queda
/// retenida hasta que la prueba libere [gate] o la complete con error.
class _SpySoundFontService extends NoOpSoundFontSynthesizerService {
  _SpySoundFontService();

  int syncLoadCalls = 0;
  int asyncLoadCalls = 0;
  // Se crea de forma perezosa dentro de la zona FakeAsync del testWidgets.
  Completer<void>? _gate;
  Completer<void> get gate => _gate ??= Completer<void>();

  @override
  void loadSoundFontFromBytes(Uint8List sf2Bytes) {
    syncLoadCalls++;
    throw StateError('La UI no debe usar la ruta sincrona bloqueante.');
  }

  @override
  Future<void> loadSoundFontFromBytesAsync(Uint8List sf2Bytes) async {
    asyncLoadCalls++;
    await gate.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<_SpySoundFontService> pumpModal(
    WidgetTester tester, {
    IPlatformFileGateway? gateway,
  }) async {
    final spy = _SpySoundFontService();
    final resolvedGateway =
        gateway ??
        _PickingGateway(
          PlatformPickedFile(
            name: 'orquesta.sf2',
            bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
          ),
        );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: InstrumentSoundFontSelectorModal(
              synthService: spy,
              fileGateway: resolvedGateway,
            ),
          ),
        ),
      ),
    );
    return spy;
  }

  group(
    'B4: InstrumentSoundFontSelectorModal carga .sf2 por la ruta async',
    () {
      testWidgets('lee una ruta SoundFont a través de la capacidad inyectada', (
        tester,
      ) async {
        final gateway = _PickingGateway(
          const PlatformPickedFile(
            name: 'externo.sf2',
            path: '/ruta/ficticia/externo.sf2',
          ),
          readBytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
        );
        final spy = await pumpModal(tester, gateway: gateway);

        await tester.tap(find.byKey(const Key('load_external_sf2_btn')));
        await tester.pump();
        await tester.pump();

        expect(gateway.readCalls, 1);
        expect(gateway.readPath, '/ruta/ficticia/externo.sf2');
        expect(spy.asyncLoadCalls, 1);
        spy.gate.complete();
        await tester.pump();
        await tester.pump();
      });

      testWidgets('rechaza una ruta cuando el gateway no puede leer bytes', (
        tester,
      ) async {
        final gateway = _PickingGateway(
          const PlatformPickedFile(
            name: 'sin-lectura.sf2',
            path: '/ruta/ficticia/sin-lectura.sf2',
          ),
        );
        final spy = await pumpModal(tester, gateway: gateway);

        await tester.tap(find.byKey(const Key('load_external_sf2_btn')));
        await tester.pump();
        await tester.pump();

        expect(gateway.readCalls, 1);
        expect(spy.asyncLoadCalls, 0);
        expect(
          find.text('No se pudieron leer los bytes del SoundFont.'),
          findsOneWidget,
        );
      });

      testWidgets('no lee directamente cuando el gateway carece de lector', (
        tester,
      ) async {
        final gateway = _PickerOnlyGateway(
          const PlatformPickedFile(
            name: 'sin-capacidad.sf2',
            path: '/ruta/ficticia/sin-capacidad.sf2',
          ),
        );
        final spy = await pumpModal(tester, gateway: gateway);

        await tester.tap(find.byKey(const Key('load_external_sf2_btn')));
        await tester.pump();
        await tester.pump();

        expect(spy.asyncLoadCalls, 0);
        expect(
          find.text('No se pudieron leer los bytes del SoundFont.'),
          findsOneWidget,
        );
      });

      testWidgets(
        'muestra progreso mientras parsea, deshabilita acciones y no usa la '
        'ruta sincrona',
        (tester) async {
          final spy = await pumpModal(tester);

          await tester.tap(find.byKey(const Key('load_external_sf2_btn')));
          await tester.pump();
          await tester.pump();

          expect(spy.asyncLoadCalls, 1);
          expect(spy.syncLoadCalls, 0);
          expect(find.byKey(const Key('sf2_loading_progress')), findsOneWidget);
          expect(find.byKey(const Key('sf2_loading_label')), findsOneWidget);

          final loadButton = tester.widget<TextButton>(
            find.byKey(const Key('load_external_sf2_btn')),
          );
          expect(loadButton.onPressed, isNull);
          final resetButton = tester.widget<IconButton>(
            find.byKey(const Key('reset_sf2_essentials_btn')),
          );
          expect(resetButton.onPressed, isNull);

          spy.gate.complete();
          await tester.pump();
          await tester.pump();

          expect(find.byKey(const Key('sf2_loading_progress')), findsNothing);
          expect(find.textContaining('SoundFont cargado'), findsOneWidget);
          final reenabled = tester.widget<TextButton>(
            find.byKey(const Key('load_external_sf2_btn')),
          );
          expect(reenabled.onPressed, isNotNull);
        },
      );

      testWidgets(
        'un .sf2 invalido muestra el error y restablece los controles',
        (tester) async {
          final spy = await pumpModal(tester);

          await tester.tap(find.byKey(const Key('load_external_sf2_btn')));
          await tester.pump();
          await tester.pump();
          spy.gate.completeError(const FormatException('RIFF corrupto'));
          await tester.pump();
          await tester.pump();

          expect(spy.syncLoadCalls, 0);
          expect(
            find.textContaining('Error al cargar SoundFont'),
            findsOneWidget,
          );
          expect(find.byKey(const Key('sf2_loading_progress')), findsNothing);
          final button = tester.widget<TextButton>(
            find.byKey(const Key('load_external_sf2_btn')),
          );
          expect(button.onPressed, isNotNull);
        },
      );

      testWidgets(
        'cerrar el modal durante la carga no provoca setState tras dispose',
        (tester) async {
          final spy = await pumpModal(tester);

          await tester.tap(find.byKey(const Key('load_external_sf2_btn')));
          await tester.pump();
          await tester.pump();

          await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
          spy.gate.complete();
          await tester.pump();
          await tester.pump();

          expect(tester.takeException(), isNull);
        },
      );
    },
  );
}
