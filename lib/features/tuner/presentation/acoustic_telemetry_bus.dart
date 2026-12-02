import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../chord_analyzer/domain/chord_entity.dart';
import '../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import 'tuner_acoustic_telemetry.dart';

bool _busDoubleEquals(double a, double b) => a == b || (a.isNaN && b.isNaN);

int _busDoubleHash(double value) => value.isNaN ? 0x7ff80000 : value.hashCode;

/// Canal inmutable de telemetria de afinacion monofonica (frecuencia, cents y nota).
@immutable
class AcousticPitchTelemetry {
  final double frequency;
  final double cents;
  final String noteName;

  const AcousticPitchTelemetry({
    this.frequency = 0.0,
    this.cents = 0.0,
    this.noteName = '--',
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AcousticPitchTelemetry &&
        _busDoubleEquals(other.frequency, frequency) &&
        _busDoubleEquals(other.cents, cents) &&
        other.noteName == noteName;
  }

  @override
  int get hashCode =>
      Object.hash(_busDoubleHash(frequency), _busDoubleHash(cents), noteName);

  @override
  String toString() =>
      'AcousticPitchTelemetry(freq: $frequency, cents: $cents, note: $noteName)';
}

/// Canal inmutable de telemetria de reconocimiento armonico polifonico.
@immutable
class AcousticChordTelemetry {
  final ChordEntity chord;
  final List<double> chromaVector;
  final PolyphonicMultiToneAnalysisResult multiToneResult;

  AcousticChordTelemetry({
    ChordEntity? chord,
    List<double> chromaVector = const <double>[
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    ],
    PolyphonicMultiToneAnalysisResult? multiToneResult,
  }) : chord = chord ?? ChordEntity.none,
       chromaVector = List<double>.unmodifiable(chromaVector),
       multiToneResult =
           multiToneResult ?? PolyphonicMultiToneAnalysisResult.empty;

  static final AcousticChordTelemetry empty = AcousticChordTelemetry();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AcousticChordTelemetry &&
        other.chord.rootNoteIndex == chord.rootNoteIndex &&
        other.chord.quality == chord.quality &&
        _busDoubleEquals(other.chord.confidence, chord.confidence) &&
        listEquals<String>(other.chord.notes, chord.notes) &&
        listEquals<double>(other.chromaVector, chromaVector) &&
        other.multiToneResult.isSilence == multiToneResult.isSilence &&
        other.multiToneResult.voicingName == multiToneResult.voicingName &&
        listEquals<DetectedPolyphonicVoice>(
          other.multiToneResult.voices,
          multiToneResult.voices,
        );
  }

  @override
  int get hashCode => Object.hash(
    chord.rootNoteIndex,
    chord.quality,
    _busDoubleHash(chord.confidence),
    Object.hashAll(chord.notes),
    Object.hashAll(chromaVector),
    multiToneResult.isSilence,
    multiToneResult.voicingName,
    Object.hashAll(multiToneResult.voices),
  );
}

/// Canal inmutable de telemetria espectral, ventana PCM y analisis timbrico H1-H8.
@immutable
class AcousticSpectrumTelemetry {
  final List<double> audioSamples;
  final List<double> chromaVector;
  final double sampleRateHz;
  final TimbreAnalysisResult timbreAnalysis;

  const AcousticSpectrumTelemetry({
    this.audioSamples = const <double>[],
    this.chromaVector = const <double>[
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    ],
    this.sampleRateHz = 44100.0,
    this.timbreAnalysis = TimbreAnalysisResult.empty,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AcousticSpectrumTelemetry) return false;
    if (!listEquals<double>(other.audioSamples, audioSamples) ||
        !listEquals<double>(other.chromaVector, chromaVector) ||
        !_busDoubleEquals(other.sampleRateHz, sampleRateHz) ||
        !_busDoubleEquals(
          other.timbreAnalysis.fundamentalHz,
          timbreAnalysis.fundamentalHz,
        ) ||
        !_busDoubleEquals(
          other.timbreAnalysis.spectralCentroidHz,
          timbreAnalysis.spectralCentroidHz,
        ) ||
        !_busDoubleEquals(
          other.timbreAnalysis.totalHarmonicDistortionPercent,
          timbreAnalysis.totalHarmonicDistortionPercent,
        ) ||
        other.timbreAnalysis.harmonics.length !=
            timbreAnalysis.harmonics.length) {
      return false;
    }
    for (int i = 0; i < timbreAnalysis.harmonics.length; i++) {
      if (!_busDoubleEquals(
        other.timbreAnalysis.harmonics[i].relativeAmplitude,
        timbreAnalysis.harmonics[i].relativeAmplitude,
      )) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(audioSamples),
    Object.hashAll(chromaVector),
    _busDoubleHash(sampleRateHz),
    _busDoubleHash(timbreAnalysis.fundamentalHz),
    _busDoubleHash(timbreAnalysis.spectralCentroidHz),
    _busDoubleHash(timbreAnalysis.totalHarmonicDistortionPercent),
    timbreAnalysis.harmonics.length,
  );
}

/// Bus de telemetria acustica multicanal con coalescencia por vsync.
///
/// Desacopla las actualizaciones de alta frecuencia (pitch, RMS, claridad,
/// acordes, espectro e instantanea unificada) del arbol general de [ChangeNotifier]
/// para limitar las publicaciones de UI a un maximo de una vez por frame de vsync.
class AcousticTelemetryBus {
  final ValueNotifier<AcousticPitchTelemetry> _pitchNotifier =
      ValueNotifier<AcousticPitchTelemetry>(const AcousticPitchTelemetry());
  final ValueNotifier<double> _rmsNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _clarityNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<AcousticChordTelemetry> _chordNotifier =
      ValueNotifier<AcousticChordTelemetry>(AcousticChordTelemetry.empty);
  final ValueNotifier<AcousticSpectrumTelemetry> _spectrumNotifier =
      ValueNotifier<AcousticSpectrumTelemetry>(
        const AcousticSpectrumTelemetry(),
      );
  final ValueNotifier<TunerAcousticTelemetry> _snapshotNotifier =
      ValueNotifier<TunerAcousticTelemetry>(const TunerAcousticTelemetry());

  final bool Function() _canScheduleVsyncFrame;
  final int Function(FrameCallback callback) _scheduleFrameCallback;
  final void Function(int id) _cancelFrameCallback;

  AcousticPitchTelemetry? _pendingPitch;
  double? _pendingRms;
  double? _pendingClarity;
  AcousticChordTelemetry? _pendingChord;
  AcousticSpectrumTelemetry? _pendingSpectrum;
  TunerAcousticTelemetry? _pendingSnapshot;

  bool _hasPendingPitch = false;
  bool _hasPendingRms = false;
  bool _hasPendingClarity = false;
  bool _hasPendingChord = false;
  bool _hasPendingSpectrum = false;
  bool _hasPendingSnapshot = false;

  int? _scheduledFrameCallbackId;
  bool _isDisposed = false;

  int _targetRenderFps = 60;
  int get targetRenderFps => _targetRenderFps;
  void setTargetRenderFps(int fps) {
    _targetRenderFps = math.max(10, math.min(240, fps));
  }

  DateTime? _lastFlushTime;

  AcousticTelemetryBus({
    bool Function()? canScheduleVsyncFrame,
    int Function(FrameCallback callback)? scheduleFrameCallback,
    void Function(int id)? cancelFrameCallback,
  }) : _canScheduleVsyncFrame =
           canScheduleVsyncFrame ?? _defaultCanScheduleVsyncFrame,
       _scheduleFrameCallback =
           scheduleFrameCallback ?? _defaultScheduleFrameCallback,
       _cancelFrameCallback =
           cancelFrameCallback ?? _defaultCancelFrameCallback;

  static bool _defaultCanScheduleVsyncFrame() {
    if (!kReleaseMode && BindingBase.debugBindingType() == null) {
      return false;
    }
    return WidgetsBinding.instance.rootElement != null &&
        SchedulerBinding.instance.framesEnabled;
  }

  static int _defaultScheduleFrameCallback(FrameCallback callback) =>
      SchedulerBinding.instance.scheduleFrameCallback(callback);

  static void _defaultCancelFrameCallback(int id) =>
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);

  /// Canal de afinacion monofonica (frecuencia, cents y nota).
  ValueListenable<AcousticPitchTelemetry> get pitch => _pitchNotifier;

  /// Canal de nivel RMS de entrada de microfono [0.0..1.0].
  ValueListenable<double> get rms => _rmsNotifier;

  /// Canal de claridad armonica NSDF [0.0..1.0].
  ValueListenable<double> get clarity => _clarityNotifier;

  /// Canal de acorde reconocido, vector croma y voces polifonicas.
  ValueListenable<AcousticChordTelemetry> get chord => _chordNotifier;

  /// Canal de muestras PCM de ventana y croma espectral.
  ValueListenable<AcousticSpectrumTelemetry> get spectrum => _spectrumNotifier;

  /// Instantanea consolidada compatible con consumidores de [TunerAcousticTelemetry].
  ValueListenable<TunerAcousticTelemetry> get snapshot => _snapshotNotifier;

  /// Indica si existen actualizaciones pendientes de publicacion en el proximo vsync.
  bool get hasPendingUpdates =>
      _hasPendingPitch ||
      _hasPendingRms ||
      _hasPendingClarity ||
      _hasPendingChord ||
      _hasPendingSpectrum ||
      _hasPendingSnapshot;

  /// Publica telemetria de pitch coalescida al proximo frame (o inmediato si [immediate] o sin vsync).
  void publishPitch(AcousticPitchTelemetry value, {bool immediate = false}) {
    if (_isDisposed) return;
    _pendingPitch = value;
    _hasPendingPitch = true;
    _scheduleOrFlush(immediate: immediate);
  }

  /// Publica nivel RMS coalescido al proximo frame.
  void publishRms(double value, {bool immediate = false}) {
    if (_isDisposed) return;
    _pendingRms = value;
    _hasPendingRms = true;
    _scheduleOrFlush(immediate: immediate);
  }

  /// Publica claridad NSDF coalescida al proximo frame.
  void publishClarity(double value, {bool immediate = false}) {
    if (_isDisposed) return;
    _pendingClarity = value;
    _hasPendingClarity = true;
    _scheduleOrFlush(immediate: immediate);
  }

  /// Publica resultado armonico polifonico coalescido al proximo frame.
  void publishChord(AcousticChordTelemetry value, {bool immediate = false}) {
    if (_isDisposed) return;
    _pendingChord = value;
    _hasPendingChord = true;
    _scheduleOrFlush(immediate: immediate);
  }

  /// Publica ventana espectral coalescida al proximo frame.
  void publishSpectrum(
    AcousticSpectrumTelemetry value, {
    bool immediate = false,
  }) {
    if (_isDisposed) return;
    _pendingSpectrum = value;
    _hasPendingSpectrum = true;
    _scheduleOrFlush(immediate: immediate);
  }

  /// Publica instantanea consolidada coalescida al proximo frame.
  void publishSnapshot(TunerAcousticTelemetry value, {bool immediate = false}) {
    if (_isDisposed) return;
    _pendingSnapshot = value;
    _hasPendingSnapshot = true;
    _scheduleOrFlush(immediate: immediate);
  }

  /// Fuerza el volcado inmediato de todas las actualizaciones pendientes en pruebas.
  @visibleForTesting
  void flushPendingForTest() {
    if (_isDisposed) return;
    _cancelScheduledFrameIfAny();
    _flushPending();
  }

  void _scheduleOrFlush({required bool immediate}) {
    if (immediate || !_canScheduleVsyncFrame()) {
      _cancelScheduledFrameIfAny();
      _flushPending();
      return;
    }
    if (_scheduledFrameCallbackId != null) {
      return;
    }
    final minIntervalMs = 1000.0 / _targetRenderFps;
    if (_lastFlushTime != null) {
      final elapsed = DateTime.now().difference(_lastFlushTime!).inMilliseconds;
      if (elapsed < minIntervalMs) {
        _scheduledFrameCallbackId = _scheduleFrameCallback(_onVsyncFrame);
        return;
      }
    }
    _scheduledFrameCallbackId = _scheduleFrameCallback(_onVsyncFrame);
  }

  void _onVsyncFrame(Duration _) {
    _scheduledFrameCallbackId = null;
    if (_isDisposed) return;
    _lastFlushTime = DateTime.now();
    _flushPending();
  }

  void _cancelScheduledFrameIfAny() {
    final int? id = _scheduledFrameCallbackId;
    if (id != null) {
      _scheduledFrameCallbackId = null;
      _cancelFrameCallback(id);
    }
  }

  void _flushPending() {
    if (_isDisposed) return;

    if (_hasPendingPitch) {
      final AcousticPitchTelemetry nextPitch = _pendingPitch!;
      _pendingPitch = null;
      _hasPendingPitch = false;
      _pitchNotifier.value = nextPitch;
    }
    if (_hasPendingRms) {
      final double nextRms = _pendingRms!;
      _pendingRms = null;
      _hasPendingRms = false;
      if (!_busDoubleEquals(_rmsNotifier.value, nextRms)) {
        _rmsNotifier.value = nextRms;
      }
    }
    if (_hasPendingClarity) {
      final double nextClarity = _pendingClarity!;
      _pendingClarity = null;
      _hasPendingClarity = false;
      if (!_busDoubleEquals(_clarityNotifier.value, nextClarity)) {
        _clarityNotifier.value = nextClarity;
      }
    }
    if (_hasPendingChord) {
      final AcousticChordTelemetry nextChord = _pendingChord!;
      _pendingChord = null;
      _hasPendingChord = false;
      _chordNotifier.value = nextChord;
    }
    if (_hasPendingSpectrum) {
      final AcousticSpectrumTelemetry nextSpectrum = _pendingSpectrum!;
      _pendingSpectrum = null;
      _hasPendingSpectrum = false;
      _spectrumNotifier.value = nextSpectrum;
    }
    if (_hasPendingSnapshot) {
      final TunerAcousticTelemetry nextSnapshot = _pendingSnapshot!;
      _pendingSnapshot = null;
      _hasPendingSnapshot = false;
      _snapshotNotifier.value = nextSnapshot;
    }
  }

  /// Libera todos los canales y cancela cualquier callback de frame pendiente.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _cancelScheduledFrameIfAny();
    _pendingPitch = null;
    _pendingRms = null;
    _pendingClarity = null;
    _pendingChord = null;
    _pendingSpectrum = null;
    _pendingSnapshot = null;
    _hasPendingPitch = false;
    _hasPendingRms = false;
    _hasPendingClarity = false;
    _hasPendingChord = false;
    _hasPendingSpectrum = false;
    _hasPendingSnapshot = false;
    _pitchNotifier.dispose();
    _rmsNotifier.dispose();
    _clarityNotifier.dispose();
    _chordNotifier.dispose();
    _spectrumNotifier.dispose();
    _snapshotNotifier.dispose();
  }
}
