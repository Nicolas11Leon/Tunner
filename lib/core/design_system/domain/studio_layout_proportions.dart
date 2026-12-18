import 'dart:convert';

/// Saveable panel proportion preset for Explorer, Inspector, and Master Console.
class StudioLayoutProportions {
  const StudioLayoutProportions({
    required this.explorerFraction,
    required this.inspectorFraction,
    required this.masterConsoleFraction,
  });

  final double explorerFraction;
  final double inspectorFraction;
  final double masterConsoleFraction;

  static const StudioLayoutProportions balanced = StudioLayoutProportions(
    explorerFraction: 0.22,
    inspectorFraction: 0.22,
    masterConsoleFraction: 0.24,
  );

  StudioLayoutProportions clamped() {
    final exp = explorerFraction.clamp(0.12, 0.40);
    final insp = inspectorFraction.clamp(0.12, 0.40);
    final master = masterConsoleFraction.clamp(0.14, 0.45);
    return StudioLayoutProportions(
      explorerFraction: exp,
      inspectorFraction: insp,
      masterConsoleFraction: master,
    );
  }

  double get centerCanvasFraction =>
      (1.0 - explorerFraction - inspectorFraction).clamp(0.20, 0.80);

  String toJsonString() => jsonEncode({
    'explorer': explorerFraction,
    'inspector': inspectorFraction,
    'master': masterConsoleFraction,
  });

  factory StudioLayoutProportions.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return StudioLayoutProportions(
      explorerFraction: (map['explorer'] as num).toDouble(),
      inspectorFraction: (map['inspector'] as num).toDouble(),
      masterConsoleFraction: (map['master'] as num).toDouble(),
    ).clamped();
  }
}
