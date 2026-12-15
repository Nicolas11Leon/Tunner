/// Estado local de la guía de configuración inicial.
abstract class AudioOnboardingStore {
  Future<bool> isCompleted();
  Future<void> markCompleted();
}
