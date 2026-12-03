import '../../core/audio/domain/canonical_wav_codec.dart';
import '../../features/chord_analyzer/domain/polyphonic_chord_recognizer.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'harmony_chords/harmony_chords_context.dart';
import 'harmony_chords/harmony_chords_resources_prompts.dart';
import 'harmony_chords/harmony_chords_handlers.dart';
import 'harmony_chords/harmony_chords_tools.dart';

/// MCP feature module exposing polyphonic chord recognition, multi-tone voicing
/// decomposition, Just Intonation (JI) harmonic analysis, beat-frequency
/// diagnostics, and JI reference chord synthesis.
class HarmonyChordsMcpModule implements IMcpFeatureModule {
  final HarmonyChordsMcpContext _ctx;

  HarmonyChordsMcpModule(
    TunnerHeadlessFacade facade, {
    CanonicalWavCodec? wavCodec,
    PolyphonicChordRecognizer? statefulRecognizer,
  }) : _ctx = HarmonyChordsMcpContext(
         facade,
         wavCodec: wavCodec,
         statefulRecognizer: statefulRecognizer,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'harmony_chords';

  @override
  void register(McpRegistry registry) {
    final handlers = HarmonyChordsMcpHandlers(_ctx);
    final rp = HarmonyChordsMcpResourcesPrompts(_ctx, handlers);
    final tools = HarmonyChordsMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
