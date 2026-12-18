import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../domain/dj_action.dart';
import '../../domain/dj_deck_entity.dart';
import '../../domain/dj_hot_cue_bank.dart';
import 'dj_hot_cue_style_dialog.dart';

/// Manejador opcional de soltado Drag & Drop sobre un pad Hot Cue individual.
typedef DjHotCuePadDropHandler =
    Future<StudioDropExecutionResult> Function(
      int slotIndex,
      StudioDragPayload payload,
      StudioDropAction action,
      StudioDropModifier modifier,
    );

/// Eight hot cue pads shared by the console and workstation.
class DjHotCuePadGrid extends StatelessWidget {
  final String deckId;
  final DjDeckEntity deck;
  final Color accentColor;
  final Color inactiveTextColor;
  final Color inactiveBorderColor;
  final DjAction? momentaryLitAction;
  final void Function(int slot) onTriggerHotCue;
  final void Function(int slot) onClearHotCue;
  final void Function(int slot)? onBeginHotCueHold;
  final void Function(int slot)? onEndHotCueHold;
  final void Function(int slot, DjHotCueStyle style)? onEditHotCue;
  final DjHotCuePadDropHandler? onDropOnPad;
  final double verticalPadding;
  final double fontSize;
  final bool compactMinimumSize;

  const DjHotCuePadGrid({
    super.key,
    required this.deckId,
    required this.deck,
    required this.accentColor,
    required this.onTriggerHotCue,
    required this.onClearHotCue,
    this.onBeginHotCueHold,
    this.onEndHotCueHold,
    this.onEditHotCue,
    this.onDropOnPad,
    this.momentaryLitAction,
    this.inactiveTextColor = Colors.white54,
    this.inactiveBorderColor = Colors.white12,
    this.verticalPadding = 6,
    this.fontSize = 10,
    this.compactMinimumSize = true,
  });

  Future<void> _edit(
    BuildContext context,
    int slot,
    DjHotCueStyle style,
  ) async {
    final result = await showDialog<DjHotCueStyle>(
      context: context,
      builder: (_) => DjHotCueStyleDialog(style: style),
    );
    if (result != null) onEditHotCue?.call(slot, result);
  }

  Widget _pad(BuildContext context, int slot) {
    final index = slot - 1;
    final isSet = deck.hotCues.containsKey(slot);
    final style = deck.hotCueStyles[slot] ?? DjHotCueStyle.forSlot(slot);
    final color = isSet ? Color(style.color) : accentColor;
    final actions = deckId == 'A'
        ? DjHotCueActions.deckA
        : DjHotCueActions.deckB;
    final lit = momentaryLitAction == actions[index];
    final slipHoldEnabled =
        deck.isSlipModeActive &&
        isSet &&
        onBeginHotCueHold != null &&
        onEndHotCueHold != null;
    final button = OutlinedButton(
      key: Key('deck_${deckId}_hotcue_$index'),
      onPressed: slipHoldEnabled ? () {} : () => onTriggerHotCue(slot),
      onLongPress: slipHoldEnabled ? null : () => onClearHotCue(slot),
      style: OutlinedButton.styleFrom(
        backgroundColor: lit
            ? color
            : isSet
            ? color.withValues(alpha: 0.3)
            : Colors.transparent,
        side: BorderSide(
          color: isSet || lit ? color : inactiveBorderColor,
          width: lit ? 2 : 1,
        ),
        padding: EdgeInsets.symmetric(vertical: verticalPadding),
        minimumSize: compactMinimumSize ? Size.zero : null,
      ),
      child: Text(
        '$slot',
        style: TextStyle(
          color: lit
              ? Colors.black
              : isSet
              ? color
              : inactiveTextColor,
          fontWeight: FontWeight.bold,
          fontSize: fontSize,
        ),
      ),
    );
    final interactiveButton = slipHoldEnabled
        ? Listener(
            onPointerDown: (_) => onBeginHotCueHold!(slot),
            onPointerUp: (_) => onEndHotCueHold!(slot),
            onPointerCancel: (_) => onEndHotCueHold!(slot),
            child: Focus(
              canRequestFocus: false,
              onKeyEvent: (_, event) {
                final key = event.logicalKey;
                final isActivationKey =
                    key == LogicalKeyboardKey.enter ||
                    key == LogicalKeyboardKey.numpadEnter ||
                    key == LogicalKeyboardKey.space;
                if (!isActivationKey) return KeyEventResult.ignored;
                if (event is KeyDownEvent) {
                  onBeginHotCueHold!(slot);
                  return KeyEventResult.handled;
                }
                if (event is KeyUpEvent) {
                  onEndHotCueHold!(slot);
                  return KeyEventResult.handled;
                }
                if (event is KeyRepeatEvent) {
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: button,
            ),
          )
        : button;
    Widget pad = Tooltip(
      message: isSet
          ? (slipHoldEnabled
                ? '${style.label} · Slip: mantener para preescucha temporal (desactiva Slip para borrar)'
                : '${style.label} · mantener para borrar')
          : 'Hot Cue $slot',
      child: Semantics(
        label: 'Deck $deckId, Hot Cue $slot',
        value: isSet ? style.label : 'Sin asignar',
        button: true,
        child: interactiveButton,
      ),
    );
    if (isSet && onEditHotCue != null) {
      pad = GestureDetector(
        onSecondaryTap: () => _edit(context, slot, style),
        child: pad,
      );
    }
    if (onDropOnPad != null) {
      pad = StudioDropZoneOverlay(
        key: Key('dj_hot_cue_drop_${deckId.toLowerCase()}_$index'),
        descriptor: StudioDropTargetDescriptor(
          targetId: 'dj_hot_cue_${deckId.toLowerCase()}_$index',
          zone: StudioDropTargetZone.djHotCuePad,
          label: 'Hot Cue $slot (Deck $deckId)',
          acceptedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
          },
          metadata: <String, Object?>{'deckId': deckId, 'padIndex': slot},
        ),
        onDrop: (payload, action, modifier) =>
            onDropOnPad!(slot, payload, action, modifier),
        child: pad,
      );
    }
    return Expanded(
      child: Padding(padding: const EdgeInsets.all(2), child: pad),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var row = 0; row < 2; row++)
        Row(
          children: [
            for (var col = 0; col < 4; col++) _pad(context, row * 4 + col + 1),
          ],
        ),
      if (onEditHotCue != null)
        Align(
          alignment: Alignment.centerRight,
          child: PopupMenuButton<int>(
            enabled: deck.hotCues.keys.any((slot) => slot >= 1 && slot <= 8),
            tooltip: 'Editar etiquetas y colores',
            icon: Icon(Icons.edit, size: 16, color: inactiveTextColor),
            onSelected: (slot) => _edit(
              context,
              slot,
              deck.hotCueStyles[slot] ?? DjHotCueStyle.forSlot(slot),
            ),
            itemBuilder: (_) => [
              for (final slot in deck.hotCues.keys.where(
                (s) => s >= 1 && s <= 8,
              ))
                PopupMenuItem(
                  value: slot,
                  child: Text(deck.hotCueStyles[slot]?.label ?? 'Cue $slot'),
                ),
            ],
          ),
        ),
    ],
  );
}
