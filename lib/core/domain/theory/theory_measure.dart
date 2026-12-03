import 'expressive_note.dart';
import 'time_signature.dart';

class TheoryMeasure {
  final int measureNumber;
  final TimeSignature timeSignature;
  final Map<int, List<ExpressiveNote>> voices;
  final Map<String, Map<int, List<ExpressiveNote>>> partVoices;

  const TheoryMeasure({
    required this.measureNumber,
    required this.timeSignature,
    required this.voices,
    this.partVoices = const {},
  });

  /// Retorna las voces correspondientes a [partId], o [voices] como respaldo.
  Map<int, List<ExpressiveNote>> voicesForPart(String partId) {
    return partVoices[partId] ?? voices;
  }

  /// Verifica si la suma de duraciones en ticks de cada voz coincide con la medida del compas.
  bool get isValidByVoice {
    final targetTicks = timeSignature.totalTicks;
    for (final entry in voices.entries) {
      final voiceNotes = entry.value;
      // Las notas de gracia no suman ticks al compas metrico estandar
      final sumTicks = voiceNotes
          .where((n) => !n.grace)
          .fold<int>(0, (acc, n) => acc + n.ticks);
      if (sumTicks != targetTicks) {
        return false;
      }
    }
    return true;
  }

  Map<String, dynamic> toJson() => {
    'measureNumber': measureNumber,
    'timeSignature': timeSignature.toJson(),
    'voices': voices.map(
      (k, v) => MapEntry(k.toString(), v.map((n) => n.toJson()).toList()),
    ),
    if (partVoices.isNotEmpty)
      'partVoices': partVoices.map(
        (partId, vMap) => MapEntry(
          partId,
          vMap.map(
            (k, v) => MapEntry(k.toString(), v.map((n) => n.toJson()).toList()),
          ),
        ),
      ),
  };

  factory TheoryMeasure.fromJson(Map<String, dynamic> json) {
    final voicesMap = <int, List<ExpressiveNote>>{};
    final rawVoices = json['voices'] as Map<String, dynamic>? ?? {};
    rawVoices.forEach((k, v) {
      final voiceId = int.tryParse(k) ?? 1;
      final notesList =
          (v as List<dynamic>?)
              ?.map((n) => ExpressiveNote.fromJson(n as Map<String, dynamic>))
              .toList() ??
          [];
      voicesMap[voiceId] = notesList;
    });

    final partVoicesMap = <String, Map<int, List<ExpressiveNote>>>{};
    final rawPartVoices = json['partVoices'] as Map<String, dynamic>?;
    if (rawPartVoices != null) {
      rawPartVoices.forEach((partId, rawMap) {
        if (rawMap is Map<String, dynamic>) {
          final perPart = <int, List<ExpressiveNote>>{};
          rawMap.forEach((k, v) {
            final voiceId = int.tryParse(k) ?? 1;
            final notesList =
                (v as List<dynamic>?)
                    ?.map(
                      (n) => ExpressiveNote.fromJson(n as Map<String, dynamic>),
                    )
                    .toList() ??
                [];
            perPart[voiceId] = notesList;
          });
          partVoicesMap[partId] = perPart;
        }
      });
    }

    return TheoryMeasure(
      measureNumber: (json['measureNumber'] as num?)?.toInt() ?? 1,
      timeSignature: TimeSignature.fromJson(
        json['timeSignature'] as Map<String, dynamic>,
      ),
      voices: voicesMap,
      partVoices: partVoicesMap,
    );
  }
}
