import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/glossary_example_renderer.dart';
import 'package:tunner/features/pedagogy/domain/music_glossary.dart';

void main() {
  test('busca términos y categorías sin distinguir tildes', () {
    expect(MusicGlossary.search('sincopa').single.term, 'Síncopa');
    expect(MusicGlossary.search('armonía').length, 3);
    expect(MusicGlossary.search('inexistente'), isEmpty);
    expect(MusicGlossary.search(''), hasLength(MusicGlossary.entries.length));
  });

  test('cada ejemplo produce un WAV PCM local válido', () {
    for (final entry in MusicGlossary.entries) {
      final wav = GlossaryExampleRenderer.render(entry.tones);
      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
      expect(wav.length, greaterThan(44));
    }
    expect(() => GlossaryExampleRenderer.render([]), throwsArgumentError);
  });
}
