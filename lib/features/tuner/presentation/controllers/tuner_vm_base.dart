import 'package:flutter/foundation.dart';

import 'tuner_audio_dsp_controller.dart';
import 'tuner_calibration_instrument_controller.dart';
import 'tuner_chord_spectral_controller.dart';
import 'tuner_metronome_practice_controller.dart';
import 'tuner_pedagogy_session_controller.dart';
import 'tuner_preferences_persistence_controller.dart';
import 'tuner_project_sync_controller.dart';
import 'tuner_score_workspace_controller.dart';
import 'tuner_vm_context.dart';

/// Base abstracta interna para componer la fachada [TunerViewModel] mediante
/// mixins de delegación sin directivas `part` ni ciclos de importación.
abstract class TunerVmBase extends ChangeNotifier {
  @protected
  TunerVmContext get vmCtx;

  @protected
  TunerAudioDspController get audioDspCtrl;

  @protected
  TunerChordSpectralController get chordSpectralCtrl;

  @protected
  TunerCalibrationInstrumentController get calibrationInstrumentCtrl;

  @protected
  TunerMetronomePracticeController get metronomePracticeCtrl;

  @protected
  TunerScoreWorkspaceController get scoreWorkspaceCtrl;

  @protected
  TunerProjectSyncController get projectSyncCtrl;

  @protected
  TunerPreferencesPersistenceController get preferencesPersistenceCtrl;

  @protected
  TunerPedagogySessionController get pedagogySessionCtrl;
}
