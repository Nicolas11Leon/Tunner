import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/dsl/domain/tunner_ast_node.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_compiler.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_semantic_validator.dart';

void main() {
  final validator = TunnerDslSemanticValidator();
  final compiler = TunnerDslCompiler();

  test('reports invalid declarations and nested statements', () {
    const program = ProgramNode([
      TempoStatementNode(0),
      ChannelDeclNode(''),
      ConnectStatementNode(source: '', destination: 'master'),
      SetParamStatementNode(target: 'synth', parameter: '', value: 1),
      NoteStatementNode(pitch: 'invalid', durationFraction: '1/0'),
      ChordStatementNode(pitches: ['C4', 'invalid'], durationFraction: '-1/4'),
      RestStatementNode('bad'),
      LoopStatementNode(count: 0, body: [KeyStatementNode('')]),
      TrackStatementNode(
        name: '',
        body: [
          VoiceStatementNode(name: '', body: [VelStatementNode(128)]),
        ],
      ),
      MeterStatementNode('x/4'),
      TupletStatementNode(ratio: '1/2/3', body: []),
    ]);
    final result = validator.validate(program);
    expect(result.hasErrors, isTrue);
    expect(result.diagnostics.length, 16);
    final messages = result.diagnostics.map((d) => d.message).join('|');
    for (final fragment in [
      'tempo',
      'canal',
      'Conexion',
      'Parametro',
      'Altura',
      'denominador',
      'negativa',
      'Formato',
      'bucle',
      'pista',
      'voz',
      'velocidad',
      'tonalidad',
      'numerica',
    ]) {
      expect(messages, contains(fragment));
    }
  });

  test('compiles nested voices, rests, loops and duration variants', () {
    const program = ProgramNode([
      TempoStatementNode(96),
      ChannelDeclNode('piano'),
      ConnectStatementNode(source: 'piano', destination: 'master'),
      SetParamStatementNode(target: 'song', parameter: 'title', value: 'Study'),
      MeterStatementNode('3/4'),
      KeyStatementNode('C'),
      TrackStatementNode(
        name: 'piano',
        body: [
          VoiceStatementNode(
            name: 'upper',
            body: [
              VelStatementNode(90),
              TupletStatementNode(
                ratio: '3/2',
                body: [
                  NoteStatementNode(
                    pitch: 'C4',
                    durationFraction: '1/1',
                    tied: true,
                  ),
                  NoteStatementNode(pitch: 'D4', durationFraction: '1/2'),
                  ChordStatementNode(
                    pitches: ['E4', 'G4'],
                    durationFraction: '1/8',
                  ),
                ],
              ),
            ],
          ),
          LoopStatementNode(count: 2, body: [RestStatementNode('1/16')]),
          NoteStatementNode(pitch: 'rest', durationFraction: '1/4'),
          NoteStatementNode(pitch: '--', durationFraction: '1/4'),
          TransportStatementNode('play'),
        ],
      ),
    ]);
    expect(validator.validate(program).isSuccess, isTrue);
    final score = compiler.compile(program);
    expect(score.metadata.title, 'Study');
    expect(score.metadata.initialTempo, 96);
    expect(score.parts.single.id, 'piano');
    expect(score.measures.single.voices[1]!.length, 7);
  });

  test('empty program produces a playable default score', () {
    final score = compiler.compile(const ProgramNode([]));
    expect(score.parts, hasLength(1));
    expect(score.measures, hasLength(1));
    expect(validator.validate(const ProgramNode([])).isSuccess, isTrue);
  });
}
