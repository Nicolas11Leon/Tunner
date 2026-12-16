import 'package:tunner/core/music_domain/score_tree.dart';

/// Expande una vez cada sección simple. Un cierre sin apertura usa el inicio
/// de la sección actual; se rechazan aperturas anidadas para no inventar saltos.
List<MeasureEntity> expandPdfRepeats(List<MeasureEntity> input) {
  final output = <MeasureEntity>[];
  int? start;
  var nextSection = 0;
  for (var i = 0; i < input.length; i++) {
    final measure = input[i];
    if (measure.repeatStart) {
      if (start != null) {
        throw const FormatException('Repeticiones anidadas no soportadas.');
      }
      start = i;
    }
    output.add(measure);
    if (measure.repeatEnd) {
      final from = start ?? nextSection;
      for (var n = from; n <= i; n++) {
        output.add(input[n]);
      }
      start = null;
      nextSection = i + 1;
    }
  }
  if (start != null) {
    throw const FormatException(
      'Repetición sin cierre en páginas seleccionadas.',
    );
  }
  return [
    for (var i = 0; i < output.length; i++)
      output[i].copyWith(index: i, repeatStart: false, repeatEnd: false),
  ];
}
