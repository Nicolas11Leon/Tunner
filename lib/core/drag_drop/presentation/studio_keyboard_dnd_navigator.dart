import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../design_system/atoms/studio_listenable_builder.dart';
import '../../design_system/studio_design_system.dart';
import '../application/studio_drag_drop_router.dart';
import '../application/studio_drag_session_controller.dart';
import '../application/studio_drop_undo_stack.dart';
import '../domain/studio_drag_payload.dart';
import '../domain/studio_drop_action.dart';

/// Envia un anuncio de accesibilidad al lector de pantalla usando la API
/// no deprecada [SemanticsService.sendAnnouncement].
void announceStudioDndSemantics(
  BuildContext context,
  String message, {
  Assertiveness assertiveness = Assertiveness.polite,
}) {
  final view = View.maybeOf(context);
  if (view == null) return;
  final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;
  unawaited(
    SemanticsService.sendAnnouncement(
      view,
      message,
      textDirection,
      assertiveness: assertiveness,
    ),
  );
}

class _StartKeyboardTransferIntent extends Intent {
  const _StartKeyboardTransferIntent();
}

class _UndoStudioDropIntent extends Intent {
  const _UndoStudioDropIntent();
}

class _RedoStudioDropIntent extends Intent {
  const _RedoStudioDropIntent();
}

/// Navegador de accesibilidad por teclado para transferencia Pick-up & Drop
/// sin raton y atajos globales de Undo/Redo de drops.
///
/// Soporta:
/// - `Ctrl+Shift+M` (o `Cmd+Shift+M`) para iniciar la transferencia del
///   [StudioDragPayload] resuelto por [activePayloadResolver].
/// - Invocacion programatica directa mediante [startKeyboardTransfer].
/// - `Ctrl+Z` para deshacer y `Ctrl+Shift+Z` / `Ctrl+Y` para rehacer sobre
///   [StudioDropUndoStack].
class StudioKeyboardDndNavigator extends StatefulWidget {
  /// Subarbol contenido dentro del alcance de atajos de teclado.
  final Widget child;

  /// Proveedor del payload actualmente enfocado o seleccionado para `Ctrl+Shift+M`.
  final StudioDragPayload? Function()? activePayloadResolver;

  /// Router opcional; si se omite se resuelve desde [Provider].
  final StudioDragDropRouter? router;

  /// Controlador de sesion opcional; si se omite se resuelve desde [Provider].
  final StudioDragSessionController? sessionController;

  /// Pila de undo/redo opcional; si se omite se resuelve desde [Provider].
  final StudioDropUndoStack? undoStack;

  /// Modificador aplicado al evaluar compatibilidad desde el atajo de teclado.
  final StudioDropModifier modifier;

  /// Habilita los atajos `Ctrl+Z` (undo) y `Ctrl+Shift+Z` / `Ctrl+Y` (redo).
  final bool enableUndoRedoShortcuts;

  /// Callback opcional invocado cuando concluye una transferencia iniciada por atajo.
  final ValueChanged<StudioDropExecutionResult?>? onTransferCompleted;

  const StudioKeyboardDndNavigator({
    super.key,
    required this.child,
    this.activePayloadResolver,
    this.router,
    this.sessionController,
    this.undoStack,
    this.modifier = StudioDropModifier.none,
    this.enableUndoRedoShortcuts = true,
    this.onTransferCompleted,
  });

  /// Abre el modal accesible de seleccion de destino para [payload].
  ///
  /// Enumera todos los destinos compatibles devueltos por
  /// [StudioDragDropRouter.compatibleTargetsFor], permite navegar con
  /// `ArrowUp` / `ArrowDown` / `Tab`, confirmar con `Enter` y cancelar con `Escape`.
  static Future<StudioDropExecutionResult?> startKeyboardTransfer(
    BuildContext context,
    StudioDragPayload payload, {
    StudioDragDropRouter? router,
    StudioDragSessionController? sessionController,
    StudioDropUndoStack? undoStack,
    StudioDropModifier modifier = StudioDropModifier.none,
  }) async {
    final resolvedRouter = router ?? _maybeRead<StudioDragDropRouter>(context);
    if (resolvedRouter == null) {
      throw StateError(
        'StudioKeyboardDndNavigator requiere un StudioDragDropRouter en el '
        'arbol de Provider o pasado explicitamente.',
      );
    }

    final resolvedSession =
        sessionController ?? _maybeRead<StudioDragSessionController>(context);
    final resolvedUndoStack =
        undoStack ?? _maybeRead<StudioDropUndoStack>(context);
    final compatibleTargets = resolvedRouter.compatibleTargetsFor(
      payload,
      modifier: modifier,
    );

    resolvedSession?.startDrag(payload, modifier: modifier);

    final pickupMessage = compatibleTargets.isEmpty
        ? 'Elemento recogido: ${payload.title}. No hay destinos compatibles disponibles. Pulsa Escape para cancelar.'
        : 'Elemento recogido: ${payload.title}. ${compatibleTargets.length} destinos compatibles disponibles. Usa flechas o Tab para elegir, Enter para soltar, Escape para cancelar.';
    announceStudioDndSemantics(
      context,
      pickupMessage,
      assertiveness: Assertiveness.assertive,
    );

    final result = await showDialog<StudioDropExecutionResult?>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => _StudioKeyboardDndModal(
        payload: payload,
        compatibleTargets: compatibleTargets,
        router: resolvedRouter,
        sessionController: resolvedSession,
        undoStack: resolvedUndoStack,
        modifier: modifier,
      ),
    );

    if (result == null &&
        resolvedSession != null &&
        resolvedSession.state.isActive) {
      resolvedSession.cancelDrag();
      if (context.mounted) {
        announceStudioDndSemantics(
          context,
          'Transferencia cancelada para ${payload.title}.',
          assertiveness: Assertiveness.polite,
        );
      }
    }

    return result;
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  @override
  State<StudioKeyboardDndNavigator> createState() =>
      _StudioKeyboardDndNavigatorState();
}

class _StudioKeyboardDndNavigatorState
    extends State<StudioKeyboardDndNavigator> {
  Future<void> _handleStartKeyboardTransfer() async {
    final payload = widget.activePayloadResolver?.call();
    if (payload == null) {
      announceStudioDndSemantics(
        context,
        'No hay ningun elemento seleccionado para transferir por teclado.',
      );
      return;
    }

    final result = await StudioKeyboardDndNavigator.startKeyboardTransfer(
      context,
      payload,
      router: widget.router,
      sessionController: widget.sessionController,
      undoStack: widget.undoStack,
      modifier: widget.modifier,
    );
    widget.onTransferCompleted?.call(result);
  }

  Future<void> _handleUndo() async {
    final stack =
        widget.undoStack ??
        StudioKeyboardDndNavigator._maybeRead<StudioDropUndoStack>(context);
    if (stack == null || !stack.canUndo) return;
    final undone = await stack.undo();
    if (undone != null && mounted) {
      announceStudioDndSemantics(
        context,
        'Accion deshecha: ${undone.description}.',
        assertiveness: Assertiveness.assertive,
      );
    }
  }

  Future<void> _handleRedo() async {
    final stack =
        widget.undoStack ??
        StudioKeyboardDndNavigator._maybeRead<StudioDropUndoStack>(context);
    if (stack == null || !stack.canRedo) return;
    final redone = await stack.redo();
    if (redone != null && mounted) {
      announceStudioDndSemantics(
        context,
        'Accion rehecha: ${redone.description}.',
        assertiveness: Assertiveness.assertive,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = <ShortcutActivator, Intent>{
      const SingleActivator(
        LogicalKeyboardKey.keyM,
        control: true,
        shift: true,
      ): const _StartKeyboardTransferIntent(),
      const SingleActivator(LogicalKeyboardKey.keyM, meta: true, shift: true):
          const _StartKeyboardTransferIntent(),
      if (widget.enableUndoRedoShortcuts) ...<ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            const _UndoStudioDropIntent(),
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            const _UndoStudioDropIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): const _RedoStudioDropIntent(),
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            const _RedoStudioDropIntent(),
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            const _RedoStudioDropIntent(),
      },
    };

    return Shortcuts(
      shortcuts: shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          _StartKeyboardTransferIntent:
              CallbackAction<_StartKeyboardTransferIntent>(
                onInvoke: (_) {
                  unawaited(_handleStartKeyboardTransfer());
                  return null;
                },
              ),
          _UndoStudioDropIntent: CallbackAction<_UndoStudioDropIntent>(
            onInvoke: (_) {
              unawaited(_handleUndo());
              return null;
            },
          ),
          _RedoStudioDropIntent: CallbackAction<_RedoStudioDropIntent>(
            onInvoke: (_) {
              unawaited(_handleRedo());
              return null;
            },
          ),
        },
        child: widget.child,
      ),
    );
  }
}

class _StudioKeyboardDndModal extends StatefulWidget {
  final StudioDragPayload payload;
  final List<StudioDropResolution> compatibleTargets;
  final StudioDragDropRouter router;
  final StudioDragSessionController? sessionController;
  final StudioDropUndoStack? undoStack;
  final StudioDropModifier modifier;

  const _StudioKeyboardDndModal({
    required this.payload,
    required this.compatibleTargets,
    required this.router,
    required this.sessionController,
    required this.undoStack,
    required this.modifier,
  });

  @override
  State<_StudioKeyboardDndModal> createState() =>
      _StudioKeyboardDndModalState();
}

class _StudioKeyboardDndModalState extends State<_StudioKeyboardDndModal> {
  final FocusNode _modalFocusNode = FocusNode(
    debugLabel: 'StudioKeyboardDndModalFocus',
  );
  int _selectedIndex = 0;
  bool _isCommitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.compatibleTargets.isNotEmpty) {
      widget.sessionController?.enterTarget(
        widget.compatibleTargets.first.target.targetId,
      );
    }
  }

  @override
  void dispose() {
    _modalFocusNode.dispose();
    super.dispose();
  }

  void _selectIndex(int nextIndex) {
    final count = widget.compatibleTargets.length;
    if (count == 0) return;
    final normalized = ((nextIndex % count) + count) % count;
    if (normalized == _selectedIndex) return;

    setState(() {
      _selectedIndex = normalized;
    });

    final resolution = widget.compatibleTargets[normalized];
    widget.sessionController?.enterTarget(resolution.target.targetId);
    final actionLabel = resolution.primaryAction?.label ?? 'Soltar';
    announceStudioDndSemantics(
      context,
      'Destino ${normalized + 1} de $count: ${resolution.target.label}. Accion: $actionLabel.',
    );
  }

  Future<void> _commitSelectedTarget() async {
    if (_isCommitting || widget.compatibleTargets.isEmpty) return;

    final resolution = widget.compatibleTargets[_selectedIndex];
    setState(() {
      _isCommitting = true;
    });

    final StudioDropExecutionResult result;
    if (widget.sessionController != null) {
      result = await widget.sessionController!.commitDrop(
        targetId: resolution.target.targetId,
        overrideAction: resolution.primaryAction,
      );
    } else {
      result = await widget.router.dispatch(
        widget.payload,
        resolution.target.targetId,
        modifier: widget.modifier,
        overrideAction: resolution.primaryAction,
      );
    }

    if (!mounted) return;

    final announcement = result.success
        ? 'Soltado con exito en ${resolution.target.label}: ${result.message}'
        : 'Error al soltar en ${resolution.target.label}: ${result.message}';
    announceStudioDndSemantics(
      context,
      announcement,
      assertiveness: Assertiveness.assertive,
    );

    Navigator.of(context).pop<StudioDropExecutionResult?>(result);
  }

  void _cancelTransfer() {
    if (_isCommitting) return;
    widget.sessionController?.cancelDrag();
    announceStudioDndSemantics(
      context,
      'Transferencia cancelada para ${widget.payload.title}.',
    );
    Navigator.of(context).pop<StudioDropExecutionResult?>(null);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _cancelTransfer();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowDown) {
      _selectIndex(_selectedIndex + 1);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowUp) {
      _selectIndex(_selectedIndex - 1);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.tab) {
      final shiftPressed = HardwareKeyboard.instance.isShiftPressed;
      _selectIndex(_selectedIndex + (shiftPressed ? -1 : 1));
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      unawaited(_commitSelectedTarget());
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final targets = widget.compatibleTargets;

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label:
          'Navegador de transferencia por teclado para ${widget.payload.title}',
      child: Focus(
        focusNode: _modalFocusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Dialog(
          backgroundColor: tokens.panelBackground,
          surfaceTintColor: tokens.panelBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.borderRadiusLarge),
            side: BorderSide(
              color: tokens.borderFocus,
              width: tokens.borderWidth,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(tokens),
                Container(
                  height: tokens.borderWidth,
                  color: tokens.borderHairline,
                ),
                Flexible(
                  child: targets.isEmpty
                      ? _buildEmptyState(tokens)
                      : _buildTargetList(tokens, targets),
                ),
                Container(
                  height: tokens.borderWidth,
                  color: tokens.borderHairline,
                ),
                _buildFooter(tokens, targets.isNotEmpty),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(StudioDesignTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: tokens.panelHeaderBackground,
      child: Row(
        children: [
          StudioIcon(
            StudioIconId.uiWorkspaceLayout,
            size: 16,
            color: tokens.accentPrimary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Transferir por teclado',
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: 'Cancelar transferencia',
            child: InkWell(
              onTap: _cancelTransfer,
              borderRadius: BorderRadius.circular(tokens.borderRadiusSmall),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: StudioIcon(
                  StudioIconId.uiCloseConfirm,
                  size: 14,
                  color: tokens.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(StudioDesignTokens tokens) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Semantics(
        liveRegion: true,
        label: 'No hay destinos compatibles disponibles',
        child: Text(
          'No hay destinos compatibles registrados para "${widget.payload.title}".',
          style: TextStyle(color: tokens.textSecondary, fontSize: 13),
        ),
      ),
    );
  }

  Widget _buildTargetList(
    StudioDesignTokens tokens,
    List<StudioDropResolution> targets,
  ) {
    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      itemCount: targets.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final resolution = targets[index];
        final isSelected = index == _selectedIndex;
        final action = resolution.primaryAction;
        final actionLabel = action?.label ?? 'Soltar';

        return Semantics(
          button: true,
          selected: isSelected,
          label: '${resolution.target.label}, accion: $actionLabel',
          hint: 'Pulsa Enter para soltar en ${resolution.target.label}',
          child: InkWell(
            key: ValueKey<String>(
              'keyboard_dnd_target_${resolution.target.targetId}',
            ),
            onTap: () {
              _selectIndex(index);
              unawaited(_commitSelectedTarget());
            },
            borderRadius: BorderRadius.circular(tokens.borderRadiusMedium),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? tokens.hoverSurface
                    : tokens.elevatedSurface,
                borderRadius: BorderRadius.circular(tokens.borderRadiusMedium),
                border: Border.all(
                  color: isSelected
                      ? tokens.borderFocus
                      : tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: resolution.requiresTranscode
                          ? tokens.accentWarning
                          : (isSelected
                                ? tokens.accentSuccess
                                : tokens.textMuted),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          resolution.target.label,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 13,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          actionLabel,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isSelected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentPrimary,
                        borderRadius: BorderRadius.circular(
                          tokens.borderRadiusSmall,
                        ),
                      ),
                      child: Text(
                        'Enter',
                        style: TextStyle(
                          color: tokens.textOnAccent,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFooter(StudioDesignTokens tokens, bool hasTargets) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: tokens.panelHeaderBackground,
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Flechas / Tab: elegir  •  Enter: soltar  •  Esc: cancelar',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Cancelar',
            child: TextButton(
              onPressed: _isCommitting ? null : _cancelTransfer,
              style: TextButton.styleFrom(
                foregroundColor: tokens.textSecondary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Cancelar', style: TextStyle(fontSize: 12)),
            ),
          ),
          if (hasTargets) ...[
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: 'Soltar en destino seleccionado',
              child: TextButton(
                onPressed: _isCommitting
                    ? null
                    : () => unawaited(_commitSelectedTarget()),
                style: TextButton.styleFrom(
                  backgroundColor: tokens.accentPrimary,
                  foregroundColor: tokens.textOnAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      tokens.borderRadiusSmall,
                    ),
                  ),
                ),
                child: const Text(
                  'Soltar',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Banner/toast OLED estilizado con [StudioDesignTokens] que escucha
/// [StudioDropUndoStack] para mostrar la ultima operacion de drop reversible
/// con boton `'Deshacer (Ctrl+Z)'` y soporte de rehacer.
class StudioDropUndoToastBanner extends StatefulWidget {
  /// Pila de Undo/Redo a observar; si se omite se resuelve desde [Provider].
  final StudioDropUndoStack? undoStack;

  /// Callback opcional invocado cuando el usuario descarta visualmente el banner.
  final VoidCallback? onDismiss;

  const StudioDropUndoToastBanner({super.key, this.undoStack, this.onDismiss});

  @override
  State<StudioDropUndoToastBanner> createState() =>
      _StudioDropUndoToastBannerState();
}

class _StudioDropUndoToastBannerState extends State<StudioDropUndoToastBanner> {
  String? _dismissedStateKey;

  StudioDropUndoStack? _resolveStack(BuildContext context) {
    if (widget.undoStack != null) return widget.undoStack;
    try {
      return Provider.of<StudioDropUndoStack>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleUndo(StudioDropUndoStack stack) async {
    final undone = await stack.undo();
    if (undone != null && mounted) {
      announceStudioDndSemantics(
        context,
        'Accion deshecha: ${undone.description}.',
        assertiveness: Assertiveness.assertive,
      );
    }
  }

  Future<void> _handleRedo(StudioDropUndoStack stack) async {
    final redone = await stack.redo();
    if (redone != null && mounted) {
      announceStudioDndSemantics(
        context,
        'Accion rehecha: ${redone.description}.',
        assertiveness: Assertiveness.assertive,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final stack = _resolveStack(context);
    if (stack == null) {
      return const SizedBox.shrink();
    }

    return StudioListenableBuilder(
      listenable: stack,
      builder: (context, _) {
        final latestUndo = stack.latestUndoEntry;
        final latestRedo = stack.latestRedoEntry;
        if (latestUndo == null && latestRedo == null) {
          return const SizedBox.shrink();
        }

        final stateKey = latestUndo != null
            ? 'undo:${latestUndo.id}:${stack.undoCount}:${stack.redoCount}'
            : 'redo:${latestRedo!.id}:${stack.undoCount}:${stack.redoCount}';
        if (_dismissedStateKey == stateKey) {
          return const SizedBox.shrink();
        }

        final tokens = StudioThemeScope.tokensOf(context);
        final isUndoAvailable = latestUndo != null && stack.canUndo;
        final isRedoAvailable = latestRedo != null && stack.canRedo;
        final displayDescription = latestUndo != null
            ? latestUndo.description
            : 'Deshecho: ${latestRedo!.description}';

        return Semantics(
          liveRegion: true,
          container: true,
          label: isUndoAvailable
              ? '$displayDescription. Disponible Deshacer con Control Z.'
              : '$displayDescription. Disponible Rehacer.',
          child: Material(
            color: tokens.canvasBackground.withAlpha(0),
            child: Container(
              key: const ValueKey<String>('studio_drop_undo_toast_banner'),
              constraints: const BoxConstraints(maxWidth: 540),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: tokens.panelBackground,
                borderRadius: BorderRadius.circular(tokens.borderRadiusMedium),
                border: Border.all(
                  color: tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isUndoAvailable
                          ? tokens.accentSuccess
                          : tokens.accentSecondary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      displayDescription,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (isUndoAvailable) ...[
                    const SizedBox(width: 12),
                    Semantics(
                      button: true,
                      label: 'Deshacer ultima accion de soltado',
                      child: TextButton(
                        key: const ValueKey<String>(
                          'studio_drop_undo_toast_button',
                        ),
                        onPressed: () => unawaited(_handleUndo(stack)),
                        style: TextButton.styleFrom(
                          backgroundColor: tokens.elevatedSurface,
                          foregroundColor: tokens.accentPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          side: BorderSide(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              tokens.borderRadiusSmall,
                            ),
                          ),
                        ),
                        child: const Text(
                          'Deshacer (Ctrl+Z)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (isRedoAvailable) ...[
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'Rehacer accion de soltado',
                      child: TextButton(
                        key: const ValueKey<String>(
                          'studio_drop_redo_toast_button',
                        ),
                        onPressed: () => unawaited(_handleRedo(stack)),
                        style: TextButton.styleFrom(
                          backgroundColor: tokens.elevatedSurface,
                          foregroundColor: tokens.textSecondary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          side: BorderSide(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              tokens.borderRadiusSmall,
                            ),
                          ),
                        ),
                        child: const Text(
                          'Rehacer',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Semantics(
                    button: true,
                    label: 'Cerrar aviso de deshacer',
                    child: InkWell(
                      key: const ValueKey<String>(
                        'studio_drop_undo_toast_dismiss',
                      ),
                      onTap: () {
                        setState(() {
                          _dismissedStateKey = stateKey;
                        });
                        widget.onDismiss?.call();
                      },
                      borderRadius: BorderRadius.circular(
                        tokens.borderRadiusSmall,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: StudioIcon(
                          StudioIconId.uiCloseConfirm,
                          size: 12,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
