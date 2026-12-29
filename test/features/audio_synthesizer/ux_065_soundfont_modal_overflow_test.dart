import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/sf2_models.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/tunner_acoustic_soundfont_bank.dart';
import 'package:tunner/features/audio_synthesizer/presentation/instrument_soundfont_selector_modal.dart';

import '../../helpers/icon_accessibility.dart';

class _Fake128PresetSynthService implements ISoundFontSynthesizerService {
  _Fake128PresetSynthService({
    String initialBankName = 'Tunner Procedural Essentials',
  }) : _soundFontName = initialBankName,
       _presets = List<Sf2Preset>.generate(128, (index) {
         final customName = switch (index) {
           0 => 'Acoustic Grand Piano',
           24 => 'Nylon String Guitar',
           40 => 'Solo Violin',
           73 => 'Concert Flute',
           127 => 'Gunshot FX',
           _ => 'GM Timbre $index',
         };
         return Sf2Preset(name: customName, patch: index, bank: 0, zones: []);
       });

  String _soundFontName;
  final List<Sf2Preset> _presets;
  int _activePatch = 0;
  int resetCalls = 0;

  @override
  Sf2SoundFont get activeSoundFont => Sf2SoundFont(
    soundFontName: _soundFontName,
    presets: _presets,
    instruments: const [],
    sampleHeaders: const [],
    sampleData: Int16List(0),
  );

  @override
  int get activePatch => _activePatch;

  @override
  List<Sf2Preset> get availablePresets => _presets;

  @override
  @Deprecated('Bloquea el hilo llamador; usar loadSoundFontFromBytesAsync.')
  void loadSoundFontFromBytes(Uint8List sf2Bytes) {}

  @override
  Future<void> loadSoundFontFromBytesAsync(Uint8List sf2Bytes) async {
    _soundFontName = 'SoundFont Memory Bank';
    _activePatch = 0;
  }

  @override
  void resetToEssentialsBank() {
    resetCalls++;
    _soundFontName =
        TunnerAcousticSoundFontBank.buildAcousticEssentialsBank().soundFontName;
    _activePatch = 0;
  }

  @override
  void selectPatch(int patch) {
    _activePatch = patch;
  }

  @override
  Uint8List synthesizeNoteWav({
    required int midiPitch,
    double durationSeconds = 1.0,
    int velocity = 100,
    int sampleRate = 44100,
  }) => Uint8List(44);
}

class _FakeSf2FileGateway implements IPlatformFileGateway {
  _FakeSf2FileGateway(this.pickedFile);

  final PlatformPickedFile pickedFile;

  @override
  Future<String> getDocumentsDirectoryPath() async => '/tmp';

  @override
  Future<String> getTemporaryDirectoryPath() async => '/tmp';

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async => pickedFile;

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '/tmp/$fileName';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> openModalAt800x600(
    WidgetTester tester, {
    required ISoundFontSynthesizerService synthService,
    IPlatformFileGateway? fileGateway,
    StudioDesignTokens tokens = StudioDesignTokens.studioOledMonochrome,
  }) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = StudioThemeController(initialTokens: tokens);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      StudioThemeScope(
        controller: controller,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const Key('open_sf2_modal_btn'),
                onPressed: () => InstrumentSoundFontSelectorModal.show(
                  context,
                  synthService: synthService,
                  fileGateway: fileGateway,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_sf2_modal_btn')));
    await tester.pumpAndSettle();
  }

  group('UX-065 (#1346): InstrumentSoundFontSelectorModal overflow & UX', () {
    testWidgets(
      '128-preset .sf2 bank at 800x600 has zero RenderFlex overflow and scrolls cleanly',
      (tester) async {
        final synth = _Fake128PresetSynthService();
        await openModalAt800x600(tester, synthService: synth);

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('sf2_presets_list')), findsOneWidget);
        expect(find.text('Acoustic Grand Piano'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Gunshot FX'),
          400,
          scrollable: find.descendant(
            of: find.byKey(const Key('sf2_presets_list')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Gunshot FX'), findsOneWidget);

        await tester.tap(find.text('Gunshot FX'));
        await tester.pump(const Duration(milliseconds: 350));
        expect(synth.activePatch, 127);
      },
    );

    testWidgets(
      'live search filters presets by name and patch number with clear button',
      (tester) async {
        final synth = _Fake128PresetSynthService();
        await openModalAt800x600(tester, synthService: synth);

        await tester.enterText(
          find.byKey(const Key('sf2_preset_search_field')),
          'Violin',
        );
        await tester.pump();

        expect(find.text('Solo Violin'), findsOneWidget);
        expect(find.text('Acoustic Grand Piano'), findsNothing);
        expect(
          find.byKey(const Key('sf2_preset_search_clear_btn')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('sf2_preset_search_clear_btn')));
        await tester.pump();

        expect(find.text('Acoustic Grand Piano'), findsOneWidget);
        expect(
          find.byKey(const Key('sf2_preset_search_clear_btn')),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(const Key('sf2_preset_search_field')),
          '73',
        );
        await tester.pump();

        expect(find.text('Concert Flute'), findsOneWidget);
        expect(find.text('Solo Violin'), findsNothing);

        await tester.enterText(
          find.byKey(const Key('sf2_preset_search_field')),
          'nonexistent_timbre',
        );
        await tester.pump();

        expect(
          find.byKey(const Key('sf2_empty_presets_state')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    for (final tokens in const [
      StudioDesignTokens.studioOledMonochrome,
      StudioDesignTokens.studioLight,
    ]) {
      testWidgets(
        'search icons are readable, named and reachable by keyboard in ${tokens.id} (#1530)',
        (tester) async {
          final semantics = tester.ensureSemantics();
          await openModalAt800x600(
            tester,
            synthService: _Fake128PresetSynthService(),
            tokens: tokens,
          );
          final field = find.byKey(const Key('sf2_preset_search_field'));
          await tester.enterText(field, 'Violin');
          await tester.pump();
          await loadRealIcons(tester);

          final clearButton = find.byKey(
            const Key('sf2_preset_search_clear_btn'),
          );
          final clearIcon = find.descendant(
            of: clearButton,
            matching: find.byType(StudioIcon),
          );
          final searchIcon = find.descendant(
            of: field,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is StudioIcon && widget.id == StudioIconId.uiSearch,
            ),
          );

          for (final icon in [searchIcon, clearIcon]) {
            expect(tester.getSize(icon), const Size.square(18));
            expect(
              await paintedIconContrast(tester, icon),
              greaterThanOrEqualTo(minimumIconContrast),
            );
          }
          expect(
            tester.getSemantics(clearButton),
            isSemantics(
              tooltip: 'Limpiar búsqueda',
              isButton: true,
              isEnabled: true,
              isFocusable: true,
              hasTapAction: true,
            ),
          );
          expect(unnamedImages(tester), isEmpty);

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(clearButton, findsNothing);
          expect(find.text('Acoustic Grand Piano'), findsOneWidget);
          semantics.dispose();
        },
      );
    }

    testWidgets(
      'displays persistent active bank pill and confirms before resetting bank',
      (tester) async {
        final synth = _Fake128PresetSynthService();
        final gateway = _FakeSf2FileGateway(
          PlatformPickedFile(
            name: 'GeneralUser_GS.sf2',
            bytes: Uint8List.fromList([0x52, 0x49, 0x46, 0x46]),
          ),
        );

        await openModalAt800x600(
          tester,
          synthService: synth,
          fileGateway: gateway,
        );

        final pillFinder = find.byKey(const Key('sf2_active_bank_pill'));
        expect(pillFinder, findsOneWidget);
        expect(
          find.descendant(
            of: pillFinder,
            matching: find.text('Banco Integrado'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('load_external_sf2_btn')));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: pillFinder,
            matching: find.text('GeneralUser_GS.sf2'),
          ),
          findsOneWidget,
        );

        // Dismiss SnackBar before testing reset confirmation.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Cancel reset keeps external bank active.
        await tester.tap(find.byKey(const Key('reset_sf2_essentials_btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('reset_sf2_confirm_dialog')),
          findsOneWidget,
        );
        expect(synth.resetCalls, 0);

        await tester.tap(find.byKey(const Key('reset_sf2_cancel_btn')));
        await tester.pumpAndSettle();

        expect(synth.resetCalls, 0);
        expect(
          find.descendant(
            of: pillFinder,
            matching: find.text('GeneralUser_GS.sf2'),
          ),
          findsOneWidget,
        );

        // Confirm reset restores built-in bank.
        await tester.tap(find.byKey(const Key('reset_sf2_essentials_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('reset_sf2_confirm_btn')));
        await tester.pumpAndSettle();

        expect(synth.resetCalls, 1);
        expect(
          find.descendant(
            of: pillFinder,
            matching: find.text('Banco Integrado'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders cleanly in Studio Light theme using design tokens without hardcoded white/amber',
      (tester) async {
        final synth = _Fake128PresetSynthService();
        await openModalAt800x600(
          tester,
          synthService: synth,
          tokens: StudioDesignTokens.studioLight,
        );

        expect(tester.takeException(), isNull);

        final titleText = tester.widget<Text>(
          find.text('Timbres Acústicos SoundFont'),
        );
        expect(
          titleText.style?.color,
          equals(StudioDesignTokens.studioLight.textPrimary),
        );

        final selectedTitle = tester.widget<Text>(
          find.text('Acoustic Grand Piano'),
        );
        expect(
          selectedTitle.style?.color,
          equals(StudioDesignTokens.studioLight.accentPrimary),
        );

        final unselectedTitle = tester.widget<Text>(find.text('GM Timbre 1'));
        expect(
          unselectedTitle.style?.color,
          equals(StudioDesignTokens.studioLight.textPrimary),
        );
      },
    );
  });
}
