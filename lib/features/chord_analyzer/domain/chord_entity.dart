/// Calidades o especies armónicas reconocidas por el analizador polifónico.
enum ChordQuality {
  major,
  minor,
  diminished,
  augmented,
  dominant7,
  major7,
  minor7,
  diminished7,
  halfDiminished7,
  sus4,
  sus2,
  minorMajor7,
  sixth,
  ninth,
  eleventh,
  thirteenth,
  add9,
  dominant7sus4,
  powerChord,
}

extension ChordQualityExtension on ChordQuality {
  String get nameSpanish {
    switch (this) {
      case ChordQuality.major:
        return 'Mayor';
      case ChordQuality.minor:
        return 'Menor';
      case ChordQuality.diminished:
        return 'Disminuido';
      case ChordQuality.augmented:
        return 'Aumentado';
      case ChordQuality.dominant7:
        return 'Séptima de Dominante';
      case ChordQuality.major7:
        return 'Séptima Mayor';
      case ChordQuality.minor7:
        return 'Séptima Menor';
      case ChordQuality.diminished7:
        return 'Séptima Disminuida';
      case ChordQuality.halfDiminished7:
        return 'Semidisminuido';
      case ChordQuality.sus4:
        return 'Suspendido de Cuarta';
      case ChordQuality.sus2:
        return 'Suspendido de Segunda';
      case ChordQuality.minorMajor7:
        return 'Menor con Séptima Mayor';
      case ChordQuality.sixth:
        return 'Sexta';
      case ChordQuality.ninth:
        return 'Novena';
      case ChordQuality.eleventh:
        return 'Undécima';
      case ChordQuality.thirteenth:
        return 'Trecena';
      case ChordQuality.add9:
        return 'Añadido con Novena';
      case ChordQuality.dominant7sus4:
        return 'Séptima de Dominante Suspendida de Cuarta';
      case ChordQuality.powerChord:
        return 'Acorde de Potencia';
    }
  }

  String get symbolSuffix {
    switch (this) {
      case ChordQuality.major:
        return '';
      case ChordQuality.minor:
        return 'm';
      case ChordQuality.diminished:
        return 'dim';
      case ChordQuality.augmented:
        return 'aug';
      case ChordQuality.dominant7:
        return '7';
      case ChordQuality.major7:
        return 'maj7';
      case ChordQuality.minor7:
        return 'm7';
      case ChordQuality.diminished7:
        return 'dim7';
      case ChordQuality.halfDiminished7:
        return 'm7b5';
      case ChordQuality.sus4:
        return 'sus4';
      case ChordQuality.sus2:
        return 'sus2';
      case ChordQuality.minorMajor7:
        return 'mMaj7';
      case ChordQuality.sixth:
        return '6';
      case ChordQuality.ninth:
        return '9';
      case ChordQuality.eleventh:
        return '11';
      case ChordQuality.thirteenth:
        return '13';
      case ChordQuality.add9:
        return 'add9';
      case ChordQuality.dominant7sus4:
        return '7sus4';
      case ChordQuality.powerChord:
        return '5';
    }
  }

  /// Intervalos en semitonos relativos a la nota fundamental.
  List<int> get intervalsInSemitones {
    switch (this) {
      case ChordQuality.major:
        return const [0, 4, 7];
      case ChordQuality.minor:
        return const [0, 3, 7];
      case ChordQuality.diminished:
        return const [0, 3, 6];
      case ChordQuality.augmented:
        return const [0, 4, 8];
      case ChordQuality.dominant7:
        return const [0, 4, 7, 10];
      case ChordQuality.major7:
        return const [0, 4, 7, 11];
      case ChordQuality.minor7:
        return const [0, 3, 7, 10];
      case ChordQuality.diminished7:
        return const [0, 3, 6, 9];
      case ChordQuality.halfDiminished7:
        return const [0, 3, 6, 10];
      case ChordQuality.sus4:
        return const [0, 5, 7];
      case ChordQuality.sus2:
        return const [0, 2, 7];
      case ChordQuality.minorMajor7:
        return const [0, 3, 7, 11];
      case ChordQuality.sixth:
        return const [0, 4, 7, 9];
      case ChordQuality.ninth:
        return const [0, 4, 7, 10, 14];
      case ChordQuality.eleventh:
        return const [0, 4, 7, 10, 14, 17];
      case ChordQuality.thirteenth:
        return const [0, 4, 7, 10, 14, 21];
      case ChordQuality.add9:
        return const [0, 4, 7, 14];
      case ChordQuality.dominant7sus4:
        return const [0, 5, 7, 10];
      case ChordQuality.powerChord:
        return const [0, 7];
    }
  }

  String get formulaLabel {
    switch (this) {
      case ChordQuality.major:
        return '1 - 3 - 5';
      case ChordQuality.minor:
        return '1 - b3 - 5';
      case ChordQuality.diminished:
        return '1 - b3 - b5';
      case ChordQuality.augmented:
        return '1 - 3 - #5';
      case ChordQuality.dominant7:
        return '1 - 3 - 5 - b7';
      case ChordQuality.major7:
        return '1 - 3 - 5 - 7';
      case ChordQuality.minor7:
        return '1 - b3 - 5 - b7';
      case ChordQuality.diminished7:
        return '1 - b3 - b5 - bb7';
      case ChordQuality.halfDiminished7:
        return '1 - b3 - b5 - b7';
      case ChordQuality.sus4:
        return '1 - 4 - 5';
      case ChordQuality.sus2:
        return '1 - 2 - 5';
      case ChordQuality.minorMajor7:
        return '1 - b3 - 5 - 7';
      case ChordQuality.sixth:
        return '1 - 3 - 5 - 6';
      case ChordQuality.ninth:
        return '1 - 3 - 5 - b7 - 9';
      case ChordQuality.eleventh:
        return '1 - 3 - 5 - b7 - 9 - 11';
      case ChordQuality.thirteenth:
        return '1 - 3 - 5 - b7 - 9 - 13';
      case ChordQuality.add9:
        return '1 - 3 - 5 - 9';
      case ChordQuality.dominant7sus4:
        return '1 - 4 - 5 - b7';
      case ChordQuality.powerChord:
        return '1 - 5';
    }
  }
}

/// Entidad inmutable que encapsula el resultado del análisis polifónico de un acorde.
class ChordEntity {
  static const List<String> chromaticNoteNames = [
    'Do',
    'Do#',
    'Re',
    'Re#',
    'Mi',
    'Fa',
    'Fa#',
    'Sol',
    'Sol#',
    'La',
    'La#',
    'Si',
  ];

  static const List<String> internationalNoteNames = [
    'C',
    'Db',
    'D',
    'Eb',
    'E',
    'F',
    'F#',
    'G',
    'Ab',
    'A',
    'Bb',
    'B',
  ];

  /// Índice cromático de la nota fundamental (0 = C / Do, ..., 11 = B / Si).
  final int rootNoteIndex;

  /// Especie o cualidad armónica del acorde.
  final ChordQuality quality;

  /// Nivel de confianza o certidumbre estadística de la clasificación (0.0 a 1.0).
  final double confidence;

  /// Vector de energía cromagrama normalizado de 12 clases (Pitch Class Profile).
  final List<double> chromaVector;

  /// Lista de notas constitutivas del acorde en notación silábica (ej. ['Do', 'Mi', 'Sol']).
  final List<String> notes;

  /// Índice cromático opcional de la nota de bajo (para inversiones, ej. C/E).
  final int? bassNoteIndex;

  const ChordEntity({
    required this.rootNoteIndex,
    required this.quality,
    required this.confidence,
    required this.chromaVector,
    required this.notes,
    this.bassNoteIndex,
  });

  /// Instancia nula representativa de ausencia de acorde o silencio acústico.
  static final ChordEntity none = ChordEntity(
    rootNoteIndex: -1,
    quality: ChordQuality.major,
    confidence: 0.0,
    chromaVector: List.filled(12, 0.0),
    notes: const [],
  );

  bool get isRecognized => rootNoteIndex >= 0 && confidence > 0.0;

  /// Nombre de la nota raíz en notación silábica en español (ej. 'Do', 'Fa#').
  String get rootNameSpanish => rootNoteIndex >= 0 && rootNoteIndex < 12
      ? chromaticNoteNames[rootNoteIndex]
      : '--';

  /// Nombre de la nota raíz en cifrado internacional (ej. 'C', 'F#').
  String get rootNameInternational => rootNoteIndex >= 0 && rootNoteIndex < 12
      ? internationalNoteNames[rootNoteIndex]
      : '--';

  /// Símbolo internacional abreviado del acorde (ej. 'C', 'Am', 'G7', 'C/E').
  String get symbol {
    if (rootNoteIndex < 0) return '--';
    final baseSymbol = '$rootNameInternational${quality.symbolSuffix}';
    if (bassNoteIndex != null &&
        bassNoteIndex! >= 0 &&
        bassNoteIndex! < 12 &&
        bassNoteIndex != rootNoteIndex) {
      final bassName = internationalNoteNames[bassNoteIndex!];
      return '$baseSymbol/$bassName';
    }
    return baseSymbol;
  }

  /// Nombre descriptivo completo en español (ej. 'Do Mayor', 'La Menor 7', 'Do Mayor / Mi').
  String get displayName {
    if (rootNoteIndex < 0) return 'Sin acorde detectado';
    final baseName = '$rootNameSpanish ${quality.nameSpanish}';
    if (bassNoteIndex != null &&
        bassNoteIndex! >= 0 &&
        bassNoteIndex! < 12 &&
        bassNoteIndex != rootNoteIndex) {
      final bassNameSpanish = chromaticNoteNames[bassNoteIndex!];
      return '$baseName / $bassNameSpanish';
    }
    return baseName;
  }

  /// Fórmula interválica teórica (ej. '1 - 3 - 5').
  String get formula => rootNoteIndex >= 0 ? quality.formulaLabel : '--';

  Map<String, dynamic> toJson() {
    return {
      'rootNoteIndex': rootNoteIndex,
      'quality': quality.name,
      'confidence': confidence,
      'chromaVector': List<double>.from(chromaVector),
      'notes': List<String>.from(notes),
      'isRecognized': isRecognized,
      'symbol': symbol,
      'displayName': displayName,
      'formula': formula,
    };
  }

  factory ChordEntity.fromJson(Map<String, dynamic> json) {
    final qualityName = json['quality'] as String? ?? ChordQuality.major.name;
    final parsedQuality = ChordQuality.values.firstWhere(
      (q) => q.name == qualityName,
      orElse: () => ChordQuality.major,
    );

    final rawChroma =
        (json['chromaVector'] as List<dynamic>?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
        List<double>.filled(12, 0.0);

    final rawNotes =
        (json['notes'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        const <String>[];

    return ChordEntity(
      rootNoteIndex: (json['rootNoteIndex'] as num?)?.toInt() ?? -1,
      quality: parsedQuality,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      chromaVector: rawChroma.length == 12
          ? rawChroma
          : List<double>.filled(12, 0.0),
      notes: rawNotes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChordEntity &&
          runtimeType == other.runtimeType &&
          rootNoteIndex == other.rootNoteIndex &&
          quality == other.quality;

  @override
  int get hashCode => rootNoteIndex.hashCode ^ quality.hashCode;

  @override
  String toString() =>
      'ChordEntity($symbol, ${(confidence * 100).toStringAsFixed(1)}%)';
}
