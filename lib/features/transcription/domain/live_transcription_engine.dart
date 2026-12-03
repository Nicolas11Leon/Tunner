import 'dart:math' as math;
import '../../../core/domain/theory/theory.dart';
import '../../score_editor/domain/score_editor_domain.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'onset_detector.dart';

/// Cuantizador ritmico determinista que mapea duraciones continuas en sub-ticks
/// a las figuras canonicas de notacion musical en conservatorio.
class RhythmicQuantizer {
  /// Coleccion ordenada de duraciones canonicas soportadas en compases de 4/4 (en sub-ticks de semicorchea),
  /// incluyendo figuras con puntillo: corchea con puntillo (3), negra con puntillo (6) y blanca con puntillo (12).
  static const List<int> canonicalDurations = [1, 2, 3, 4, 6, 8, 12, 16];

  /// Rejilla canonica PPQ 960 incluyendo fusas (120), tresillos de semicorchea (160),
  /// semicorcheas (240), tresillos de corchea (320), doble puntillo (420, 840, 1680) y tresillos de negra (640).
  static const List<int> canonicalDurations960 = [
    120,
    160,
    180,
    240,
    320,
    360,
    420,
    480,
    640,
    720,
    840,
    960,
    1440,
    1680,
    1920,
    2880,
    3840,
  ];

  /// Rejilla binaria PPQ 960 (sin tresillos).
  static const List<int> canonicalBinaryDurations960 = [
    120,
    180,
    240,
    360,
    420,
    480,
    720,
    840,
    960,
    1440,
    1680,
    1920,
    2880,
    3840,
  ];

  /// Puntos de rejilla por pulso `[0..960]` en modo binario (paso minimo semicorchea = 240 ticks).
  static const List<int> _beatGridBinary960 = [0, 240, 480, 720, 960];

  /// Puntos de rejilla por pulso `[0..960]` incluyendo tresillos de corchea (320, 640)
  /// y tresillos de semicorchea (160, 800).
  static const List<int> _beatGridTriplet960 = [
    0,
    160,
    240,
    320,
    480,
    640,
    720,
    800,
    960,
  ];

  /// Cuantiza una duracion acustica observada en sub-ticks a la figura canonica mas apropiada.
  static int quantizeDuration(int observedTicks) {
    if (observedTicks <= 1) return 1;
    if (observedTicks == 2) return 2;
    if (observedTicks == 3) return 3;
    if (observedTicks <= 5) return 4;
    if (observedTicks <= 6) return 6;
    if (observedTicks <= 10) return 8;
    if (observedTicks <= 13) return 12;
    return 16;
  }

  /// Cuantiza una duracion observada en ticks PPQ 960 sin tope superior en 3840.
  ///
  /// Cuando [allowTriplets] es `true`, incluye tresillos (160, 320, 640 ticks).
  static int quantizeDuration960(
    int observedTicks960, {
    bool allowTriplets = true,
  }) {
    final grid = allowTriplets
        ? canonicalDurations960
        : canonicalBinaryDurations960;
    if (observedTicks960 <= grid.first) {
      return grid.first;
    }
    if (observedTicks960 > grid.last) {
      final wholeCount = observedTicks960 ~/ grid.last;
      final rem = observedTicks960 % grid.last;
      if (rem < grid.first ~/ 2) {
        return wholeCount * grid.last;
      }
      return wholeCount * grid.last +
          quantizeDuration960(rem, allowTriplets: allowTriplets);
    }
    var best = grid.first;
    var bestDist = (observedTicks960 - best).abs();
    for (final candidate in grid) {
      final dist = (observedTicks960 - candidate).abs();
      if (dist < bestDist) {
        best = candidate;
        bestDist = dist;
      }
    }
    return best;
  }

  /// Cuantiza un instante absoluto en ticks PPQ 960 al punto de rejilla mas cercano
  /// dentro de su pulso, evitando deriva acumulada.
  static int quantizeAbsoluteTick960(
    int rawTick960, {
    bool allowTriplets = false,
  }) {
    if (rawTick960 <= 0) return 0;
    final beatIndex = rawTick960 ~/ ppq;
    final offsetInBeat = rawTick960 % ppq;
    final grid = allowTriplets ? _beatGridTriplet960 : _beatGridBinary960;

    var bestOffset = grid.first;
    var bestDist = (offsetInBeat - bestOffset).abs();
    for (final g in grid) {
      final dist = (offsetInBeat - g).abs();
      if (dist < bestDist) {
        bestOffset = g;
        bestDist = dist;
      }
    }
    return beatIndex * ppq + bestOffset;
  }

  /// Descompone una duracion en ticks PPQ 960 en figuras canonicas encadenables
  /// mediante ligaduras (soporta figuras mayores a redonda y figuras compuestas).
  static List<int> decomposeDuration960(
    int durationTicks960, {
    bool allowTriplets = false,
  }) {
    if (durationTicks960 <= 0) return const [];
    final grid = allowTriplets
        ? canonicalDurations960
        : canonicalBinaryDurations960;
    final parts = <int>[];
    int remaining = durationTicks960;

    for (int i = grid.length - 1; i >= 0 && remaining > 0; i--) {
      final fig = grid[i];
      while (remaining >= fig) {
        parts.add(fig);
        remaining -= fig;
      }
    }
    if (remaining > 0) {
      parts.add(remaining);
    }
    return parts;
  }
}

/// Candidato acustico que acumula energia, duracion temporal real en ms y estabilidad para un ataque de nota.
class TranscriptionCandidate {
  final String noteName;
  final double frequencyHz;
  final int startTick;
  final int measureIndex;
  int durationTicks;
  int consecutiveFrames;
  double accumulatedMs;

  TranscriptionCandidate({
    required this.noteName,
    required this.frequencyHz,
    required this.startTick,
    required this.measureIndex,
    this.durationTicks = 1,
    this.consecutiveFrames = 1,
    this.accumulatedMs = 0.0,
  });
}

/// Motor de dominio para transcripcion de audio de microfono a partitura en tiempo real.
class LiveTranscriptionEngine {
  final int minFramesForOnset;
  final double minClarityThreshold;
  final double defaultFrameDurationMs;
  final bool allowTriplets;
  final int Function()? clockMsProvider;
  final ScoreEditorOperations _operations;
  final StreamingEnergyOnsetTracker _energyOnsetTracker =
      StreamingEnergyOnsetTracker();

  bool _isTranscribing = false;
  SongPackage? _activePackage;
  int? _activeBpm;
  int _currentMeasureIndex = 0;
  int _currentTickInMeasure = 0;
  TranscriptionCandidate? _candidate;
  double _silenceAccumulatedMs = 0.0;
  double? _lastFrameTimestampMs;

  LiveTranscriptionEngine({
    this.minFramesForOnset = 2,
    this.minClarityThreshold = 0.45,
    this.defaultFrameDurationMs = 20.0,
    this.allowTriplets = false,
    this.clockMsProvider,
    ScoreEditorOperations? operations,
  }) : _operations = operations ?? const ScoreEditorOperations();

  bool get isTranscribing => _isTranscribing;
  SongPackage? get activePackage => _activePackage;
  HierarchicalScore? get activeScore => _activePackage?.score;
  int get currentMeasureIndex => _currentMeasureIndex;
  int get currentTickInMeasure => _currentTickInMeasure;

  /// Milisegundos por sub-tick legacy (1/16) calculados mediante la funcion canonica [ticksToMs].
  static double msPerLegacyTick(int bpm) {
    final safeBpm = math.max(20, bpm);
    return ticksToMs(
      legacyTickToPpq960Factor,
      TempoMap.constant(safeBpm.toDouble()),
    );
  }

  /// Inicia una sesion de transcripcion activa sobre una partitura o paquete base.
  void start({
    required SongPackage initialPackage,
    int startMeasureIndex = 0,
    int startTick = 0,
    int? bpm,
  }) {
    _activePackage = initialPackage;
    _activeBpm = bpm;
    _currentMeasureIndex = initialPackage.score.measures.isEmpty
        ? 0
        : startMeasureIndex.clamp(0, initialPackage.score.measures.length - 1);
    final maxTicks = initialPackage.score.measures.isNotEmpty
        ? initialPackage.score.measures[_currentMeasureIndex].expectedTotalTicks
        : (initialPackage.score.ticksPerQuarter == ppq ? ppq * 4 : 16);
    _currentTickInMeasure = startTick.clamp(0, math.max(0, maxTicks - 1));
    _candidate = null;
    _silenceAccumulatedMs = 0.0;
    _lastFrameTimestampMs = clockMsProvider?.call().toDouble();
    _energyOnsetTracker.reset();
    _isTranscribing = true;
  }

  /// Procesa un frame de estimacion de tono proveniente del detector acustico (MPM o YIN).
  /// Convierte la duracion acumulada real en milisegundos a sub-ticks segun el BPM activo.
  ///
  /// Cuando [isOnset] es `true` o [energyRms] exhibe una caída de energía seguida de
  /// re-ataque, divide notas repetidas de igual altura sin fusionarlas.
  SongPackage? processPitchFrame({
    required double frequencyHz,
    required double clarity,
    required String noteName,
    double? frameDurationMs,
    double? timestampMs,
    bool isOnset = false,
    double? energyRms,
  }) {
    if (!_isTranscribing || _activePackage == null) return null;

    final bpm = math.max(20, _activeBpm ?? _activePackage!.defaultBpm);
    final bool isPpq960 = _activePackage!.score.ticksPerQuarter == ppq;
    final msPerTick = isPpq960
        ? ticksToMs(1, TempoMap.constant(bpm.toDouble()))
        : msPerLegacyTick(bpm);

    final bool isTimestampMode =
        frameDurationMs == null &&
        (timestampMs != null || clockMsProvider != null);
    final double dtMs;

    if (isTimestampMode) {
      final effectiveTs = timestampMs ?? clockMsProvider!.call().toDouble();
      if (_lastFrameTimestampMs != null) {
        dtMs = (effectiveTs - _lastFrameTimestampMs!).clamp(0.0, 2000.0);
        // El intervalo transcurrido entre el frame anterior y el actual pertenece
        // al estado previo (_candidate o silencio previo), nunca al frame entrante.
        if (_candidate != null) {
          _candidate!.accumulatedMs += dtMs;
          _candidate!.durationTicks = math.max(
            1,
            (_candidate!.accumulatedMs / msPerTick).round(),
          );
        } else {
          _silenceAccumulatedMs += dtMs;
        }
      } else {
        dtMs = 0.0;
      }
      _lastFrameTimestampMs = effectiveTs;
    } else {
      dtMs = frameDurationMs != null
          ? math.max(1.0, frameDurationMs)
          : defaultFrameDurationMs;
    }

    final isVoiced =
        clarity >= minClarityThreshold &&
        frequencyHz > 20.0 &&
        noteName != "--";

    final bool energyDropOnset = energyRms != null
        ? _energyOnsetTracker.processFrame(
            rmsEnergy: energyRms,
            dtMs: dtMs > 0 ? dtMs : defaultFrameDurationMs,
          )
        : false;
    final bool effectiveOnset = isOnset || energyDropOnset;

    if (!isVoiced) {
      SongPackage? updated;
      if (_candidate != null) {
        if (_candidate!.consecutiveFrames >= minFramesForOnset) {
          updated = _finalizeSpan(
            durationMs: _candidate!.accumulatedMs,
            isRest: false,
            noteName: _candidate!.noteName,
          );
        }
        _candidate = null;
      }
      if (!isTimestampMode) {
        _silenceAccumulatedMs += dtMs;
      }
      return updated;
    }

    SongPackage? packageUpdate;
    final minRestMs = isPpq960 ? msPerTick * 120.0 : msPerTick * 0.5;
    if (_silenceAccumulatedMs >= minRestMs && _candidate == null) {
      packageUpdate = _finalizeSpan(
        durationMs: _silenceAccumulatedMs,
        isRest: true,
      );
      _silenceAccumulatedMs = 0.0;
    } else if (_candidate == null) {
      _silenceAccumulatedMs = 0.0;
    }

    if (_candidate == null) {
      final initialMs = isTimestampMode ? 0.0 : dtMs;
      final initialTicks = initialMs > 0
          ? math.max(1, (initialMs / msPerTick).round())
          : 1;
      _candidate = TranscriptionCandidate(
        noteName: noteName,
        frequencyHz: frequencyHz,
        startTick: _currentTickInMeasure,
        measureIndex: _currentMeasureIndex,
        durationTicks: initialTicks,
        consecutiveFrames: 1,
        accumulatedMs: initialMs,
      );
      return packageUpdate;
    }

    if (_candidate!.noteName == noteName && !effectiveOnset) {
      if (!isTimestampMode) {
        _candidate!.accumulatedMs += dtMs;
        _candidate!.durationTicks = math.max(
          1,
          (_candidate!.accumulatedMs / msPerTick).round(),
        );
      }
      _candidate!.consecutiveFrames++;
      return packageUpdate;
    } else {
      if (_candidate!.consecutiveFrames >= minFramesForOnset) {
        packageUpdate = _finalizeSpan(
          durationMs: _candidate!.accumulatedMs,
          isRest: false,
          noteName: _candidate!.noteName,
        );
      }
      _silenceAccumulatedMs = 0.0;
      final initialMs = isTimestampMode ? 0.0 : dtMs;
      final initialTicks = initialMs > 0
          ? math.max(1, (initialMs / msPerTick).round())
          : 1;
      _candidate = TranscriptionCandidate(
        noteName: noteName,
        frequencyHz: frequencyHz,
        startTick: _currentTickInMeasure,
        measureIndex: _currentMeasureIndex,
        durationTicks: initialTicks,
        consecutiveFrames: 1,
        accumulatedMs: initialMs,
      );
      return packageUpdate;
    }
  }

  /// Finaliza la sesion de transcripcion y asegura que cualquier nota o silencio pendiente sea transcrita.
  SongPackage? stop() {
    if (!_isTranscribing) return _activePackage;
    _isTranscribing = false;

    SongPackage? updated = _activePackage;
    if (_candidate != null &&
        _candidate!.consecutiveFrames >= minFramesForOnset) {
      updated = _finalizeSpan(
        durationMs: _candidate!.accumulatedMs,
        isRest: false,
        noteName: _candidate!.noteName,
      );
    } else if (_activePackage != null) {
      final bpm = math.max(20, _activeBpm ?? _activePackage!.defaultBpm);
      final msPerTick = msPerLegacyTick(bpm);
      if (_silenceAccumulatedMs >= msPerTick * 0.5) {
        updated = _finalizeSpan(
          durationMs: _silenceAccumulatedMs,
          isRest: true,
        );
      }
    }
    _candidate = null;
    _silenceAccumulatedMs = 0.0;
    return updated;
  }

  SongPackage _finalizeSpan({
    required double durationMs,
    required bool isRest,
    String noteName = '',
  }) {
    var package = _activePackage!;
    final bpm = math.max(20, _activeBpm ?? package.defaultBpm);
    final bool isPpq960 = package.score.ticksPerQuarter == ppq;
    final msPerTick = isPpq960
        ? ticksToMs(1, TempoMap.constant(bpm.toDouble()))
        : msPerLegacyTick(bpm);
    final rawTicks = math.max(1, (durationMs / msPerTick).round());

    int remainingTicks;
    if (isPpq960) {
      remainingTicks = RhythmicQuantizer.quantizeDuration960(
        rawTicks,
        allowTriplets: allowTriplets,
      );
    } else if (rawTicks > 16) {
      final fullWholes = rawTicks ~/ 16;
      final rem = rawTicks % 16;
      remainingTicks =
          fullWholes * 16 +
          (rem > 0 ? RhythmicQuantizer.quantizeDuration(rem) : 0);
    } else {
      remainingTicks = RhythmicQuantizer.quantizeDuration(rawTicks);
    }

    bool continuingTie = false;
    while (remainingTicks > 0) {
      while (_currentMeasureIndex >= package.score.measures.length) {
        package = _operations.addMeasure(package: package);
      }

      final targetMeasure = package.score.measures[_currentMeasureIndex];
      final maxTicksInMeasure = targetMeasure.expectedTotalTicks;
      final spaceInMeasure = math.max(
        1,
        maxTicksInMeasure - _currentTickInMeasure,
      );
      final ticksToFit = math.min(remainingTicks, spaceInMeasure);
      final bool hasMoreAfterThis = (remainingTicks - ticksToFit) > 0;

      package = _operations.insertOrUpdateNote(
        package: package,
        measureIndex: _currentMeasureIndex,
        startTick: _currentTickInMeasure,
        durationTicks: ticksToFit,
        noteName: isRest ? '--' : noteName,
        isTied: !isRest && hasMoreAfterThis,
        tieStop: !isRest && continuingTie,
      );

      continuingTie = !isRest && hasMoreAfterThis;
      _currentTickInMeasure += ticksToFit;
      remainingTicks -= ticksToFit;

      if (_currentTickInMeasure >= maxTicksInMeasure) {
        _currentMeasureIndex++;
        _currentTickInMeasure = 0;
        if (_currentMeasureIndex >= package.score.measures.length) {
          package = _operations.addMeasure(package: package);
        }
      }
    }

    _activePackage = package;
    return package;
  }
}
