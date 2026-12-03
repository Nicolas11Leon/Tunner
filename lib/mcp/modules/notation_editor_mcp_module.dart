import '../../features/score_editor/domain/score_editor_domain.dart';
import '../../features/universal_importer/domain/canonical_abc_exporter.dart';
import '../../features/universal_importer/domain/canonical_midi_exporter.dart';
import '../../features/universal_importer/domain/canonical_musicxml_exporter.dart';
import '../../features/universal_importer/domain/canonical_pdf_exporter.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'notation_editor/notation_editor_context.dart';
import 'notation_editor/notation_editor_resources_prompts.dart';
import 'notation_editor/notation_handlers_editing.dart';
import 'notation_editor/notation_handlers_measure_ops.dart';
import 'notation_editor/notation_handlers_playback_export.dart';
import 'notation_editor/notation_handlers_project.dart';
import 'notation_editor/notation_tools_core.dart';
import 'notation_editor/notation_tools_ergonomic.dart';

/// MCP feature module exposing polyphonic score composition, editing,
/// validation, quantization, transposition, undo/redo history, note preview,
/// and canonical multi-format export (MusicXML, MIDI Format 0/1, ABC, PDF SMuFL).
///
/// Pure Dart: zero `package:flutter/` or `dart:ui` dependencies.
class NotationEditorMcpModule implements IMcpFeatureModule {
  static const int maxScoreMeasuresCap =
      NotationEditorMcpContext.maxScoreMeasuresCap;
  static const int defaultActiveScorePageLimit =
      NotationEditorMcpContext.defaultActiveScorePageLimit;
  static const int maxActiveScorePageLimit =
      NotationEditorMcpContext.maxActiveScorePageLimit;

  final NotationEditorMcpContext _ctx;

  NotationEditorMcpModule({
    required TunnerHeadlessFacade facade,
    ScoreEditorOperations operations = const ScoreEditorOperations(),
    @Deprecated(
      'Undo/redo history is now managed centrally by facade.scoreSession.',
    )
    // ignore: avoid_unused_constructor_parameters
    ScoreUndoRedoHistory? history,
    CanonicalMusicXmlExporter musicXmlExporter =
        const CanonicalMusicXmlExporter(),
    CanonicalMidiExporter midiExporter = const CanonicalMidiExporter(),
    CanonicalAbcExporter abcExporter = const CanonicalAbcExporter(),
    CanonicalPdfExporter pdfExporter = const CanonicalPdfExporter(),
  }) : _ctx = NotationEditorMcpContext(
         facade: facade,
         operations: operations,
         history: history,
         midiExporter: midiExporter,
         abcExporter: abcExporter,
         pdfExporter: pdfExporter,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'notation_editor';

  @override
  void register(McpRegistry registry) {
    final rp = NotationEditorMcpResourcesPrompts(_ctx);
    final handlers1 = NotationEditorMcpHandlers1(_ctx);
    final handlers2 = NotationEditorMcpHandlers2(_ctx);
    final handlers3 = NotationEditorMcpHandlers3(_ctx);
    final handlers4 = NotationEditorMcpHandlers4(_ctx);
    final tools2 = NotationEditorMcpTools2(
      _ctx,
      handlers1,
      handlers2,
      handlers3,
      handlers4,
    );
    final tools1 = NotationEditorMcpTools1(
      tools2,
      _ctx,
      handlers1,
      handlers2,
      handlers3,
      handlers4,
    );
    rp.registerResources(registry);
    tools1.registerTools(registry);
    rp.registerPrompts(registry);
  }

  /// Registers only the focused composition resources and tools for
  /// `--toolset=composition`.
  void registerCompositionToolset(McpRegistry registry) {
    final rp = NotationEditorMcpResourcesPrompts(_ctx);
    final handlers1 = NotationEditorMcpHandlers1(_ctx);
    final handlers2 = NotationEditorMcpHandlers2(_ctx);
    final handlers3 = NotationEditorMcpHandlers3(_ctx);
    final handlers4 = NotationEditorMcpHandlers4(_ctx);
    final tools2 = NotationEditorMcpTools2(
      _ctx,
      handlers1,
      handlers2,
      handlers3,
      handlers4,
    );
    rp.registerCompositionResources(registry);
    tools2.registerErgonomicCompositionTools(registry);
    registry.registerTool(tools2.buildGetMeasureTool());
    registry.registerTool(tools2.buildTransposeTool());
    registry.registerTool(tools2.buildValidateTool());
    registry.registerTool(tools2.buildQueryTool());
    registry.registerTool(tools2.buildRenderTool());
    registry.registerTool(tools2.buildUndoTool());
    registry.registerTool(tools2.buildRedoTool());
    registry.registerTool(tools2.buildExportMusicXmlTool());
    registry.registerTool(tools2.buildExportMidiTool());
    registry.registerTool(tools2.buildExportAbcTool());
    registry.registerTool(tools2.buildExportPdfTool());
    rp.registerPrompts(registry);
  }
}
