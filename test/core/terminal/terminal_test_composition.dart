import 'package:tunner/app/terminal_audio_kernel_adapter.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/domain/i_studio_master_clock_service.dart';
import 'package:tunner/core/audio/domain/reverb/schroeder_reverb_engine.dart';
import 'package:tunner/core/audio/domain/spatial/binaural_panner_engine.dart';
import 'package:tunner/core/dsl/domain/i_synth_voice_pool_port.dart';
import 'package:tunner/core/dsl/domain/studio_os_audio_kernel.dart';
import 'package:tunner/core/dsl/infrastructure/studio_os_audio_kernel_bridge.dart';
import 'package:tunner/core/terminal/domain/i_terminal_audio_kernel_bridge.dart';

ITerminalAudioKernelBridge createTerminalTestBridge({
  required StudioOsAudioKernel kernel,
  IStudioAudioDeviceMatrixService? matrixService,
  IStudioMasterClockService? clockService,
  ISynthVoicePoolPort? synthVoicePool,
  SchroederReverbEngine? reverbEngine,
  BinauralPannerEngine? spatialEngine,
}) => TerminalAudioKernelAdapter(
  StudioOsAudioKernelBridge(
    kernel: kernel,
    matrixService: matrixService,
    clockService: clockService,
    synthVoicePool: synthVoicePool,
    reverbEngine: reverbEngine,
    spatialEngine: spatialEngine,
  ),
);
