import '../../audio/domain/i_studio_audio_device_matrix_service.dart';
import '../../audio/domain/i_studio_master_clock_service.dart';
import '../../dsl/domain/i_synth_voice_pool_port.dart';

/// Puerto del puente que conecta el kernel DSL con servicios de audio disponibles.
/// La implementación concreta y su ciclo de vida pertenecen a la composición.
abstract interface class ITerminalAudioKernelBridge {
  IStudioAudioDeviceMatrixService? get matrixService;
  IStudioMasterClockService? get clockService;
  ISynthVoicePoolPort? get synthVoicePool;
  set synthVoicePool(ISynthVoicePoolPort? value);
  void Function(int bpm)? get onBpmUpdate;
  set onBpmUpdate(void Function(int bpm)? value);
  int get activeScheduledTimerCount;
  void dispose();
}

/// Puente inerte para kernels de dominio usados sin una composición de audio.
class DetachedTerminalAudioKernelBridge implements ITerminalAudioKernelBridge {
  @override
  IStudioAudioDeviceMatrixService? get matrixService => null;

  @override
  IStudioMasterClockService? get clockService => null;

  @override
  ISynthVoicePoolPort? synthVoicePool;

  @override
  void Function(int bpm)? onBpmUpdate;

  @override
  int get activeScheduledTimerCount => 0;

  @override
  void dispose() {}
}
