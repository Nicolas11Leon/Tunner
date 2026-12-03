import '../../features/audio_synthesizer/data/soundfont_synthesizer_service.dart';
import '../../features/audio_synthesizer/domain/stem_audio_synthesizer.dart';
import '../../features/drone/domain/harmonic_drone_synthesizer.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'synth_drone/synth_drone_context.dart';
import 'synth_drone/synth_drone_resources_prompts.dart';
import 'synth_drone/synth_drone_handlers_1.dart';
import 'synth_drone/synth_drone_handlers_2.dart';
import 'synth_drone/synth_drone_tools.dart';

/// MCP feature module exposing Pure Dart offline audio synthesis, SoundFont2
/// (.sf2) inspection and rendering, polyphonic chord rendering, stem/MIDI
/// export, and seamless harmonic drone generation.
class SynthDroneMcpModule implements IMcpFeatureModule {
  static const int maxSynthMeasuresCap =
      SynthDroneMcpContext.maxSynthMeasuresCap;

  final SynthDroneMcpContext _ctx;

  SynthDroneMcpModule(
    TunnerHeadlessFacade facade, {
    SoundFontSynthesizerService? soundFontService,
    StemAudioSynthesizer? stemSynthesizer,
    HarmonicDroneSynthesizer? droneSynthesizer,
  }) : _ctx = SynthDroneMcpContext(
         facade,
         soundFontService: soundFontService,
         stemSynthesizer: stemSynthesizer,
         droneSynthesizer: droneSynthesizer,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'synth_drone';

  @override
  void register(McpRegistry registry) {
    final rp = SynthDroneMcpResourcesPrompts(_ctx);
    final handlers1 = SynthDroneMcpHandlers1(_ctx);
    final handlers2 = SynthDroneMcpHandlers2(_ctx);
    final tools = SynthDroneMcpTools(_ctx, handlers1, handlers2);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
