import 'package:flutter/foundation.dart';
import '../domain/harmonic_reference_synth.dart';
import '../domain/harmonic_role_entity.dart';
import '../domain/harmonic_tutor_session_entity.dart';
import '../domain/i_harmonic_reference_synth.dart';
import '../domain/just_intonation_calculator.dart';

/// ViewModel managing state, calculations, and reference synthesis
/// for the Dynamic Just Intonation & Adaptive Harmonic Tuning Tutor.
class HarmonicTutorViewModel extends ChangeNotifier {
  final IHarmonicReferenceSynth _synth;
  final void Function(Float32List samples, int sampleRate)? onPlayDroneSamples;
  final VoidCallback? onStopDrone;

  HarmonicTutorSessionEntity _session;
  HarmonicRole? _forcedRole;
  Float32List? _currentDroneBuffer;
  bool _isDisposed = false;

  HarmonicTutorViewModel({
    IHarmonicReferenceSynth? synth,
    HarmonicTutorSessionEntity? initialSession,
    double? initialRootFrequency,
    String? initialRootNoteName,
    this.onPlayDroneSamples,
    this.onStopDrone,
  }) : _synth = synth ?? HarmonicReferenceSynth(),
       _session = _resolveInitialSession(
         initialSession: initialSession,
         initialRootFrequency: initialRootFrequency,
         initialRootNoteName: initialRootNoteName,
       );

  HarmonicTutorSessionEntity get session => _session;
  HarmonicRole? get forcedRole => _forcedRole;
  Float32List? get currentDroneBuffer => _currentDroneBuffer;

  /// Resolves the session's starting root.
  ///
  /// An explicit [initialSession] always wins. Otherwise the currently detected
  /// note (frequency + name) seeds the session so the tutor opens on what is
  /// being played/sung rather than a fixed C4. C4 is retained only as a last
  /// resort when no note has been detected (non-positive/NaN frequency).
  static HarmonicTutorSessionEntity _resolveInitialSession({
    HarmonicTutorSessionEntity? initialSession,
    double? initialRootFrequency,
    String? initialRootNoteName,
  }) {
    if (initialSession != null) return initialSession;

    final frequency = initialRootFrequency;
    if (frequency == null || !frequency.isFinite || frequency <= 0.0) {
      return const HarmonicTutorSessionEntity();
    }

    final noteName = _sanitizeNoteName(initialRootNoteName);
    return HarmonicTutorSessionEntity(
      rootFrequency: frequency,
      rootNoteName: noteName ?? 'C4',
    );
  }

  static String? _sanitizeNoteName(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '--') return null;
    return trimmed;
  }

  /// Changes the active root reference pitch.
  void setRootNote(String noteName, double frequency) {
    if (frequency <= 0) return;
    _session = _session.copyWith(
      rootNoteName: noteName,
      rootFrequency: frequency,
    );
    if (_session.isDroneActive) {
      _regenerateDrone();
    }
    _recomputeActivePitch();
    if (!_isDisposed) notifyListeners();
  }

  /// Changes the chord quality context (e.g. Major Triad, Minor Triad, Dominant 7th).
  void setChordType(HarmonicChordType chordType) {
    _session = _session.copyWith(chordType: chordType);
    if (_session.isDroneActive) {
      _regenerateDrone();
    }
    _recomputeActivePitch();
    if (!_isDisposed) notifyListeners();
  }

  /// Locks analysis to a specific role or sets to automatic detection if null.
  void setForcedRole(HarmonicRole? role) {
    _forcedRole = role;
    _recomputeActivePitch();
    if (!_isDisposed) notifyListeners();
  }

  /// Ingests live pitch from the microphone or synthesis loop.
  void onPitchDetected(double frequency) {
    if (!frequency.isFinite || frequency <= 0.0) {
      if (_session.activeAnalysis != null || _session.isListening) {
        _session = _session.copyWith(clearAnalysis: true, isListening: false);
        if (!_isDisposed) notifyListeners();
      }
      return;
    }
    _updateAnalysis(frequency);
    if (!_isDisposed) notifyListeners();
  }

  /// Toggles the pure reference harmonic drone on/off.
  void toggleDrone() {
    final nextState = !_session.isDroneActive;
    _session = _session.copyWith(isDroneActive: nextState);
    if (nextState) {
      _regenerateDrone();
    } else {
      _currentDroneBuffer = null;
      onStopDrone?.call();
    }
    if (!_isDisposed) notifyListeners();
  }

  void _regenerateDrone() {
    // Synthesize all chord voices (including triads and sevenths) without truncation
    final voices = _session.chordType.roles.toList();
    final buffer = _synth.generateChordBuffer(
      rootFrequency: _session.rootFrequency,
      roles: voices,
      durationMs: 2000,
      volume: 0.40,
    );
    _currentDroneBuffer = buffer;
    if (buffer.isNotEmpty) {
      onPlayDroneSamples?.call(buffer, _synth.sampleRate);
    }
  }

  void _updateAnalysis(double userFrequency) {
    final analysis = JustIntonationCalculator.analyze(
      userFrequency: userFrequency,
      rootFrequency: _session.rootFrequency,
      forcedRole: _forcedRole,
    );
    _session = _session.copyWith(activeAnalysis: analysis, isListening: true);
  }

  void _recomputeActivePitch() {
    final currentFreq = _session.activeAnalysis?.userFrequency;
    if (currentFreq == null || currentFreq <= 0.0) return;
    _updateAnalysis(currentFreq);
  }

  @override
  void dispose() {
    _isDisposed = true;
    if (_session.isDroneActive) {
      onStopDrone?.call();
      _session = _session.copyWith(isDroneActive: false);
    }
    _currentDroneBuffer = null;
    super.dispose();
  }
}
