import '../../core/audio/domain/reverb/ir_convolution_processor.dart';
import '../../core/channels/domain/studio_patchbay_routing_service.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'core_audio/core_audio_context.dart';
import 'core_audio/core_audio_resources_prompts.dart';
import 'core_audio/core_audio_handlers.dart';
import 'core_audio/core_audio_tools_1.dart';
import 'core_audio/core_audio_tools_2.dart';

/// MCP feature module exposing Core Audio hardware matrix, Master Clock,
/// SIMD/FFI DSP chain, Schroeder Reverb, 3D Binaural Panner, IR Convolution,
/// and the modular Channel Patchbay.
class CoreAudioMcpModule implements IMcpFeatureModule {
  final CoreAudioMcpContext _ctx;

  CoreAudioMcpModule(
    TunnerHeadlessFacade facade, {
    IStudioPatchbayRoutingService? patchbayService,
    IrConvolutionProcessor convolutionProcessor =
        const IrConvolutionProcessor(),
  }) : _ctx = CoreAudioMcpContext(facade, patchbayService: patchbayService);

  TunnerHeadlessFacade get facade => _ctx.facade;
  IStudioPatchbayRoutingService get patchbayService => _ctx.patchbayService;

  @override
  String get moduleName => 'core_audio';

  @override
  void register(McpRegistry registry) {
    final handlers = CoreAudioMcpHandlers(_ctx);
    final rp = CoreAudioMcpResourcesPrompts(_ctx, handlers);
    final tools1 = CoreAudioMcpTools1(_ctx, handlers);
    final tools2 = CoreAudioMcpTools2(_ctx, handlers);
    rp.registerResources(registry);
    tools1.registerToolsPart1(registry);
    tools2.registerToolsPart2(registry);
    rp.registerPrompts(registry);
  }
}
