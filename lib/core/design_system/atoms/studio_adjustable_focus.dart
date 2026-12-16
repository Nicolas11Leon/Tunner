import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Keyboard and accessibility behavior for a continuous studio control.
class StudioAdjustableFocus extends StatefulWidget {
  const StudioAdjustableFocus({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.child,
    this.min = 0,
    this.max = 1,
    this.valueFormatter,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String Function(double)? valueFormatter;
  final ValueChanged<double> onChanged;
  final Widget child;

  @override
  State<StudioAdjustableFocus> createState() => _StudioAdjustableFocusState();
}

class _StudioAdjustableFocusState extends State<StudioAdjustableFocus> {
  bool _focused = false;

  // One percent of the control range per arrow press.
  double _next(double direction) =>
      (widget.value + direction * (widget.max - widget.min) / 100).clamp(
        widget.min,
        widget.max,
      );

  void _adjust(double direction) => widget.onChanged(_next(direction));

  String _format(double value) =>
      widget.valueFormatter?.call(value) ?? value.toStringAsFixed(2);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowRight) {
      _adjust(1);
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft) {
      _adjust(-1);
    } else if (key == LogicalKeyboardKey.home) {
      widget.onChanged(widget.min);
    } else if (key == LogicalKeyboardKey.end) {
      widget.onChanged(widget.max);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      descendantsAreFocusable: false,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onKeyEvent: _onKey,
      child: Semantics(
        label: widget.label,
        value: _format(widget.value),
        increasedValue: _format(_next(1)),
        decreasedValue: _format(_next(-1)),
        slider: true,
        onIncrease: widget.value < widget.max ? () => _adjust(1) : null,
        onDecrease: widget.value > widget.min ? () => _adjust(-1) : null,
        excludeSemantics: true,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: _focused
                ? Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  )
                : null,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
