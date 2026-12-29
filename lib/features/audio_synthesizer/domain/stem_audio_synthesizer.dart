import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/audio/domain/audio_dsp_constants.dart';
import '../../../core/audio/domain/audio_resampler.dart';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/offline_master_limiter.dart';
import '../../../core/domain/theory/theory.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../practice_recorder/domain/practice_recording_entity.dart';
import '../../universal_importer/domain/canonical_midi_exporter.dart';
import 'offline_score_wav_renderer.dart';
import 'pcm_wav_synthesizer.dart';
import 'polyphonic/polyphonic_voice_pool.dart';
import 'sf2/i_soundfont_synthesizer_service.dart';
import 'stem_export_entity.dart';
import 'stem_track_notes_resolver.dart';

part 'stem_timing_operations.dart';
part 'stem_fallback_synthesis_operations.dart';
part 'stem_wav_codec_operations.dart';
part 'stem_full_song_export_operations.dart';
part 'stem_export_orchestration_operations.dart';

/// Motor matemático en Pure Dart para síntesis y exportación offline de stems.
///
/// La fachada mantiene el API original; sus operaciones viven en mixins de la
/// misma biblioteca para separar responsabilidades sin duplicar tipos privados.
class StemAudioSynthesizer
    with
        _StemExportOrchestrationOperations,
        _StemFullSongExportOperations,
        _StemWavCodecOperations,
        _StemFallbackSynthesisOperations,
        _StemTimingOperations {
  @override
  final OfflineScoreWavRenderer _scoreRenderer;

  const StemAudioSynthesizer({
    OfflineScoreWavRenderer scoreRenderer = const OfflineScoreWavRenderer(),
  }) : _scoreRenderer = scoreRenderer;

  /// Frecuencia de muestreo estándar para masterización digital (44100 Hz).
  static const int defaultSampleRate = 44100;

  /// Ticks de Tunner por negra (4 ticks = 1 beat).
  static const int ticksPerBeat = 4;

  /// Convierte un número de nota MIDI a su frecuencia fundamental $f_0$ en Hz (con referencia A4 configurable, por defecto 440 Hz).
  static double midiPitchToFrequency(
    int midiPitch, {
    double referencePitchHz = 440.0,
  }) {
    final safeRef = (referencePitchHz > 0.0 && referencePitchHz.isFinite)
        ? referencePitchHz
        : 440.0;
    return PitchConverter.midiToFrequency(midiPitch, a4: safeRef);
  }
}
