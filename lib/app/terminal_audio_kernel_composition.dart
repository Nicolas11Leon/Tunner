import '../core/audio/domain/i_studio_audio_device_matrix_service.dart';
import '../core/audio/domain/i_studio_master_clock_service.dart';
import '../core/audio/domain/reverb/schroeder_reverb_engine.dart';
import '../core/audio/domain/spatial/binaural_panner_engine.dart';
import '../core/concurrency/domain/i_heavy_compute_runner.dart';
import '../core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import '../core/dsl/domain/studio_os_audio_kernel.dart';
import '../core/dsl/infrastructure/studio_os_audio_kernel_bridge.dart';
import '../core/terminal/domain/i_terminal_audio_kernel_bridge.dart';
import 'terminal_audio_kernel_adapter.dart';

/// Ensambla los adaptadores concretos que conectan Terminal OS con audio.
class TerminalAudioKernelComposition {
  final ITerminalAudioKernelBridge bridge;
  final IHeavyComputeRunner heavyComputeRunner;

  const TerminalAudioKernelComposition({
    required this.bridge,
    required this.heavyComputeRunner,
  });

  factory TerminalAudioKernelComposition.create({
    required StudioOsAudioKernel kernel,
    IStudioAudioDeviceMatrixService? matrixService,
    IStudioMasterClockService? clockService,
    SchroederReverbEngine? reverbEngine,
    BinauralPannerEngine? spatialEngine,
  }) {
    final bridge = StudioOsAudioKernelBridge(
      kernel: kernel,
      matrixService: matrixService,
      clockService: clockService,
      reverbEngine: reverbEngine,
      spatialEngine: spatialEngine,
    );
    return TerminalAudioKernelComposition(
      bridge: TerminalAudioKernelAdapter(bridge),
      heavyComputeRunner: const IsolateHeavyComputeRunner(),
    );
  }
}
