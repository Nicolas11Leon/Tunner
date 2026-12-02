import 'package:native_assets_cli/native_assets_cli.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> args) async {
  await build(args, (config, output) async {
    final builder = CBuilder.library(
      name: 'tunner_dsp',
      assetName: 'tunner_dsp.dart',
      sources: ['native/dsp/tunner_dsp.c'],
    );
    await builder.run(
      config: config,
      output: output,
    );
  });
}
