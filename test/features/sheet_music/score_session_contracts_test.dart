import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/sheet_music/domain/score_session.dart';

void main() {
  HierarchicalScore score(String title) =>
      HierarchicalScore(title: title, baseBpm: 120, measures: []);

  test('selección, historial limitado y restauración de partituras', () {
    final session = ScoreSession(maxHistoryLength: 2);
    expect(session.activeComposer, ScoreSession.defaultComposer);
    expect(session.undo(), isNull);
    final a = session.setActiveScore(score('A'), composer: ' Autor ')!;
    final b = session.setActiveScore(score('B'), scoreId: 'b')!;
    expect(a.composer, 'Autor');
    expect(session.scoreCount, 2);
    expect(session.getScore('b'), b.score);
    expect(session.selectActiveScore(' '), isNull);
    expect(session.selectActiveScore('missing'), isNull);
    session.selectActiveScore(a.scoreId);
    expect(session.activeSongPackage?.title, 'A');
    expect(session.undo()!.activeScore?.title, 'B');
    expect(session.canRedo, isTrue);
    expect(session.redo()!.activeScore?.title, 'A');
    session.updateActiveScore(score('A editada'));
    expect(session.activeScoreId, a.scoreId);
    final snap = session.snapshot();
    expect(() => snap.entries.clear(), throwsUnsupportedError);
    session.clear(recordHistory: true);
    expect(session.hasActiveScore, isFalse);
    expect(session.undo()!.activeScore?.title, 'A editada');
    session.clear();
    expect(session.canUndo, isFalse);
    expect(session.canRedo, isFalse);
  });

  test('resuelve identificadores y conserva metadatos del paquete', () {
    final session = ScoreSession();
    final entry = session.setActiveScore(score('A'), scoreId: 'score_1')!;
    expect(session.allocateScoreId(), 'score_2');
    final package = entry.toSongPackage();
    session.setActiveScore(score('B'), songPackage: package);
    expect(session.activeScoreId, 'score_1');
    expect(session.activeSongPackage!.title, 'B');
    expect(session.setActiveScore(null), isNull);
    expect(session.activeScoreId, isNull);
    expect(session.setActiveScore(null), isNull);
  });
}
