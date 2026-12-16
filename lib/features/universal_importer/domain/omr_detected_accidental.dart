import 'omr_accidental_kind.dart';

class OmrDetectedAccidental {
  final OmrAccidentalKind kind;
  final double centerX;
  final double pitchY;
  final double minX;
  final double maxX;
  final Set<int> consumedLineIndices;
  final Set<int> consumedRectIndices;

  const OmrDetectedAccidental({
    required this.kind,
    required this.centerX,
    required this.pitchY,
    required this.minX,
    required this.maxX,
    required this.consumedLineIndices,
    required this.consumedRectIndices,
  });
}
