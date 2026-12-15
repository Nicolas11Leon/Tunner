import 'practice_motivation.dart';

abstract interface class IPracticeMotivationStore {
  PracticeMotivationLedger get ledger;
  String? get error;
  Future<void> load(Iterable<DateTime> seeds);
  Future<void> record(DateTime date, Iterable<DateTime> seeds);
  Future<void> setGoal(int goal, Iterable<DateTime> seeds);
  Future<void> replace(PracticeMotivationLedger value);
}

/// Almacenamiento de sesión para composiciones sin sistema de archivos.
class MemoryPracticeMotivationStore implements IPracticeMotivationStore {
  @override
  PracticeMotivationLedger ledger = PracticeMotivationLedger();
  @override
  String? get error => null;
  bool _loaded = false;
  @override
  Future<void> load(Iterable<DateTime> seeds) async {
    if (_loaded) return;
    _loaded = true;
    for (final seed in seeds) {
      ledger = ledger.withSession(seed);
    }
  }

  @override
  Future<void> record(DateTime date, Iterable<DateTime> seeds) async {
    await load(seeds);
    ledger = ledger.withSession(date);
  }

  @override
  Future<void> replace(PracticeMotivationLedger value) async {
    _loaded = true;
    ledger = value;
  }

  @override
  Future<void> setGoal(int goal, Iterable<DateTime> seeds) async {
    await load(seeds);
    ledger = ledger.withGoal(goal);
  }
}
