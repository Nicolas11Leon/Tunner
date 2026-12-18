class VaultSampleMeta {
  const VaultSampleMeta({
    required this.id,
    required this.title,
    required this.bpm,
    required this.camelotKey,
    required this.instrument,
  });

  final String id;
  final String title;
  final double bpm;
  final String camelotKey;
  final String instrument;
}

class VaultSmartCollectionRule {
  const VaultSmartCollectionRule({
    required this.name,
    this.minBpm,
    this.maxBpm,
    this.camelotKeys = const <String>{},
    this.instruments = const <String>{},
  });

  final String name;
  final double? minBpm;
  final double? maxBpm;
  final Set<String> camelotKeys;
  final Set<String> instruments;

  bool matches(VaultSampleMeta sample) {
    if (minBpm != null && sample.bpm < minBpm!) return false;
    if (maxBpm != null && sample.bpm > maxBpm!) return false;
    if (camelotKeys.isNotEmpty &&
        !camelotKeys.contains(sample.camelotKey.toUpperCase())) {
      return false;
    }
    if (instruments.isNotEmpty &&
        !instruments.contains(sample.instrument.toLowerCase())) {
      return false;
    }
    return true;
  }
}

class VaultSmartCollectionFilter {
  const VaultSmartCollectionFilter._();

  static List<VaultSampleMeta> apply(
    List<VaultSampleMeta> library,
    VaultSmartCollectionRule rule,
  ) {
    return library.where(rule.matches).toList(growable: false);
  }
}
