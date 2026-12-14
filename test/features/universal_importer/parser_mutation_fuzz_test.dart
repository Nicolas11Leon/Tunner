import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_parser.dart';
import 'package:tunner/features/universal_importer/data/abc_score_parser.dart';
import 'package:tunner/features/universal_importer/data/midi_score_parser.dart';
import 'package:tunner/features/universal_importer/data/musicxml_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/parsed_score_result_entity.dart';

const _mutationCount = 96;
const _maxInputBytes = 16 * 1024;
const _mask32 = 0xFFFFFFFF;

void main() {
  group('QA-09 deterministic parser mutation fuzzing', () {
    test('uses stable seeds and mutation order', () {
      final first = _DeterministicMutator(0x51413039);
      final second = _DeterministicMutator(0x51413039);
      final input = Uint8List.fromList([0x4D, 0x54, 0x68, 0x64]);

      expect(
        first.generate(input, mutationCount: 24).map(_hexCorpus),
        equals(second.generate(input, mutationCount: 24).map(_hexCorpus)),
      );
    });

    test(
      'rejects no malformed MusicXML input with an unexpected exception',
      () async {
        const parser = MusicXmlScoreParser();
        final seed = Uint8List.fromList(utf8.encode(_musicXmlSeed));
        await _exerciseScoreParser(
          format: 'MusicXML',
          fileName: 'fuzz.musicxml',
          seed: seed,
          parser: (bytes) =>
              parser.parseScoreData(bytes: bytes, fileName: 'fuzz.musicxml'),
          invariant: (result) {
            expect(result.format, 'MusicXML');
          },
        );
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );

    test(
      'rejects no malformed MIDI input with an unexpected exception',
      () async {
        const parser = MidiScoreParser();
        final seed = _midiSeed();
        await _exerciseScoreParser(
          format: 'MIDI',
          fileName: 'fuzz.mid',
          seed: seed,
          parser: (bytes) =>
              parser.parseScoreData(bytes: bytes, fileName: 'fuzz.mid'),
          invariant: (result) {
            expect(result.format, 'MIDI');
          },
        );
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );

    test(
      'rejects no malformed ABC input with an unexpected exception',
      () async {
        const parser = AbcScoreParser();
        final seed = Uint8List.fromList(utf8.encode(_abcSeed));
        await _exerciseScoreParser(
          format: 'ABC',
          fileName: 'fuzz.abc',
          seed: seed,
          parser: (bytes) =>
              parser.parseScoreData(bytes: bytes, fileName: 'fuzz.abc'),
          invariant: (result) {
            expect(result.format, 'ABC');
          },
        );
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );

    test(
      'returns bounded AST diagnostics for malformed Tunner DSL input',
      () {
        final parser = TunnerDslParser();
        final seed = Uint8List.fromList(utf8.encode(_dslSeed));
        final corpus = _DeterministicMutator(
          0x51413044,
        ).generate(seed, mutationCount: _mutationCount);

        for (var index = 0; index < corpus.length; index++) {
          final bytes = corpus[index];
          expect(bytes.length, lessThanOrEqualTo(_maxInputBytes));
          final source = utf8.decode(bytes, allowMalformed: true);
          final result = parser.parse(source);
          expect(
            result.program,
            isNotNull,
            reason: _reason('Tunner DSL', index, bytes),
          );
          expect(
            result.program!.statements.length,
            lessThanOrEqualTo(source.length + 1),
            reason: _reason('Tunner DSL', index, bytes),
          );
          expect(
            result.diagnostics.length,
            lessThanOrEqualTo(source.length + 1),
            reason: _reason('Tunner DSL', index, bytes),
          );
        }
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );
  });
}

Future<void> _exerciseScoreParser({
  required String format,
  required String fileName,
  required Uint8List seed,
  required Future<ParsedScoreResult> Function(Uint8List bytes) parser,
  required void Function(ParsedScoreResult result) invariant,
}) async {
  final mutator = _DeterministicMutator(
    0x51413039 ^ format.codeUnits.fold(0, (a, b) => a + b),
  );
  final corpus = mutator.generate(seed, mutationCount: _mutationCount);
  expect(corpus, isNotEmpty);

  var validResults = 0;
  var formatRejections = 0;
  for (var index = 0; index < corpus.length; index++) {
    final bytes = corpus[index];
    expect(bytes.length, lessThanOrEqualTo(_maxInputBytes));
    try {
      final result = await parser(bytes);
      validResults++;
      expect(result.totalMeasures, greaterThanOrEqualTo(0));
      expect(result.totalNotes, greaterThanOrEqualTo(0));
      expect(
        result.package.score.measures.length,
        lessThanOrEqualTo(_maxInputBytes),
      );
      for (final measure in result.package.score.measures) {
        expect(measure.notes.length, lessThanOrEqualTo(_maxInputBytes));
      }
      invariant(result);
    } on FormatException {
      formatRejections++;
    } catch (error, stackTrace) {
      fail(
        '${_reason(format, index, bytes)} threw ${error.runtimeType}: $error\n$stackTrace',
      );
    }
  }

  expect(
    validResults + formatRejections,
    corpus.length,
    reason: '$format lost corpus cases.',
  );
  expect(
    validResults,
    greaterThan(0),
    reason: '$format seed was not accepted: $fileName.',
  );
}

class _DeterministicMutator {
  _DeterministicMutator(int seed) : _state = seed & _mask32 {
    if (_state == 0) _state = 0x6D2B79F5;
  }

  int _state;

  int _nextUint32() {
    var value = _state;
    value ^= (value << 13) & _mask32;
    value ^= value >> 17;
    value ^= (value << 5) & _mask32;
    _state = value & _mask32;
    return _state;
  }

  int _nextInt(int exclusiveMaximum) => _nextUint32() % exclusiveMaximum;

  List<Uint8List> generate(Uint8List seed, {required int mutationCount}) {
    if (seed.length > _maxInputBytes) {
      throw ArgumentError.value(
        seed.length,
        'seed.length',
        'Exceeds fuzz input cap.',
      );
    }

    final corpus = <Uint8List>[Uint8List.fromList(seed)];
    final truncationPoints = <int>{0, 1, 4, seed.length ~/ 2, seed.length - 1}
      ..removeWhere((point) => point < 0 || point >= seed.length);
    for (final point in truncationPoints) {
      corpus.add(Uint8List.fromList(seed.sublist(0, point)));
    }

    for (var index = 0; index < mutationCount; index++) {
      final bytes = seed.toList(growable: true);
      final operation = index % 4;
      if (operation == 0 && bytes.isNotEmpty) {
        final position = _nextInt(bytes.length);
        bytes[position] ^= 1 << _nextInt(8);
      } else if (operation == 1 && bytes.isNotEmpty) {
        bytes[_nextInt(bytes.length)] = _nextInt(256);
      } else if (operation == 2 && bytes.length < _maxInputBytes) {
        final position = _nextInt(bytes.length + 1);
        final insertCount = (1 + _nextInt(3)).clamp(
          1,
          _maxInputBytes - bytes.length,
        );
        bytes.insertAll(
          position,
          List<int>.generate(insertCount, (_) => _nextInt(256)),
        );
      } else if (bytes.isNotEmpty) {
        final start = _nextInt(bytes.length);
        final end = (start + 1 + _nextInt(4)).clamp(0, bytes.length);
        bytes.removeRange(start, end);
      }
      corpus.add(Uint8List.fromList(bytes));
    }
    return corpus;
  }
}

Uint8List _midiSeed() {
  const track = <int>[
    0x00, 0x90, 0x3C, 0x64, // NoteOn C4, velocity 100.
    0x60, 0x80, 0x3C, 0x00, // NoteOff after 96 ticks.
    0x00, 0xFF, 0x2F, 0x00, // End of track.
  ];
  return Uint8List.fromList([
    0x4D, 0x54, 0x68, 0x64, 0x00, 0x00, 0x00, 0x06,
    0x00, 0x00, 0x00, 0x01, 0x01, 0xE0, // Format 0, one track, PPQ 480.
    0x4D, 0x54, 0x72, 0x6B, 0x00, 0x00, 0x00, track.length,
    ...track,
  ]);
}

String _hexCorpus(Uint8List bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

String _reason(String format, int index, Uint8List bytes) =>
    'format=$format case=$index input=${_hexCorpus(bytes)}';

const _musicXmlSeed = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1"><part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes><note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note></measure></part></score-partwise>''';

const _abcSeed = '''X: 1
T: Fuzz seed
M: 4/4
L: 1/4
K: C
C D E F |''';

const _dslSeed = '''tempo 120;
note C4 1/4;
connect @synth.out -> @master.in;''';
