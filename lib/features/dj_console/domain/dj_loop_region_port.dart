/// Optional sample-based loop support. A null range disables the region.
abstract interface class IDjLoopRegionPlayer {
  bool setDeckLoopRegion(String deckId, int? startMs, double? endMs);
}
