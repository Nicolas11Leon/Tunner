import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) {
      return;
    }

    final targetOS = input.config.code.targetOS;
    final isWindows = targetOS == OS.windows;
    final isApple = targetOS == OS.macOS || targetOS == OS.iOS;
    final isAndroid = targetOS == OS.android;

    final dspBuilder = CBuilder.library(
      name: 'tunner_dsp',
      assetName: 'core/audio/infrastructure/tunner_dsp_native.dart',
      sources: const ['native/dsp/tunner_dsp.c', 'native/dsp/tunner_aec.c'],
      includes: const ['native/dsp'],
      std: 'c99',
      libraries: isWindows ? const [] : const ['m'],
      optimizationLevel: OptimizationLevel.o3,
      flags: isWindows
          ? const ['/experimental:c11atomics']
          : const [
              '-ffast-math',
              '-fno-finite-math-only',
              '-fomit-frame-pointer',
            ],
    );
    await dspBuilder.run(input: input, output: output);

    final List<String> engineLibraries;
    final List<String> engineFrameworks;
    if (isWindows) {
      engineLibraries = const [];
      engineFrameworks = const [];
    } else if (isApple) {
      engineLibraries = const ['m', 'pthread'];
      engineFrameworks = const ['CoreFoundation', 'CoreAudio', 'AudioToolbox'];
    } else if (isAndroid) {
      engineLibraries = const ['m', 'dl'];
      engineFrameworks = const [];
    } else {
      engineLibraries = const ['m', 'pthread', 'dl'];
      engineFrameworks = const [];
    }

    final engineBuilder = CBuilder.library(
      name: 'tunner_audio_engine',
      assetName: 'features/audio_synthesizer/data/native_audio_engine_ffi.dart',
      sources: const [
        'native/engine/tunner_audio_engine.c',
        'native/engine/tunner_audio_engine_aec.c',
        'native/engine/tunner_audio_engine_dsp.c',
        'native/engine/tunner_audio_engine_graph.c',
        'native/engine/tunner_audio_engine_mix.c',
        'native/engine/tunner_audio_engine_time_pitch.c',
        'native/engine/tunner_audio_engine_clips.c',
        'native/engine/tunner_audio_engine_resampler.c',
        'native/engine/tunner_audio_engine_devices.c',
        'native/engine/tunner_audio_engine_stream.c',
        'native/engine/tunner_audio_engine_offline.c',
        'native/engine/tunner_sequencer.c',
        'native/engine/tunner_sequencer_tempo.c',
        'native/engine/tunner_sequencer_voice.c',
        'native/engine/tunner_sequencer_render.c',
        'native/engine/tunner_sf2_synth.c',
        'native/engine/tunner_sf2_bank.c',
        'native/engine/tunner_sf2_bank_rt.c',
        'native/engine/tunner_sf2_voice_pool.c',
        'native/engine/tunner_dj_fx.c',
        'native/engine/tunner_dj_beat_fx.c',
        'native/engine/tunner_binaural_panner.c',
        'native/engine/tunner_resampler.c',
        'native/engine/tunner_wsola.c',
        'native/engine/tunner_freeverb.c',
        'native/engine/tunner_convolver.c',
      ],
      includes: const ['native/engine', 'native/engine/third_party'],
      std: 'c11',
      libraries: engineLibraries,
      frameworks: engineFrameworks,
      optimizationLevel: OptimizationLevel.o3,
      // native_toolchain_c only emits its frameworks list for Objective-C.
      // The engine is C, so pass Apple framework linkage to clang explicitly.
      flags: isWindows
          ? const ['/experimental:c11atomics']
          : [
              '-ffast-math',
              '-fno-finite-math-only',
              '-fomit-frame-pointer',
              if (isApple)
                for (final framework in engineFrameworks)
                  '-Wl,-framework,$framework',
            ],
    );
    await engineBuilder.run(input: input, output: output);
  });
}
