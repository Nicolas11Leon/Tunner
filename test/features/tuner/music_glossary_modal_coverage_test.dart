import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/music_glossary.dart';
import 'package:tunner/features/tuner/presentation/widgets/music_glossary_modal.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _GlossaryAudio implements TunerViewModel {
  int renders = 0;
  int plays = 0;
  bool fail = false;

  @override
  Future<Uint8List> renderGlossaryExample(MusicGlossaryEntry entry) async {
    renders++;
    if (fail) throw StateError('audio unavailable');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> playGlossaryAudio(Uint8List bytes) async {
    plays++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('filters, plays cached examples and clears the playing state', (
    tester,
  ) async {
    final audio = _GlossaryAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MusicGlossaryModal(viewModel: audio)),
      ),
    );
    expect(find.text('Glosario musical'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'sin coincidencias xyz');
    await tester.pump();
    expect(find.text('Sin términos coincidentes.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Unísono');
    await tester.pump();
    final play = find.byTooltip('Escuchar ejemplo de Unísono');
    await tester.tap(play);
    await tester.pump();
    expect(audio.renders, 1);
    expect(audio.plays, 1);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(of: play, matching: find.byType(IconButton)),
          )
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(play);
    await tester.pump();
    expect(audio.renders, 1);
    expect(audio.plays, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reports render errors and allows retry', (tester) async {
    final audio = _GlossaryAudio()..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MusicGlossaryModal(viewModel: audio)),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Unísono');
    await tester.pump();
    final play = find.byTooltip('Escuchar ejemplo de Unísono');
    await tester.tap(play);
    await tester.pump();
    expect(find.textContaining('No se pudo reproducir:'), findsOneWidget);
    audio.fail = false;
    await tester.tap(play);
    await tester.pump();
    expect(find.textContaining('No se pudo reproducir:'), findsNothing);
    expect(audio.plays, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
