import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/domain/dj_channel_fx_entity.dart';

const _rate = 48000;
const _block = 512;
const _blocks = 150;

/// Las medidas empiezan tras el arranque de la mezcla.
const _settle = 4800;

/// Un segundo a 440 Hz y dos a 880 Hz: el instante del cambio mide la
/// velocidad y la frecuencia mide el tono.
Uint8List _song() {
  var phase = 0.0;
  final samples = List<double>.generate(_rate * 3, (i) {
    final value = 0.2 * math.sin(phase);
    phase += 2 * math.pi * (i < _rate ? 440 : 880) / _rate;
    return value;
  });
  return CanonicalWavCodec.encodeMono(
    samples,
    sampleRate: _rate,
    enableTpdfDither: false,
  );
}

/// Canal izquierdo del plato [deck] tras aplicar [controls].
Future<Float32List> _render(
  String deck,
  Future<void> Function(DjDeckAudioService service) controls,
) async {
  final graph = NativeAudioEngineFfi(sampleRate: _rate, blockSize: _block);
  expect(graph.isNativeAvailable, isTrue);
  final service = DjDeckAudioService(graphEngine: graph);
  addTearDown(() {
    service.dispose();
    graph.dispose();
  });
  await service.loadDeckTrack(deck, wavBytes: _song());
  await service.playDeck(deck);
  await service.setDeckVolume(deck, 1.0);
  await controls(service);
  expect(graph.isDuplexRunning, isFalse);
  final left = Float32List(_block);
  final right = Float32List(_block);
  final samples = Float32List(_blocks * _block);
  for (var block = 0; block < _blocks; block++) {
    expect(graph.renderBlock(leftOut: left, rightOut: right), 0);
    samples.setAll(block * _block, left);
  }
  return samples;
}

/// Frecuencia por cruces ascendentes en [seconds] a partir de [from].
double _hz(Float32List samples, double from, double seconds) {
  final start = (from * _rate).round();
  final end = start + (seconds * _rate).round();
  double? first;
  var last = 0.0;
  var cycles = 0;
  for (var i = start + 1; i < end; i++) {
    final a = samples[i - 1];
    final b = samples[i];
    if (a < 0 && b >= 0) {
      final at = i - 1 + a / (a - b);
      if (first == null) {
        first = at;
      } else {
        cycles++;
      }
      last = at;
    }
  }
  return cycles == 0 ? 0 : cycles * _rate / (last - first!);
}

/// Segundo de la salida en el que la canción pasa de 440 a 880 Hz (o a sus
/// transpuestas): primera ventana de 50 ms por encima de la media geométrica.
double _changeAt(Float32List samples, double pitch) {
  for (var at = _settle / _rate; at < 1.5; at += 0.01) {
    if (_hz(samples, at, 0.05) > 440 * math.sqrt2 * pitch) return at + 0.025;
  }
  return -1;
}

/// Valor eficaz de la diferencia, relativo al de la señal sin efecto.
double _difference(Float32List dry, Float32List wet) {
  var difference = 0.0;
  var energy = 0.0;
  for (var i = _settle; i < dry.length; i++) {
    difference += (wet[i] - dry[i]) * (wet[i] - dry[i]);
    energy += dry[i] * dry[i];
  }
  return math.sqrt(difference / energy);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final deck in <String>['A', 'B']) {
    test('plato $deck: el tempo, el bloqueo y la tonalidad se oyen', () async {
      final key = math.pow(2, 3 / 12).toDouble();
      final cases =
          <(String, Future<void> Function(DjDeckAudioService), double, double)>[
            ('sin tocar', (s) async {}, 1, 1),
            ('tempo', (s) => s.setDeckPlaybackRate(deck, 1.25), 1, 1.25),
            (
              'sin bloqueo',
              (s) => s.setDeckTimePitch(deck, keyLock: false, tempoRatio: 1.25),
              1.25,
              1.25,
            ),
            (
              'tonalidad',
              (s) => s.setDeckTimePitch(
                deck,
                keyLock: true,
                tempoRatio: 1,
                pitchSemitones: 3,
              ),
              key,
              1,
            ),
          ];
      for (final (name, apply, pitch, tempo) in cases) {
        final out = await _render(deck, apply);
        expect(
          _hz(out, _settle / _rate, 0.5),
          closeTo(440 * pitch, 440 * pitch * 0.005),
          reason: '$name: tono',
        );
        expect(
          _changeAt(out, pitch),
          closeTo(1 / tempo, 0.05),
          reason: '$name: velocidad',
        );
      }
    });

    test('plato $deck: el delay y cada Beat FX se oyen', () async {
      final dry = await _render(deck, (s) async {});
      final delayed = await _render(
        deck,
        (s) => s.setDeckDelay(
          deck,
          active: true,
          delaySeconds: 0.25,
          feedback: 0.4,
          dryWet: 0.5,
        ),
      );
      expect(_difference(dry, delayed), greaterThan(0.1), reason: 'delay');
      for (final type in DjBeatFxType.values) {
        if (type == DjBeatFxType.none) continue;
        final wet = await _render(
          deck,
          (s) => s.setDeckBeatFx(
            deck,
            type: type,
            active: true,
            bpm: 120,
            beatFactor: 0.5,
            dryWet: 0.8,
          ),
        );
        expect(_difference(dry, wet), greaterThan(0.1), reason: type.label);
      }
    });
  }
}
