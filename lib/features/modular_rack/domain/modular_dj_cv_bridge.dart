/// Pure domain bridge mapping Modular Rack Control Voltage (CV) outputs
/// to DJ Console Deck A / Deck B filter and FX parameters.
enum DjCvTargetDeck { deckA, deckB }

enum DjCvTargetParam { filterCutoff, filterResonance, fxWetDry, beatFxDepth }

class ModularDjCvRoute {
  const ModularDjCvRoute({
    required this.sourceModuleId,
    required this.sourcePortId,
    required this.targetDeck,
    required this.targetParam,
    this.amount = 1.0,
    this.baseValue = 0.5,
  });

  final String sourceModuleId;
  final String sourcePortId;
  final DjCvTargetDeck targetDeck;
  final DjCvTargetParam targetParam;

  /// Attenuverter depth in [-1.0, 1.0].
  final double amount;

  /// Normalized resting parameter value in [0.0, 1.0].
  final double baseValue;

  double computeModulatedValue(double bipolarCv) {
    final safeCv = bipolarCv.isFinite ? bipolarCv.clamp(-1.0, 1.0) : 0.0;
    final safeAmount = amount.isFinite ? amount.clamp(-1.0, 1.0) : 0.0;
    final safeBase = baseValue.isFinite ? baseValue.clamp(0.0, 1.0) : 0.5;
    return (safeBase + safeCv * safeAmount * 0.5).clamp(0.0, 1.0);
  }
}

class ModularDjCvBridge {
  final List<ModularDjCvRoute> _routes = <ModularDjCvRoute>[];

  List<ModularDjCvRoute> get routes =>
      List<ModularDjCvRoute>.unmodifiable(_routes);

  void addRoute(ModularDjCvRoute route) {
    _routes.removeWhere(
      (r) =>
          r.sourceModuleId == route.sourceModuleId &&
          r.sourcePortId == route.sourcePortId &&
          r.targetDeck == route.targetDeck &&
          r.targetParam == route.targetParam,
    );
    _routes.add(route);
  }

  void removeRoutesForModule(String moduleId) {
    _routes.removeWhere((r) => r.sourceModuleId == moduleId);
  }

  /// Evaluates all routes for a given CV sample map keyed by `moduleId:portId`.
  Map<(DjCvTargetDeck, DjCvTargetParam), double> evaluate(
    Map<String, double> cvValues,
  ) {
    final out = <(DjCvTargetDeck, DjCvTargetParam), double>{};
    for (final route in _routes) {
      final key = '${route.sourceModuleId}:${route.sourcePortId}';
      final cv = cvValues[key] ?? 0.0;
      out[(route.targetDeck, route.targetParam)] = route.computeModulatedValue(
        cv,
      );
    }
    return out;
  }
}
