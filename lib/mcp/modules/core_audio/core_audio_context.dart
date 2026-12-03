import 'dart:isolate';
import 'dart:typed_data';
import '../../../core/audio/domain/i_studio_audio_device_matrix_service.dart';
import '../../../core/audio/domain/i_studio_master_clock_service.dart';
import '../../../core/audio/domain/reverb/ir_convolution_processor.dart';
import '../../../core/audio/domain/reverb/schroeder_reverb_engine.dart';
import '../../../core/audio/domain/spatial/binaural_panner_engine.dart';
import '../../../core/audio/infrastructure/studio_master_dsp_chain.dart';
import '../../../core/channels/domain/studio_patchbay_routing_service.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class CoreAudioMcpContext {
  final TunnerHeadlessFacade facade;
  final IStudioPatchbayRoutingService patchbayService;
  final IrConvolutionProcessor convolutionProcessor;
  final SchroederReverbEngine fallbackReverb;
  final BinauralPannerEngine fallbackBinaural;
  DspBenchmarkResult? lastBenchmark;

  CoreAudioMcpContext(
    this.facade, {
    IStudioPatchbayRoutingService? patchbayService,
    this.convolutionProcessor = const IrConvolutionProcessor(),
  }) : patchbayService =
           patchbayService ??
           StudioPatchbayRoutingService.isolated(headless: true),
       fallbackReverb = SchroederReverbEngine(),
       fallbackBinaural = BinauralPannerEngine();

  IStudioAudioDeviceMatrixService get matrixService =>
      facade.root.audioMatrixService;

  IStudioMasterClockService get clockService => facade.root.masterClockService;

  StudioMasterDspChain get dspChain => facade.root.masterDspChain;

  SchroederReverbEngine get reverbEngine =>
      facade.root.terminalKernel.reverbEngine ?? fallbackReverb;

  BinauralPannerEngine get binauralEngine =>
      facade.root.terminalKernel.spatialEngine ?? fallbackBinaural;

  static Future<List<Float32List>> runConvolutionInIsolate({
    required IrConvolutionProcessor processor,
    required Float32List leftIn,
    required Float32List rightIn,
    required Float32List irSamples,
    required bool normalize,
  }) {
    return Isolate.run(
      () => processor.convolveStereo(
        leftIn,
        rightIn,
        irSamples,
        normalize: normalize,
      ),
    );
  }

  static String requireNonEmptyString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! String || v.trim().isEmpty) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a non-empty string.',
      );
    }
    return v.trim();
  }

  static String? optionalString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    final trimmed = v.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static double requireDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
    }
    return v.toDouble();
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be a number.');
    }
    return v.toDouble();
  }

  static int requireInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! int) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v;
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! int) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v;
  }

  static void requireRange(double value, double min, double max, String key) {
    if (value < min || value > max) {
      throw McpException.invalidParams(
        'Parameter "$key" ($value) must be within [$min, $max].',
      );
    }
  }
}

class DecodedWav {
  final int sampleRate;
  final Float32List left;
  final Float32List right;

  const DecodedWav({
    required this.sampleRate,
    required this.left,
    required this.right,
  });
}
