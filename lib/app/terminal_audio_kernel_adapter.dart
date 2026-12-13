import '../core/terminal/domain/i_terminal_audio_kernel_bridge.dart';
import '../core/audio/domain/i_studio_audio_device_matrix_service.dart';
import '../core/audio/domain/i_studio_master_clock_service.dart';
import '../core/dsl/domain/i_synth_voice_pool_port.dart';
import '../core/dsl/infrastructure/studio_os_audio_kernel_bridge.dart';

/// Implementación de aplicación que adapta el bridge DSL concreto al puerto terminal.
class TerminalAudioKernelAdapter implements ITerminalAudioKernelBridge {
  final StudioOsAudioKernelBridge _bridge;

  const TerminalAudioKernelAdapter(this._bridge);

  @override
  IStudioAudioDeviceMatrixService? get matrixService => _bridge.matrixService;

  @override
  IStudioMasterClockService? get clockService => _bridge.clockService;

  @override
  ISynthVoicePoolPort? get synthVoicePool => _bridge.synthVoicePool;

  @override
  set synthVoicePool(ISynthVoicePoolPort? value) =>
      _bridge.synthVoicePool = value;

  @override
  void Function(int bpm)? get onBpmUpdate => _bridge.onBpmUpdate;

  @override
  set onBpmUpdate(void Function(int bpm)? value) => _bridge.onBpmUpdate = value;

  @override
  int get activeScheduledTimerCount => _bridge.activeScheduledTimerCount;

  @override
  void dispose() => _bridge.dispose();
}
