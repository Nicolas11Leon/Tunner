import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/domain/dj_performance_orchestrator.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_track_loader_controller.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

const _rate = 44100;
const _block = 1024;

Uint8List _tone(double hz) {
  final samples = List<double>.generate(
    _rate * 3,
    (i) => 0.15 * math.sin(2 * math.pi * hz * i / _rate),
  );
  return CanonicalWavCodec.encodeMono(
    samples,
    sampleRate: _rate,
    enableTpdfDither: false,
  );
}

double _rms(Float32List left, Float32List right) {
  var energy = 0.0;
  for (var i = 0; i < left.length; i++) {
    if (!left[i].isFinite || !right[i].isFinite) return double.nan;
    energy += left[i] * left[i] + right[i] * right[i];
  }
  return math.sqrt(energy / (2 * left.length));
}

double _tonePower(Float32List samples, double hz) {
  var real = 0.0;
  var imaginary = 0.0;
  for (var i = 0; i < samples.length; i++) {
    final phase = 2 * math.pi * hz * i / _rate;
    real += samples[i] * math.cos(phase);
    imaginary += samples[i] * math.sin(phase);
  }
  return real * real + imaginary * imaginary;
}

/// Últimos bloques medidos. Se imprime si la prueba falla, para ver en qué
/// bloque empezó la desviación sin tener que repetirla.
class _BlockTrace {
  static const _kept = 12;
  final _lines = <String>[];

  void add(int block, int micros, double rms, TunnerEngineMetersSnapshot m) {
    if (_lines.length == _kept) _lines.removeAt(0);
    _lines.add(
      'block $block: ${micros}us, graph blocks ${m.callbackCount}, '
      'frames ${m.processedFrames}, peak A ${m.trackPeaks[7]}, '
      'peak B ${m.trackPeaks[8]}, limiter ${m.limiterGainReductionDb} dB, '
      'rms $rms, dropped ${m.commandQueueDropped}, '
      'overruns ${m.captureOverruns}',
    );
  }

  @override
  String toString() => _lines.join('\n');
}

/// Dos platos con un tono de 3 s cada uno sobre un grafo sin dispositivo.
Future<
  ({
    NativeAudioEngineFfi graph,
    DjConsoleViewModel vm,
    DjPerformanceOrchestrator orchestrator,
  })
>
_loadTwoDecks() async {
  final graph = NativeAudioEngineFfi(sampleRate: _rate, blockSize: _block);
  expect(graph.isNativeAvailable, isTrue);
  final orchestrator = DjPerformanceOrchestrator();
  final vm = DjConsoleViewModel(
    orchestrator: orchestrator,
    deckAudioPlayer: DjDeckAudioService(graphEngine: graph),
  );
  final previousAnalysisMode = DjVmTrackLoaderController.runAnalysisInIsolate;
  DjVmTrackLoaderController.runAnalysisInIsolate = false;
  addTearDown(() {
    DjVmTrackLoaderController.runAnalysisInIsolate = previousAnalysisMode;
    vm.dispose();
    graph.dispose();
  });
  // El grafo admite un solo hilo: con el dispositivo abierto habría dos (#1523).
  expect(graph.isDuplexRunning, isFalse);

  await vm.loadDeckTrack(
    deckId: 'A',
    wavBytes: _tone(440),
    title: 'A',
    bpm: 120,
  );
  await vm.loadDeckTrack(
    deckId: 'B',
    wavBytes: _tone(660),
    title: 'B',
    bpm: 128,
  );
  return (graph: graph, vm: vm, orchestrator: orchestrator);
}

/// Canal izquierdo de [blocks] bloques con solo los platos de [decks] sonando.
Future<Float32List> _renderDecks(String decks, int blocks) async {
  final (:graph, :vm, orchestrator: _) = await _loadTwoDecks();
  for (final deck in decks.split('')) {
    vm.playDeck(deck);
  }
  vm.toggleLoop('A');
  vm.toggleLoop('B');
  vm.setCrossfaderPosition(0.0);
  final left = Float32List(_block);
  final right = Float32List(_block);
  final samples = Float32List(blocks * _block);
  for (var block = 0; block < blocks; block++) {
    expect(graph.renderBlock(leftOut: left, rightOut: right), 0);
    samples.setAll(block * _block, left);
  }
  return samples;
}

/// Primer bloque en el que [a] y [b] difieren en alguna muestra, o -1.
int _firstDifferentBlock(Float32List a, Float32List b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return i ~/ _block;
  }
  return -1;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Isolated decks and their mix render the same samples every time',
    () async {
      // 8 s: cada plato vuelve al principio de su bucle de 2 s varias veces.
      const blocks = (8 * _rate) ~/ _block;
      final reference = <String, Float32List>{};
      for (final decks in ['A', 'B', 'AB']) {
        final first = reference[decks] = await _renderDecks(decks, blocks);
        for (var repeat = 0; repeat < 3; repeat++) {
          expect(
            _firstDifferentBlock(first, await _renderDecks(decks, blocks)),
            -1,
            reason: 'decks $decks, repeat $repeat',
          );
        }
      }

      // Por debajo del techo del limitador el grafo es lineal: la mezcla es la
      // suma de los platos. El bloque 0 queda fuera porque contiene la rampa con
      // la que se silencia el plato que no suena.
      final a = reference['A']!;
      final b = reference['B']!;
      final mix = reference['AB']!;
      var worst = 0.0;
      for (var i = _block; i < mix.length; i++) {
        worst = math.max(worst, (mix[i] - a[i] - b[i]).abs());
      }
      expect(worst, lessThan(1e-6));
    },
  );

  test(
    'Two decks render continuously through tempo and loop changes',
    () async {
      final (:graph, :vm, :orchestrator) = await _loadTwoDecks();
      vm.playDeck('A');
      vm.playDeck('B');
      vm.toggleLoop('A');
      vm.toggleLoop('B');
      expect(vm.deckA.isLoopActive, isTrue);
      expect(vm.deckB.isLoopActive, isTrue);

      final left = Float32List(_block);
      final right = Float32List(_block);
      const blocks = (120 * _rate) ~/ _block;
      var silentBlocks = 0;
      var rendered = 0;
      var isolatedA = false;
      var isolatedB = false;
      final trace = _BlockTrace();
      final watch = Stopwatch();
      for (var block = 0; block < blocks; block++) {
        // Schedule controls by audio time, independently of the UI timer.
        if (block % 172 == 0) {
          final step = (block ~/ 172) % 6;
          vm.setCrossfaderPosition([-1.0, 0.0, 1.0, 0.0, -0.5, 0.5][step]);
          vm.syncDeckToBpm('A', [120.0, 124.0, 116.0][step % 3]);
          vm.syncDeckToBpm('B', [128.0, 124.0, 132.0][step % 3]);
          if (step == 2) {
            vm.halveLoop('A');
            vm.doubleLoop('B');
          } else if (step == 4) {
            vm.doubleLoop('A');
            vm.halveLoop('B');
          }
        }
        watch
          ..reset()
          ..start();
        expect(graph.renderBlock(leftOut: left, rightOut: right), 0);
        watch.stop();
        final rms = _rms(left, right);
        final meters = graph.readMeters();
        trace.add(block, watch.elapsedMicroseconds, rms, meters);
        expect(
          meters.callbackCount,
          block + 1,
          reason: 'another thread rendered this graph\n$trace',
        );
        if (block % 172 == 80) {
          final step = (block ~/ 172) % 6;
          if (step == 0 || step == 2) {
            final a = _tonePower(left, 440);
            final b = _tonePower(left, 660);
            if (step == 0) {
              expect(
                a,
                greaterThan(b * 5),
                reason: 'deck A, block $block\n$trace',
              );
              isolatedA = true;
            } else {
              expect(
                b,
                greaterThan(a * 5),
                reason: 'deck B, block $block\n$trace',
              );
              isolatedB = true;
            }
          }
        }
        expect(rms.isFinite, isTrue, reason: 'block $block');
        expect(rms, lessThan(1.0), reason: 'block $block');
        if (block > 10 && rms < 0.00001) {
          silentBlocks++;
          expect(silentBlocks, lessThan(5), reason: 'block $block\n$trace');
        } else {
          silentBlocks = 0;
        }
        rendered++;
        orchestrator.advanceDeckPlayback('A', (_block * 1000 / _rate).round());
        orchestrator.advanceDeckPlayback('B', (_block * 1000 / _rate).round());
      }
      expect(rendered * _block / _rate, greaterThanOrEqualTo(119));
      expect(isolatedA && isolatedB, isTrue);
      expect(vm.deckA.isPlaying && vm.deckB.isPlaying, isTrue);
      expect(vm.deckA.isLoopActive && vm.deckB.isLoopActive, isTrue);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
