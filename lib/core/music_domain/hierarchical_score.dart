part of 'score_tree.dart';

/// Obra musical o estudio pedagógico completo.
class HierarchicalScore {
  static const int legacySchemaVersion = 1;
  static const int currentSchemaVersion = 2;

  final String title;
  final int baseBpm;
  final List<MeasureEntity> measures;
  final int
  staffCount; // Número de pentagramas (1 = estándar, 2 = Grand Staff de piano)
  final int
  schemaVersion; // 1 = rejilla legacy 1/16, 2 = rejilla canonica PPQ 960
  final int ticksPerQuarter; // 4 en v1, 960 en v2
  final theory.TempoMap? tempoMap;
  final theory.KeyMap? keyMap;
  final theory.Anacrusis? anacrusis;
  final theory.ChordTrack? chordTrack;

  HierarchicalScore({
    required this.title,
    this.baseBpm = 75,
    required List<MeasureEntity> measures,
    this.staffCount = 1,
    this.schemaVersion = legacySchemaVersion,
    this.ticksPerQuarter = theory.legacyTicksPerQuarter,
    this.tempoMap,
    this.keyMap,
    this.anacrusis,
    this.chordTrack,
  }) : measures = List.unmodifiable(measures);

  int get totalMeasures => measures.length;

  /// Clave primaria declarada en el primer compas de la partitura.
  theory.ClefType get primaryClef =>
      measures.isNotEmpty ? measures.first.clef : theory.ClefType.treble;

  /// Armadura primaria declarada en el primer compas de la partitura (`-7..+7`).
  int get primaryKeySignatureFifths =>
      measures.isNotEmpty ? measures.first.keySignatureFifths : 0;

  /// Factor multiplicativo para proyectar los ticks de esta partitura a PPQ 960.
  int get tickToPpq960Scale =>
      ticksPerQuarter == theory.ppq ? 1 : (theory.ppq ~/ ticksPerQuarter);

  /// [theory.TempoMap] efectivo de la partitura (usa [tempoMap] si existe o constante [baseBpm]).
  theory.TempoMap get effectiveTempoMap =>
      tempoMap ??
      theory.TempoMap.constant(baseBpm > 0 ? baseBpm.toDouble() : 120.0);

  bool get isValidScore =>
      measures.isNotEmpty && measures.every((m) => m.isValidMeasure);

  HierarchicalScore copyWith({
    String? title,
    int? baseBpm,
    List<MeasureEntity>? measures,
    int? staffCount,
    int? schemaVersion,
    int? ticksPerQuarter,
    theory.TempoMap? tempoMap,
    theory.KeyMap? keyMap,
    theory.Anacrusis? anacrusis,
    theory.ChordTrack? chordTrack,
  }) {
    return HierarchicalScore(
      title: title ?? this.title,
      baseBpm: baseBpm ?? this.baseBpm,
      measures: measures ?? this.measures,
      staffCount: staffCount ?? this.staffCount,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      ticksPerQuarter: ticksPerQuarter ?? this.ticksPerQuarter,
      tempoMap: tempoMap ?? this.tempoMap,
      keyMap: keyMap ?? this.keyMap,
      anacrusis: anacrusis ?? this.anacrusis,
      chordTrack: chordTrack ?? this.chordTrack,
    );
  }

  Map<String, dynamic> toMap() => {
    'schemaVersion': schemaVersion,
    'ticksPerQuarter': ticksPerQuarter,
    'title': title,
    'baseBpm': baseBpm,
    'measures': measures.map((m) => m.toMap()).toList(),
    'staffCount': staffCount,
    if (tempoMap != null) 'tempoMap': tempoMap!.toJson(),
    if (keyMap != null) 'keyMap': keyMap!.toJson(),
    if (anacrusis != null) 'anacrusis': anacrusis!.toJson(),
    if (chordTrack != null) 'chordTrack': chordTrack!.toJson(),
  };

  factory HierarchicalScore.fromMap(Map<String, dynamic> map) {
    final schemaVersion =
        (map['schemaVersion'] as num?)?.toInt() ?? legacySchemaVersion;
    final defaultTpq = schemaVersion >= currentSchemaVersion
        ? theory.ppq
        : theory.legacyTicksPerQuarter;
    final ticksPerQuarter =
        (map['ticksPerQuarter'] as num?)?.toInt() ?? defaultTpq;
    final rawMeasures = map['measures'] as List<dynamic>? ?? [];
    final rawStaffCount = (map['staffCount'] as num?)?.toInt() ?? 1;
    final rawTempoMap = map['tempoMap'];
    final rawKeyMap = map['keyMap'];
    final rawAnacrusis = map['anacrusis'];
    final rawChordTrack = map['chordTrack'];

    return HierarchicalScore(
      title: map['title'] as String? ?? '',
      baseBpm: (map['baseBpm'] as num?)?.toInt() ?? 120,
      measures: rawMeasures
          .map(
            (m) => MeasureEntity.fromMap(
              m as Map<String, dynamic>,
              defaultTicksPerQuarter: ticksPerQuarter,
            ),
          )
          .toList(),
      staffCount: rawStaffCount < 1 ? 1 : rawStaffCount,
      schemaVersion: schemaVersion,
      ticksPerQuarter: ticksPerQuarter,
      tempoMap: rawTempoMap is Map<String, dynamic>
          ? theory.TempoMap.fromJson(rawTempoMap)
          : null,
      keyMap: rawKeyMap is Map<String, dynamic>
          ? theory.KeyMap.fromJson(rawKeyMap)
          : null,
      anacrusis: rawAnacrusis is Map<String, dynamic>
          ? theory.Anacrusis.fromJson(rawAnacrusis)
          : null,
      chordTrack: rawChordTrack is Map<String, dynamic>
          ? theory.ChordTrack.fromJson(rawChordTrack)
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! HierarchicalScore) return false;
    if (title != other.title ||
        baseBpm != other.baseBpm ||
        staffCount != other.staffCount ||
        schemaVersion != other.schemaVersion ||
        ticksPerQuarter != other.ticksPerQuarter ||
        measures.length != other.measures.length) {
      return false;
    }
    for (int i = 0; i < measures.length; i++) {
      if (measures[i] != other.measures[i]) return false;
    }
    final aChords = chordTrack?.entries;
    final bChords = other.chordTrack?.entries;
    if ((aChords == null) != (bChords == null)) return false;
    if (aChords != null && bChords != null) {
      if (aChords.length != bChords.length) return false;
      for (final entry in aChords.entries) {
        if (bChords[entry.key]?.rawSymbol != entry.value.rawSymbol) {
          return false;
        }
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    title,
    baseBpm,
    staffCount,
    schemaVersion,
    ticksPerQuarter,
    Object.hashAll(measures),
  );

  /// Genera estudios pedagógicos canónicos para validación y práctica interactiva.
  static List<HierarchicalScore> getCanonicalStudies() {
    return [
      HierarchicalScore(
        title: "Estudio Multi-Compás 4/4 (2 Compases)",
        baseBpm: 75,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: TimeSignature.commonTime44,
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 4,
                noteName: "Do4",
              ), // Negra
              HierarchicalNote.rest(
                startTick: 4,
                durationTicks: 4,
              ), // Silencio negra
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 2,
                noteName: "Re4",
              ), // Corchea
              HierarchicalNote.note(
                startTick: 10,
                durationTicks: 2,
                noteName: "Mi4",
              ), // Corchea
              HierarchicalNote.note(
                startTick: 12,
                durationTicks: 1,
                noteName: "Fa4",
              ), // Semicorcheas
              HierarchicalNote.note(
                startTick: 13,
                durationTicks: 1,
                noteName: "Sol4",
              ),
              HierarchicalNote.note(
                startTick: 14,
                durationTicks: 1,
                noteName: "La4",
              ),
              HierarchicalNote.note(
                startTick: 15,
                durationTicks: 1,
                noteName: "Si4",
              ),
            ],
          ),
          MeasureEntity(
            index: 1,
            timeSignature: TimeSignature.commonTime44,
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 8,
                noteName: "Do5",
              ), // Blanca
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 4,
                noteName: "Sol4",
              ), // Negra
              HierarchicalNote.note(
                startTick: 12,
                durationTicks: 4,
                noteName: "Do4",
              ), // Negra resolutiva
            ],
          ),
        ],
      ),
      HierarchicalScore(
        title: "Estudio en 3/4 (Vals Clásico)",
        baseBpm: 90,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: TimeSignature.waltzTime34,
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 4,
                noteName: "Sol4",
              ), // Negra
              HierarchicalNote.note(
                startTick: 4,
                durationTicks: 4,
                noteName: "Mi4",
              ), // Negra
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 4,
                noteName: "Do4",
              ), // Negra
            ],
          ),
          MeasureEntity(
            index: 1,
            timeSignature: TimeSignature.waltzTime34,
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 4,
                noteName: "Re4",
              ), // Negra
              HierarchicalNote.note(
                startTick: 4,
                durationTicks: 4,
                noteName: "Fa4",
              ), // Negra
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 4,
                noteName: "Mi4",
              ), // Negra
            ],
          ),
        ],
      ),
      HierarchicalScore(
        title: "Estudio en 6/8 (Compás Compuesto)",
        baseBpm: 60,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: TimeSignature.compoundTime68,
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 6,
                noteName: "La4",
              ), // Negra con puntillo (6 semicorcheas)
              HierarchicalNote.note(
                startTick: 6,
                durationTicks: 2,
                noteName: "Sol4",
              ), // Corchea (2 semicorcheas)
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 2,
                noteName: "Fa#4",
              ), // Corchea
              HierarchicalNote.note(
                startTick: 10,
                durationTicks: 2,
                noteName: "Mi4",
              ), // Corchea
            ],
          ),
          MeasureEntity(
            index: 1,
            timeSignature: TimeSignature.compoundTime68,
            notes: [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 6,
                noteName: "Re4",
              ), // Negra con puntillo
              HierarchicalNote.rest(
                startTick: 6,
                durationTicks: 6,
              ), // Silencio de negra con puntillo
            ],
          ),
        ],
      ),
    ];
  }
}
