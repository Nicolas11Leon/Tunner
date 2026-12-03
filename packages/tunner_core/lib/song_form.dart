enum NavigationCommand { none, dalSegno, daCapo, coda, fine, toCoda }

class VoltaRule {
  final List<int> voltaNumbers;
  final int startMeasure;
  final int endMeasure;

  const VoltaRule({
    required this.voltaNumbers,
    required this.startMeasure,
    required this.endMeasure,
  });

  Map<String, dynamic> toJson() => {
    'voltaNumbers': voltaNumbers,
    'startMeasure': startMeasure,
    'endMeasure': endMeasure,
  };

  factory VoltaRule.fromJson(Map<String, dynamic> json) {
    return VoltaRule(
      voltaNumbers:
          (json['voltaNumbers'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          [],
      startMeasure: (json['startMeasure'] as num?)?.toInt() ?? 1,
      endMeasure: (json['endMeasure'] as num?)?.toInt() ?? 1,
    );
  }
}

class Section {
  final String name;
  final int startMeasure;
  final int endMeasure;
  final int repetitionCount;
  final List<VoltaRule> voltas;

  const Section({
    required this.name,
    required this.startMeasure,
    required this.endMeasure,
    this.repetitionCount = 1,
    this.voltas = const [],
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'startMeasure': startMeasure,
    'endMeasure': endMeasure,
    'repetitionCount': repetitionCount,
    'voltas': voltas.map((v) => v.toJson()).toList(),
  };

  factory Section.fromJson(Map<String, dynamic> json) {
    return Section(
      name: json['name'] as String? ?? '',
      startMeasure: (json['startMeasure'] as num?)?.toInt() ?? 1,
      endMeasure: (json['endMeasure'] as num?)?.toInt() ?? 1,
      repetitionCount: (json['repetitionCount'] as num?)?.toInt() ?? 1,
      voltas:
          (json['voltas'] as List<dynamic>?)
              ?.map((v) => VoltaRule.fromJson(v as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class SongForm {
  final List<Section> sections;
  final NavigationCommand navigationCommand;

  const SongForm({
    required this.sections,
    this.navigationCommand = NavigationCommand.none,
  });

  Map<String, dynamic> toJson() => {
    'sections': sections.map((s) => s.toJson()).toList(),
    'navigationCommand': navigationCommand.name,
  };

  factory SongForm.fromJson(Map<String, dynamic> json) {
    return SongForm(
      sections:
          (json['sections'] as List<dynamic>?)
              ?.map((s) => Section.fromJson(s as Map<String, dynamic>))
              .toList() ??
          [],
      navigationCommand: NavigationCommand.values.firstWhere(
        (e) => e.name == json['navigationCommand'],
        orElse: () => NavigationCommand.none,
      ),
    );
  }
}
