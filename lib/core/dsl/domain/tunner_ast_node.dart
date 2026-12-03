/// Clase base inmutable para todos los nodos del Arbol de Sintaxis Abstracta (AST) de Tunner DSL.
abstract class TunnerAstNode {
  const TunnerAstNode();

  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context);
}

abstract class TunnerStatementNode extends TunnerAstNode {
  const TunnerStatementNode();
}

class ProgramNode extends TunnerAstNode {
  final List<TunnerStatementNode> statements;

  const ProgramNode(this.statements);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitProgram(this, context);
}

class TempoStatementNode extends TunnerStatementNode {
  final double bpm;

  const TempoStatementNode(this.bpm);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitTempo(this, context);
}

class ChannelDeclNode extends TunnerStatementNode {
  final String channelName;

  const ChannelDeclNode(this.channelName);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitChannelDecl(this, context);
}

class ConnectStatementNode extends TunnerStatementNode {
  final String source;
  final String destination;

  const ConnectStatementNode({required this.source, required this.destination});

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitConnect(this, context);
}

class SetParamStatementNode extends TunnerStatementNode {
  final String target;
  final String parameter;
  final dynamic value;
  final String? unit;

  const SetParamStatementNode({
    required this.target,
    required this.parameter,
    required this.value,
    this.unit,
  });

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitSetParam(this, context);
}

class NoteStatementNode extends TunnerStatementNode {
  final String pitch;
  final String durationFraction;
  final bool tied;
  final List<String> articulations;

  const NoteStatementNode({
    required this.pitch,
    required this.durationFraction,
    this.tied = false,
    this.articulations = const [],
  });

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitNote(this, context);
}

class ChordStatementNode extends TunnerStatementNode {
  final List<String> pitches;
  final String durationFraction;

  const ChordStatementNode({
    required this.pitches,
    required this.durationFraction,
  });

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitChord(this, context);
}

class RestStatementNode extends TunnerStatementNode {
  final String durationFraction;

  const RestStatementNode(this.durationFraction);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitRest(this, context);
}

class TransportStatementNode extends TunnerStatementNode {
  final String action;

  const TransportStatementNode(this.action);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitTransport(this, context);
}

class LoopStatementNode extends TunnerStatementNode {
  final int count;
  final List<TunnerStatementNode> body;

  const LoopStatementNode({required this.count, required this.body});

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitLoop(this, context);
}

class TrackStatementNode extends TunnerStatementNode {
  final String name;
  final List<TunnerStatementNode> body;

  const TrackStatementNode({required this.name, required this.body});

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitTrack(this, context);
}

class KeyStatementNode extends TunnerStatementNode {
  final String keyName;

  const KeyStatementNode(this.keyName);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitKey(this, context);
}

class MeterStatementNode extends TunnerStatementNode {
  final String meterValue;

  const MeterStatementNode(this.meterValue);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitMeter(this, context);
}

class VoiceStatementNode extends TunnerStatementNode {
  final String name;
  final List<TunnerStatementNode> body;

  const VoiceStatementNode({required this.name, required this.body});

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitVoice(this, context);
}

class TupletStatementNode extends TunnerStatementNode {
  final String ratio;
  final List<TunnerStatementNode> body;

  const TupletStatementNode({required this.ratio, required this.body});

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitTuplet(this, context);
}

class VelStatementNode extends TunnerStatementNode {
  final int velocity;

  const VelStatementNode(this.velocity);

  @override
  R accept<R, C>(TunnerAstVisitor<R, C> visitor, C context) =>
      visitor.visitVel(this, context);
}

abstract class TunnerAstVisitor<R, C> {
  R visitProgram(ProgramNode node, C context);
  R visitTempo(TempoStatementNode node, C context);
  R visitChannelDecl(ChannelDeclNode node, C context);
  R visitConnect(ConnectStatementNode node, C context);
  R visitSetParam(SetParamStatementNode node, C context);
  R visitNote(NoteStatementNode node, C context);
  R visitChord(ChordStatementNode node, C context);
  R visitRest(RestStatementNode node, C context);
  R visitTransport(TransportStatementNode node, C context);
  R visitLoop(LoopStatementNode node, C context);
  R visitTrack(TrackStatementNode node, C context);
  R visitKey(KeyStatementNode node, C context);
  R visitMeter(MeterStatementNode node, C context);
  R visitVoice(VoiceStatementNode node, C context);
  R visitTuplet(TupletStatementNode node, C context);
  R visitVel(VelStatementNode node, C context);
}
