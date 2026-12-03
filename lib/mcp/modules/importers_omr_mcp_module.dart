import '../../features/universal_importer/data/pdf_score_parser.dart';
import '../../features/universal_importer/domain/vector_omr_engine.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'importers_omr/importers_omr_context.dart';
import 'importers_omr/importers_omr_resources_prompts.dart';
import 'importers_omr/importers_omr_handlers_1.dart';
import 'importers_omr/importers_omr_handlers_2.dart';
import 'importers_omr/importers_omr_tools.dart';

/// MCP feature module exposing universal score ingestion (MusicXML, MXL, MIDI,
/// ABC, PDF Vector OMR, WAV), direct headless Vector OMR geometry processing,
/// offline/frame-based audio transcription, pitch contour analysis, and
/// canonical pitch notation conversion.
///
/// Pure Dart: zero `package:flutter/` or `dart:ui` dependencies.
class ImportersOmrMcpModule implements IMcpFeatureModule {
  final ImportersOmrMcpContext _ctx;

  ImportersOmrMcpModule({
    required TunnerHeadlessFacade facade,
    PdfScoreParser pdfParser = const PdfScoreParser(),
    VectorOmrEngine omrEngine = const VectorOmrEngine(),
  }) : _ctx = ImportersOmrMcpContext(
         facade: facade,
         pdfParser: pdfParser,
         omrEngine: omrEngine,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'importers_omr';

  @override
  void register(McpRegistry registry) {
    final rp = ImportersOmrMcpResourcesPrompts(_ctx);
    final handlers2 = ImportersOmrMcpHandlers2(_ctx);
    final handlers1 = ImportersOmrMcpHandlers1(_ctx, handlers2);
    final tools = ImportersOmrMcpTools(_ctx, handlers1, handlers2);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }

  /// Registers focused audio-to-score transcription tools for `--toolset=composition`.
  void registerCompositionToolset(McpRegistry registry) {
    final handlers2 = ImportersOmrMcpHandlers2(_ctx);
    final handlers1 = ImportersOmrMcpHandlers1(_ctx, handlers2);
    registry.registerTool(handlers1.buildTranscribeAudioTool());
  }
}
