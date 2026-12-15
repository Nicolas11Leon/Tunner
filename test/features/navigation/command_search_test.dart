import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/navigation/domain/command_search.dart';

void main() {
  const items = [
    ['Abrir afinación avanzada', 'dsp'],
    ['Afinación', 'dsp'],
    ['Metrónomo', 'tempo'],
    ['Exportar partitura', 'archivos'],
  ];

  List<List<String>> search(String query) =>
      CommandSearch.rank(items, query, (item) => item);

  test('normalizes accents and ranks exact titles first', () {
    expect(search('afinacion').first, items[1]);
    expect(search('metronomo').single, items[2]);
    expect(search(''), items);
  });

  test('matches transpositions, prefixes and multiple terms', () {
    expect(search('afinacoin').first, items[1]);
    expect(search('afin avan').single, items[0]);
    expect(search('export part').single, items[3]);
    expect(search('zzzzzz'), isEmpty);
  });
}
