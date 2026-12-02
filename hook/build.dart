import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) {
      return;
    }

    final isWindows = input.config.code.targetOS == OS.windows;
    final builder = CBuilder.library(
      name: 'tunner_dsp',
      assetName:
          'package:tunner/core/audio/infrastructure/tunner_dsp_native.dart',
      sources: const ['native/dsp/tunner_dsp.c'],
      includes: const ['native/dsp'],
      std: 'c99',
      libraries: isWindows ? const [] : const ['m'],
    );
    await builder.run(input: input, output: output);
  });
}
