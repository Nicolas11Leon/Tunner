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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Two decks render continuously through tempo and loop changes',
    () async {
      final graph = NativeAudioEngineFfi(sampleRate: _rate, blockSize: _block);
      expect(graph.isNativeAvailable, isTrue);
      final service = DjDeckAudioService(graphEngine: graph);
      final orchestrator = DjPerformanceOrchestrator();
      final vm = DjConsoleViewModel(
        orchestrator: orchestrator,
        deckAudioPlayer: service,
      );
      final previousAnalysisMode =
          DjVmTrackLoaderController.runAnalysisInIsolate;
      DjVmTrackLoaderController.runAnalysisInIsolate = false;
      addTearDown(() {
        DjVmTrackLoaderController.runAnalysisInIsolate = previousAnalysisMode;
        vm.dispose();
        graph.dispose();
      });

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
        expect(graph.renderBlock(leftOut: left, rightOut: right), 0);
        final rms = _rms(left, right);
        if (block % 172 == 80) {
          final step = (block ~/ 172) % 6;
          if (step == 0 || step == 2) {
            final a = _tonePower(left, 440);
            final b = _tonePower(left, 660);
            if (step == 0) {
              expect(a, greaterThan(b * 5), reason: 'deck A, block $block');
              isolatedA = true;
            } else {
              expect(b, greaterThan(a * 5), reason: 'deck B, block $block');
              isolatedB = true;
            }
          }
        }
        expect(rms.isFinite, isTrue, reason: 'block $block');
        expect(rms, lessThan(1.0), reason: 'block $block');
        if (block > 10 && rms < 0.00001) {
          silentBlocks++;
          expect(silentBlocks, lessThan(5), reason: 'block $block');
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
