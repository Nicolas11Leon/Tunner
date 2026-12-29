import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/domain/dj_beatgrid.dart';
import 'package:tunner/features/dj_console/domain/dj_midi_mapping_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_midi_message.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/domain/dj_smart_automix_engine.dart';
import 'package:tunner/features/dj_console/domain/dj_track_analysis_cache.dart';
import 'package:tunner/features/dj_console/domain/dj_transition_sfx_synthesizer.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_track_loader_controller.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

/// Pistas que usan los platos en el motor.
const _trackA = 7;
const _trackB = 8;

int _trackOf(String deckId) => deckId == 'A' ? _trackA : _trackB;

/// Lo último que el motor ha recibido de una pista. Un campo nulo significa que
/// no ha llegado ninguna orden desde el último [_SpyEngine.forget].
class _Track {
  ({bool keyLock, double tempo, double semitones})? timePitch;
  final eq = <int, ({double gain, bool kill})>{};
  ({double position, bool bypassed})? filter;
  ({bool active, int samples})? delay;
  ({double bpm, double factor})? beatFxTiming;
  int timePitchOrders = 0;
}

class _SpyEngine implements NativeAudioEngineFfi {
  _SpyEngine({this.sampleRate = 48000});

  @override
  final int sampleRate;

  var _tracks = <int, _Track>{};

  /// Código que devuelve la orden de tempo; negativo significa rechazo.
  int timePitchResult = 0;

  _Track track(int index) => _tracks.putIfAbsent(index, _Track.new);

  void forget() => _tracks = <int, _Track>{};

  @override
  bool get isNativeAvailable => true;
  @override
  bool get isDuplexRunning => true;
  @override
  bool get hasMiniaudio => true;
  @override
  int setTrackRouteBus(int trackIndex, int busIndex) => 0;
  @override
  int setTrackLoop(int trackIndex, bool loop) => 0;
  @override
  int setTrackMute(int trackIndex, bool muted) => 0;
  @override
  int setBusReverb(
    int busIndex, {
    required bool active,
    double roomSize = 0.65,
    double damping = 0.35,
  }) => 0;
  @override
  int setBusReverbMix(
    int busIndex, {
    double wet = 1.0,
    double width = 1.0,
    bool bypassed = false,
  }) => 0;
  @override
  int setTrackSendDb(
    int trackIndex,
    int busIndex,
    double gainDb, {
    double rampMs = 5.0,
  }) => 0;
  @override
  int loadTrackBuffer(
    int trackIndex,
    Float32List left, {
    Float32List? right,
    bool loop = false,
  }) => 0;
  @override
  int startFileStream(int trackIndex, String filePath) => 0;
  @override
  int stopFileStream(int trackIndex) => 0;
  @override
  int seekFileStream(int trackIndex, int frame) => 0;
  @override
  int seekTrack(int trackIndex, int framePos) => 0;
  @override
  int setTrackGainDb(int trackIndex, double gainDb, {double rampMs = 5.0}) => 0;

  @override
  int setTrackTimePitch(
    int trackIndex, {
    required bool keyLock,
    required double tempoRatio,
    double pitchSemitones = 0.0,
  }) {
    final t = track(trackIndex);
    t.timePitchOrders++;
    t.timePitch = (
      keyLock: keyLock,
      tempo: tempoRatio,
      semitones: pitchSemitones,
    );
    return timePitchResult;
  }

  @override
  int setTrackEqBand(
    int trackIndex,
    int band, {
    double gainLinear = 1.0,
    bool kill = false,
    double rampMs = 5.0,
  }) {
    track(trackIndex).eq[band] = (gain: gainLinear, kill: kill);
    return 0;
  }

  @override
  int setTrackEqBypass(int trackIndex, bool bypassed, {double rampMs = 5.0}) =>
      0;

  @override
  int setTrackFilter(
    int trackIndex,
    double position, {
    bool bypassed = false,
    double rampMs = 5.0,
  }) {
    track(trackIndex).filter = (position: position, bypassed: bypassed);
    return 0;
  }

  @override
  int setTrackDelay(
    int trackIndex, {
    required bool active,
    required int delaySamples,
    double feedback = 0.4,
    double dryWet = 0.5,
  }) {
    track(trackIndex).delay = (active: active, samples: delaySamples);
    return 0;
  }

  @override
  int setTrackBeatFx(
    int trackIndex, {
    required int effectType,
    required bool active,
    double dryWet = 0.5,
    double param = 0.45,
  }) => 0;

  @override
  int setTrackBeatFxTiming(
    int trackIndex, {
    required double bpm,
    required double beatFactor,
  }) {
    track(trackIndex).beatFxTiming = (bpm: bpm, factor: beatFactor);
    return 0;
  }

  @override
  int setSplitCue({required bool enabled, required int trackMask}) => 0;
  @override
  int setTrackLoopRegion(int trackIndex, int start, int end, bool enabled) => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _SpyLogger implements IStudioLogger {
  final warnings = <String>[];

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) => warnings.add(message);

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {}
}

/// Análisis ya guardado: evita analizar el archivo con la biblioteca nativa.
class _CachedAnalysis extends NoOpDjTrackAnalysisCache {
  const _CachedAnalysis();

  @override
  Future<DjTrackAnalysisEntry?> load(String path) async => DjTrackAnalysisEntry(
    bpm: 100,
    durationMs: 10000,
    waveform: const [
      SpectralWaveformBucket(lowEnergy: 0.5, midEnergy: 0.5, highEnergy: 0.5),
    ],
  );
}

Float32List _tone() => Float32List.fromList(
  List<double>.generate(
    44100,
    (i) => 0.2 * math.sin(2 * math.pi * 220 * i / 44100),
  ),
);

/// Comprueba que el motor tiene de [deckId] lo mismo que enseña la pantalla.
void _expectEngineMatchesScreen(
  _SpyEngine engine,
  DjConsoleViewModel vm,
  String deckId,
) {
  final deck = deckId == 'A' ? vm.deckA : vm.deckB;
  final fx = deckId == 'A' ? vm.fxA : vm.fxB;
  final track = engine.track(_trackOf(deckId));
  expect(track.timePitch, (
    keyLock: deck.isKeyLockEnabled,
    tempo: deck.pitchMultiplier,
    semitones: deck.pitchSemitonesShift.toDouble(),
  ), reason: 'tempo y tono de $deckId');
  expect(track.eq, {
    0: (gain: deck.gainLow, kill: deck.isKillLow),
    1: (gain: deck.gainMid, kill: deck.isKillMid),
    2: (gain: deck.gainHigh, kill: deck.isKillHigh),
  }, reason: 'ecualizador de $deckId');
  expect(track.filter, (
    position: fx.filterPosition,
    bypassed: fx.isFilterBypassed,
  ), reason: 'filtro de $deckId');
  _expectEchoFollowsScreen(engine, vm, deckId);
}

void _expectEchoFollowsScreen(
  _SpyEngine engine,
  DjConsoleViewModel vm,
  String deckId,
) {
  final deck = deckId == 'A' ? vm.deckA : vm.deckB;
  final fx = deckId == 'A' ? vm.fxA : vm.fxB;
  final track = engine.track(_trackOf(deckId));
  final beat = 60.0 / deck.effectiveBpm;
  expect(track.delay, (
    active: fx.isDelayActive,
    samples: (beat * fx.delayDivision.factor * engine.sampleRate).round(),
  ), reason: 'delay de $deckId');
  expect(track.beatFxTiming, (
    bpm: deck.effectiveBpm,
    factor: fx.beatFxDivision.factor,
  ), reason: 'pulso del Beat FX de $deckId');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    DjDeckAudioService.runInIsolate = false;
    DjVmTrackLoaderController.runAnalysisInIsolate = false;
  });
  tearDown(() {
    DjDeckAudioService.runInIsolate = true;
    DjVmTrackLoaderController.runAnalysisInIsolate = true;
  });

  DjConsoleViewModel consoleOn(
    _SpyEngine engine, {
    DjPerformanceOrchestrator? orchestrator,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) => DjConsoleViewModel(
    orchestrator: orchestrator,
    trackCache: const _CachedAnalysis(),
    deckAudioPlayer: DjDeckAudioService(
      graphEngine: engine,
      audioEngine: MemoryStudioAudioEngine(),
      logger: logger,
    ),
  );

  /// Dos platos de 128 y 120 BPM con tonalidades distintas.
  void loadBoth(DjConsoleViewModel vm) {
    vm.loadTrackSimple('A', title: 'A', bpm: 128, camelotKey: '8A');
    vm.loadTrackSimple('B', title: 'B', bpm: 120, camelotKey: '3A');
  }

  test('tocar y soltar el jog conserva bloqueo y tonalidad', () async {
    final engine = _SpyEngine();
    final vm = consoleOn(engine);
    loadBoth(vm);
    vm.toggleKeyLock('A');
    vm.syncKey('A');
    vm.adjustPitch('A', 0.04);
    final semitones = vm.deckA.pitchSemitonesShift.toDouble();
    expect(semitones, isNot(0));

    vm.scratchDeck('A', 0.3);
    var sent = engine.track(_trackA).timePitch!;
    expect((sent.keyLock, sent.semitones), (false, semitones));

    vm.endScratch('A');
    sent = engine.track(_trackA).timePitch!;
    expect(sent, (keyLock: false, tempo: 1.04, semitones: semitones));

    vm.setJogMode(vm.jogMode);
    vm.beginJogTouch('A');
    vm.endJogTouch('A');
    expect(engine.track(_trackA).timePitch, sent);
    vm.dispose();
  });

  group('cargar una canción deja el motor como la pantalla', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('dj_sync'));
    tearDown(() => temp.deleteSync(recursive: true));

    final routes = <String, Future<void> Function(DjConsoleViewModel, String)>{
      'con seguimiento de pulso': (vm, _) async {
        vm.loadTrackWithBeatTracking(
          'A',
          title: 'N',
          artist: 'N',
          audioSamples: _tone(),
        );
      },
      'con análisis asíncrono': (vm, _) => vm.loadTrackWithBeatTrackingAsync(
        'A',
        title: 'N',
        artist: 'N',
        audioSamples: _tone(),
      ),
      'con metadatos': (vm, _) async =>
          vm.loadTrackSimple('A', title: 'N', bpm: 100),
      'desde un archivo local': (vm, dir) async {
        final file = File('$dir/pista.wav')..writeAsBytesSync([0]);
        await vm.loadDeckTrack(deckId: 'A', filePath: file.path);
      },
      'desde bytes WAV': (vm, _) => vm.loadDeckTrack(
        deckId: 'A',
        wavBytes: CanonicalWavCodec.encodeMono(
          _tone(),
          sampleRate: 44100,
          enableTpdfDither: false,
        ),
      ),
      'desde un preset': (vm, _) => vm.loadDeckTrack(deckId: 'A', title: 'N'),
      'desde una ruta que no se puede leer': (vm, dir) =>
          vm.loadDeckTrack(deckId: 'A', filePath: '$dir/no_existe.mp3'),
    };

    for (final route in routes.entries) {
      test(route.key, () async {
        final engine = _SpyEngine();
        final vm = consoleOn(engine);
        loadBoth(vm);
        vm.toggleKeyLock('A');
        vm.syncKey('A');
        vm.adjustPitch('A', 0.04);
        vm.setEqGains('A', low: 0.5);
        vm.toggleEqKill('A', 'mid');
        vm.setChannelFilter('A', 0.5);
        vm.toggleChannelDelay('A');
        engine.forget();

        await route.value(vm, temp.path);

        expect(vm.deckA.trackTitle, isNot('A'), reason: 'no se cargó');
        expect(vm.deckA.pitchMultiplier, 1.0);
        expect(vm.deckA.pitchSemitonesShift, 0);
        _expectEngineMatchesScreen(engine, vm, 'A');
        vm.dispose();
      });
    }

    test('al abrir la consola', () {
      final engine = _SpyEngine();
      final orchestrator = DjPerformanceOrchestrator()
        ..adjustPitch('A', 0.04)
        ..setChannelFilter('B', -0.5);
      final vm = consoleOn(engine, orchestrator: orchestrator);
      _expectEngineMatchesScreen(engine, vm, 'A');
      _expectEngineMatchesScreen(engine, vm, 'B');
      vm.dispose();
    });
  });

  group('mezcla automática', () {
    void expectTempoAndBass(_SpyEngine engine, DjConsoleViewModel vm) {
      for (final (id, deck) in [('A', vm.deckA), ('B', vm.deckB)]) {
        final track = engine.track(_trackOf(id));
        expect(
          track.timePitch,
          (
            keyLock: deck.isKeyLockEnabled,
            tempo: deck.pitchMultiplier,
            semitones: deck.pitchSemitonesShift.toDouble(),
          ),
          reason: 'tempo de $id con progreso ${vm.automix.progress}',
        );
        expect(track.eq[0], (
          gain: deck.gainLow,
          kill: deck.isKillLow,
        ), reason: 'graves de $id con progreso ${vm.automix.progress}');
      }
    }

    testWidgets('cada paso y el último mandan tempo y graves', (tester) async {
      final engine = _SpyEngine();
      final vm = consoleOn(engine);
      loadBoth(vm);
      // La consola no pide rampa de tempo; el orquestador sí la ofrece.
      vm.orchestrator.startSmartAutomix(
        AutomixDirection.deckAToDeckB,
        durationBars: 1,
        enableTempoRamp: true,
      );
      vm.notifyListeners();
      final tempos = <double>{};
      var steps = 0;
      while (vm.automix.isActive && steps++ < 200) {
        engine.forget();
        await tester.pump(const Duration(milliseconds: 33));
        expectTempoAndBass(engine, vm);
        tempos.add(vm.deckA.pitchMultiplier);
      }
      expect(vm.automix.isActive, isFalse);
      expect(tempos.length, greaterThan(10));
      expect(vm.deckA.gainLow, 0.25);
      vm.dispose();
    });

    final cancellations = <String, void Function(DjConsoleViewModel)>{
      'con el botón': (vm) => vm.cancelSmartAutomix(),
      'con el crossfader': (vm) => vm.setCrossfaderPosition(0),
      'con una tecla': (vm) => vm.executeAction(DjAction.toggleSmartAutomix),
    };
    for (final cancel in cancellations.entries) {
      testWidgets('al cancelar ${cancel.key} manda tempo y graves', (
        tester,
      ) async {
        final engine = _SpyEngine();
        final vm = consoleOn(engine);
        loadBoth(vm);
        vm.startSmartAutomix(AutomixDirection.deckAToDeckB, durationBars: 1);
        for (var i = 0; i < 28; i++) {
          await tester.pump(const Duration(milliseconds: 33));
        }
        engine.forget();
        cancel.value(vm);
        expect(vm.automix.isActive, isFalse);
        expectTempoAndBass(engine, vm);
        vm.dispose();
        await tester.pump(const Duration(milliseconds: 200));
      });
    }
  });

  group('el eco dura un pulso del tempo que suena', () {
    for (final rate in [48000, 44100]) {
      test('con el motor a $rate Hz', () async {
        final engine = _SpyEngine(sampleRate: rate);
        final vm = consoleOn(engine);
        await vm.selectMidiProfile(DjMidiProfileEntity.ddjFlx4Default());
        loadBoth(vm);
        vm.toggleChannelDelay('A');
        _expectEchoFollowsScreen(engine, vm, 'A');

        var bpm = vm.deckA.effectiveBpm;
        void changes(String control, void Function() change) {
          engine.forget();
          change();
          expect(vm.deckA.effectiveBpm, isNot(bpm), reason: control);
          bpm = vm.deckA.effectiveBpm;
          _expectEchoFollowsScreen(engine, vm, 'A');
        }

        changes('ratón', () => vm.adjustPitch('A', 0.04));
        changes(
          'teclado',
          () => expect(
            vm.handleKeyEvent(
              const KeyDownEvent(
                physicalKey: PhysicalKeyboardKey.keyS,
                logicalKey: LogicalKeyboardKey.keyS,
                timeStamp: Duration.zero,
              ),
            ),
            isTrue,
          ),
        );
        changes(
          'teclado, volver a cero',
          () => vm.executeAction(DjAction.deckAPitchReset),
        );
        changes(
          'controlador MIDI',
          () => expect(
            vm.injectMidiMessage(
              DjMidiMessage.fromControlKey('midi:ch1:cc:0', value: 100)!,
            ),
            isTrue,
          ),
        );
        changes(
          'cuadrícula',
          () => vm.setBeatGrid('A', const DjBeatGrid(bpm: 90, offsetMs: 0)),
        );
        vm.dispose();
      });
    }
  });

  test('cada cambio de tempo manda una sola orden de tempo', () async {
    final engine = _SpyEngine();
    final vm = consoleOn(engine);
    await vm.selectMidiProfile(DjMidiProfileEntity.ddjFlx4Default());
    loadBoth(vm);
    final changes = <String, void Function()>{
      'subir': () => vm.adjustPitch('A', 0.02),
      'volver a cero': () => vm.resetPitch('A'),
      'sincronizar': () => vm.syncBpm('A'),
      'reloj maestro': () => vm.syncDeckToBpm('A', 126),
      'bloqueo': () => vm.toggleKeyLock('A'),
      'tonalidad': () => vm.syncKey('A'),
      'tecla': () => vm.executeAction(DjAction.deckAPitchUp),
      'MIDI': () => vm.injectMidiMessage(
        DjMidiMessage.fromControlKey('midi:ch1:cc:0', value: 30)!,
      ),
      'soltar el jog': () => vm.endScratch('A'),
    };
    for (final change in changes.entries) {
      engine.forget();
      change.value();
      expect(engine.track(_trackA).timePitchOrders, 1, reason: change.key);
    }
    vm.dispose();
  });

  test('sin motor nativo se conserva la velocidad de antes', () {
    final channels = MemoryStudioAudioEngine();
    final vm = DjConsoleViewModel(
      deckAudioPlayer: DjDeckAudioService(
        enableNativeGraph: false,
        audioEngine: channels,
      ),
    );
    final channel = channels.getChannel('dj_deck_a');
    loadBoth(vm);
    vm.adjustPitch('A', 0.04);
    vm.syncKey('A');
    expect(channel.playbackRate, 1.04, reason: 'con bloqueo');

    vm.toggleKeyLock('A');
    final semitones = vm.deckA.pitchSemitonesShift;
    expect(semitones, isNot(0));
    final shifted = (1.04 * math.pow(2.0, semitones / 12.0)).clamp(0.5, 2.0);
    expect(channel.playbackRate, closeTo(shifted, 1e-9), reason: 'sin bloqueo');

    vm.scratchDeck('A', 0.3);
    vm.endScratch('A');
    expect(channel.playbackRate, closeTo(shifted, 1e-9), reason: 'tras el jog');
    vm.dispose();
  });

  test('un rechazo del motor deja un aviso y no lo repite', () {
    final engine = _SpyEngine();
    final logger = _SpyLogger();
    final vm = consoleOn(engine, logger: logger);
    loadBoth(vm);
    expect(logger.warnings, isEmpty);

    engine.timePitchResult = -1;
    for (var i = 0; i < 3; i++) {
      vm.adjustPitch('A', 0.01);
    }
    expect(logger.warnings, hasLength(1));
    expect(logger.warnings.single, contains('timePitch del deck A'));

    engine.timePitchResult = 0;
    vm.adjustPitch('A', 0.01);
    engine.timePitchResult = -1;
    vm.adjustPitch('A', 0.01);
    expect(logger.warnings, hasLength(2), reason: 'vuelve a fallar');
    vm.dispose();
  });
}
