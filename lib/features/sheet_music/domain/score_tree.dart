import '../../../core/domain/theory/theory.dart' as theory;

/// Métrica de compás musical (e.g. 4/4, 3/4, 2/4, 6/8, 3+2+2/8).
/// Modelo de dominio inmutable para la representación jerárquica de partituras.
class TimeSignature {
  final int
  numerator; // Número de pulsos por compás (e.g. 3, 4, 6, 7 en 3+2+2/8)
  final int
  denominator; // Unidad de figura del pulso (e.g. 4 para negra, 8 para corchea)
  final List<int>?
  additiveGroups; // Grupos aditivos opcionales (e.g. [3, 2, 2] para 3+2+2/8)

  const TimeSignature(this.numerator, this.denominator, {this.additiveGroups});

  factory TimeSignature.parse(String raw) {
    final parsed = theory.TimeSignature.parse(raw);
    return TimeSignature.fromTheory(parsed);
  }

  factory TimeSignature.fromTheory(theory.TimeSignature ts) {
    return TimeSignature(
      ts.numerator,
      ts.denominator,
      additiveGroups: ts.isAdditive ? ts.numeratorGroups : null,
    );
  }

  static const TimeSignature commonTime44 = TimeSignature(4, 4);
  static const TimeSignature waltzTime34 = TimeSignature(3, 4);
  static const TimeSignature marchTime24 = TimeSignature(2, 4);
  static const TimeSignature compoundTime68 = TimeSignature(6, 8);
  static const TimeSignature compoundTime98 = TimeSignature(9, 8);
  static const TimeSignature compoundTime128 = TimeSignature(12, 8);
  static const TimeSignature complexTime54 = TimeSignature(5, 4);

  static const List<TimeSignature> standardSignatures = [
    commonTime44,
    waltzTime34,
    marchTime24,
    compoundTime68,
    compoundTime98,
    compoundTime128,
    complexTime54,
  ];

  /// Convierte esta signatura al tipo canonico [theory.TimeSignature] en PPQ 960.
  theory.TimeSignature toTheory() {
    final groups = additiveGroups;
    if (groups != null && groups.length > 1) {
      return theory.TimeSignature.additive(groups, denominator);
    }
    return theory.TimeSignature.validated(numerator, denominator);
  }

  /// Cantidad total de sub-ticks en la rejilla legacy de semicorcheas (`1/16`, 4 ticks por negra).
  /// Formula sin truncamiento de `16 ~/ denominator`: `(numerator * 16) ~/ denominator`
  /// (corrige el colapso `4/32 -> 0` de `numerator * (16 ~/ denominator)`).
  int get totalTicks => denominator > 0 ? (numerator * 16) ~/ denominator : 0;

  /// Cantidad total de ticks en la rejilla canonica [theory.ppq] = 960.
  int get totalTicks960 => toTheory().totalTicks;

  /// Cantidad total de ticks para una resolucion [ticksPerQuarter] arbitraria.
  int totalTicksForPpq(int ticksPerQuarter) {
    if (denominator <= 0 || ticksPerQuarter <= 0) return 0;
    if (ticksPerQuarter == theory.ppq) return totalTicks960;
    return (numerator * 4 * ticksPerQuarter) ~/ denominator;
  }

  @override
  String toString() {
    final groups = additiveGroups;
    if (groups != null && groups.length > 1) {
      return '${groups.join('+')}/$denominator';
    }
    return '$numerator/$denominator';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TimeSignature || runtimeType != other.runtimeType) {
      return false;
    }
    if (numerator != other.numerator || denominator != other.denominator) {
      return false;
    }
    final a = additiveGroups;
    final b = other.additiveGroups;
    if (a == null && b == null) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    numerator,
    denominator,
    additiveGroups == null ? null : Object.hashAll(additiveGroups!),
  );
}

/// Figura musical o silencio dentro de un compás jerárquico.
class HierarchicalNote {
  final int
  startTick; // Sub-tick de inicio dentro del compás (de 0 a totalTicks - 1)
  final int
  durationTicks; // Duración en sub-ticks de resolución base (semicorcheas)
  final String
  noteName; // Nombre de la nota con octava (ej: "Do4", "Mi4", "Sol#5"). Vacío si es silencio.
  final bool isRest; // True si representa un silencio musical
  final bool
  isTied; // True si la nota está ligada prolongando su duración acústica
  final bool
  tieStop; // True si la nota cierra una ligadura proveniente de la nota previa
  final int
  voice; // Número de voz polifónica (1 = voz principal, 2+ = voces independientes)
  final int
  staff; // Número de pentagrama (1 = superior/Sol, 2 = inferior/Fa en Grand Staff)
  final int? velocity; // Velocidad MIDI explicita [1..127], opcional
  final String?
  dynamicMarking; // Marcacion dinamica expresiva (pp..ff), opcional
  final String? articulation; // Articulacion opcional (staccato, accent, etc.)
  final String? lyric; // Silaba o letra opcional asociada a la nota

  const HierarchicalNote({
    required this.startTick,
    required this.durationTicks,
    required this.noteName,
    this.isRest = false,
    this.isTied = false,
    this.tieStop = false,
    this.voice = 1,
    this.staff = 1,
    this.velocity,
    this.dynamicMarking,
    this.articulation,
    this.lyric,
  });

  /// Alias semantico de [isTied] indicando inicio o continuacion de ligadura.
  bool get tieStart => isTied;

  /// Alias semantico de [isTied] / [tieStart] indicando ligadura hacia la siguiente nota.
  bool get isTiedToNext => isTied;

  /// Alias semantico de [tieStop] indicando que la nota continúa una ligadura previa.
  bool get tiedFromPrevious => tieStop;

  /// Crea una nota afinada regular
  factory HierarchicalNote.note({
    required int startTick,
    required int durationTicks,
    required String noteName,
    bool isTied = false,
    bool? tieStart,
    bool tieStop = false,
    int voice = 1,
    int staff = 1,
    int? velocity,
    String? dynamicMarking,
    String? articulation,
    String? lyric,
  }) {
    return HierarchicalNote(
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: noteName,
      isRest: false,
      isTied: tieStart ?? isTied,
      tieStop: tieStop,
      voice: voice,
      staff: staff,
      velocity: velocity,
      dynamicMarking: dynamicMarking,
      articulation: articulation,
      lyric: lyric,
    );
  }

  /// Crea un silencio musical
  factory HierarchicalNote.rest({
    required int startTick,
    required int durationTicks,
    int voice = 1,
    int staff = 1,
  }) {
    return HierarchicalNote(
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: '',
      isRest: true,
      isTied: false,
      voice: voice,
      staff: staff,
    );
  }

  int get endTick => startTick + durationTicks;

  /// True si la duración corresponde a una figura con puntillo o doble puntillo
  /// (legacy 1/16: 24, 12, 6, 3; PPQ 960: 2880, 1440, 720, 360, 180, 90, 1680, 840, 420, 210).
  bool get isDotted =>
      durationTicks == 24 ||
      durationTicks == 12 ||
      durationTicks == 6 ||
      durationTicks == 3 ||
      durationTicks == 2880 ||
      durationTicks == 1440 ||
      durationTicks == 720 ||
      durationTicks == 360 ||
      durationTicks == 180 ||
      durationTicks == 90 ||
      durationTicks == 1680 ||
      durationTicks == 840 ||
      durationTicks == 420 ||
      durationTicks == 210;

  HierarchicalNote copyWith({
    int? startTick,
    int? durationTicks,
    String? noteName,
    bool? isRest,
    bool? isTied,
    bool? tieStart,
    bool? tieStop,
    int? voice,
    int? staff,
    int? velocity,
    String? dynamicMarking,
    String? articulation,
    String? lyric,
  }) {
    return HierarchicalNote(
      startTick: startTick ?? this.startTick,
      durationTicks: durationTicks ?? this.durationTicks,
      noteName: noteName ?? this.noteName,
      isRest: isRest ?? this.isRest,
      isTied: tieStart ?? isTied ?? this.isTied,
      tieStop: tieStop ?? this.tieStop,
      voice: voice ?? this.voice,
      staff: staff ?? this.staff,
      velocity: velocity ?? this.velocity,
      dynamicMarking: dynamicMarking ?? this.dynamicMarking,
      articulation: articulation ?? this.articulation,
      lyric: lyric ?? this.lyric,
    );
  }

  Map<String, dynamic> toMap() => {
    'startTick': startTick,
    'durationTicks': durationTicks,
    'noteName': noteName,
    'isRest': isRest,
    'isTied': isTied,
    if (tieStop) 'tieStop': tieStop,
    'voice': voice,
    'staff': staff,
    if (velocity != null) 'velocity': velocity,
    if (dynamicMarking != null) 'dynamicMarking': dynamicMarking,
    if (articulation != null) 'articulation': articulation,
    if (lyric != null) 'lyric': lyric,
  };

  factory HierarchicalNote.fromMap(Map<String, dynamic> map) {
    return HierarchicalNote(
      startTick: (map['startTick'] as num?)?.toInt() ?? 0,
      durationTicks: (map['durationTicks'] as num?)?.toInt() ?? 4,
      noteName: map['noteName'] as String? ?? '',
      isRest: map['isRest'] as bool? ?? false,
      isTied: (map['tieStart'] as bool?) ?? (map['isTied'] as bool?) ?? false,
      tieStop: map['tieStop'] as bool? ?? false,
      voice: (map['voice'] as num?)?.toInt() ?? 1,
      staff: (map['staff'] as num?)?.toInt() ?? 1,
      velocity: (map['velocity'] as num?)?.toInt(),
      dynamicMarking:
          (map['dynamicMarking'] as String?) ?? (map['dynamic'] as String?),
      articulation: map['articulation'] as String?,
      lyric: map['lyric'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HierarchicalNote &&
          runtimeType == other.runtimeType &&
          startTick == other.startTick &&
          durationTicks == other.durationTicks &&
          noteName == other.noteName &&
          isRest == other.isRest &&
          isTied == other.isTied &&
          tieStop == other.tieStop &&
          voice == other.voice &&
          staff == other.staff &&
          velocity == other.velocity &&
          dynamicMarking == other.dynamicMarking &&
          articulation == other.articulation &&
          lyric == other.lyric;

  @override
  int get hashCode => Object.hash(
    startTick,
    durationTicks,
    noteName,
    isRest,
    isTied,
    tieStop,
    voice,
    staff,
    velocity,
    dynamicMarking,
    articulation,
    lyric,
  );
}

/// Compás individual dentro de la obra musical.
class MeasureEntity {
  final int index; // Índice correlativo (0, 1, 2...)
  final TimeSignature timeSignature;
  final List<HierarchicalNote> notes;
  final int keySignatureFifths; // Armadura de clave (-7 a +7)
  final theory.KeyMode keyMode; // Modo de tonalidad (major, minor, etc.)
  final theory.ClefType clef; // Clave asignada al compas
  final int
  ticksPerQuarter; // Resolucion del compas (4 en v1 legacy, 960 en v2 PPQ 960)

  const MeasureEntity({
    required this.index,
    required this.timeSignature,
    required this.notes,
    this.keySignatureFifths = 0,
    this.keyMode = theory.KeyMode.major,
    this.clef = theory.ClefType.treble,
    this.ticksPerQuarter = theory.legacyTicksPerQuarter,
  });

  /// Total de ticks esperados para este compas segun su [ticksPerQuarter].
  int get expectedTotalTicks => timeSignature.totalTicksForPpq(ticksPerQuarter);

  /// Verifica si la suma de duraciones coincide exactamente con la métrica del compás.
  /// Soporta tanto melodías monofónicas como acordes polifónicos con notas simultáneas.
  bool get isValidMeasure {
    final targetTicks = expectedTotalTicks;
    if (targetTicks <= 0) return false;
    final Set<int> occupiedTicks = {};
    for (final note in notes) {
      if (note.startTick < 0 || note.endTick > targetTicks) {
        return false;
      }
      for (int t = note.startTick; t < note.endTick; t++) {
        occupiedTicks.add(t);
      }
    }
    return occupiedTicks.length == targetTicks;
  }

  MeasureEntity copyWith({
    int? index,
    TimeSignature? timeSignature,
    List<HierarchicalNote>? notes,
    int? keySignatureFifths,
    theory.KeyMode? keyMode,
    theory.ClefType? clef,
    int? ticksPerQuarter,
  }) {
    return MeasureEntity(
      index: index ?? this.index,
      timeSignature: timeSignature ?? this.timeSignature,
      notes: notes ?? this.notes,
      keySignatureFifths: keySignatureFifths ?? this.keySignatureFifths,
      keyMode: keyMode ?? this.keyMode,
      clef: clef ?? this.clef,
      ticksPerQuarter: ticksPerQuarter ?? this.ticksPerQuarter,
    );
  }

  Map<String, dynamic> toMap() => {
    'index': index,
    'timeSignature': timeSignature.toString(),
    'notes': notes.map((n) => n.toMap()).toList(),
    'keySignatureFifths': keySignatureFifths,
    if (keyMode != theory.KeyMode.major) 'keyMode': keyMode.name,
    if (clef != theory.ClefType.treble) 'clef': clef.name,
    'ticksPerQuarter': ticksPerQuarter,
  };

  factory MeasureEntity.fromMap(
    Map<String, dynamic> map, {
    int defaultTicksPerQuarter = theory.legacyTicksPerQuarter,
  }) {
    final rawNotes = map['notes'] as List<dynamic>? ?? [];
    final sigStr = map['timeSignature'] as String? ?? '4/4';
    TimeSignature sig;
    try {
      sig = TimeSignature.parse(sigStr);
    } catch (_) {
      final parts = sigStr.split('/');
      sig = TimeSignature(
        int.tryParse(parts[0]) ?? 4,
        parts.length > 1 ? (int.tryParse(parts[1]) ?? 4) : 4,
      );
    }
    final rawMode = map['keyMode'] as String?;
    final keyMode = rawMode == null
        ? theory.KeyMode.major
        : theory.KeyMode.values.firstWhere(
            (m) => m.name == rawMode,
            orElse: () => theory.KeyMode.major,
          );
    final rawClef = map['clef'] as String?;
    final parsedClef = rawClef == null
        ? theory.ClefType.treble
        : theory.ClefType.values.firstWhere(
            (c) => c.name == rawClef,
            orElse: () => theory.ClefType.treble,
          );
    return MeasureEntity(
      index: (map['index'] as num?)?.toInt() ?? 0,
      timeSignature: sig,
      notes: rawNotes
          .map((n) => HierarchicalNote.fromMap(n as Map<String, dynamic>))
          .toList(),
      keySignatureFifths: (map['keySignatureFifths'] as num?)?.toInt() ?? 0,
      keyMode: keyMode,
      clef: parsedClef,
      ticksPerQuarter:
          (map['ticksPerQuarter'] as num?)?.toInt() ?? defaultTicksPerQuarter,
    );
  }
}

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

  const HierarchicalScore({
    required this.title,
    this.baseBpm = 75,
    required this.measures,
    this.staffCount = 1,
    this.schemaVersion = legacySchemaVersion,
    this.ticksPerQuarter = theory.legacyTicksPerQuarter,
    this.tempoMap,
    this.keyMap,
    this.anacrusis,
    this.chordTrack,
  });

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
