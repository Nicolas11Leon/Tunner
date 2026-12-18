import 'dart:convert';

enum StudioShortcutAction {
  playPause,
  cueDeckA,
  cueDeckB,
  toggleLoop,
  nextWorkspace,
  prevWorkspace,
}

class KeyBindingSpec {
  const KeyBindingSpec({
    required this.keyLabel,
    this.ctrl = false,
    this.shift = false,
    this.alt = false,
  });

  final String keyLabel;
  final bool ctrl;
  final bool shift;
  final bool alt;

  String get signature =>
      '${ctrl ? 'Ctrl+' : ''}${shift ? 'Shift+' : ''}${alt ? 'Alt+' : ''}${keyLabel.toUpperCase()}';

  Map<String, dynamic> toJson() => {
    'key': keyLabel,
    'ctrl': ctrl,
    'shift': shift,
    'alt': alt,
  };

  factory KeyBindingSpec.fromJson(Map<String, dynamic> json) => KeyBindingSpec(
    keyLabel: json['key'] as String,
    ctrl: json['ctrl'] as bool? ?? false,
    shift: json['shift'] as bool? ?? false,
    alt: json['alt'] as bool? ?? false,
  );
}

/// Global keyboard shortcut registry with conflict detection and JSON
/// persistence.
class GlobalShortcutRegistry {
  GlobalShortcutRegistry({Map<StudioShortcutAction, KeyBindingSpec>? initial})
    : _bindings = Map<StudioShortcutAction, KeyBindingSpec>.from(
        initial ?? _defaults,
      );

  static const Map<StudioShortcutAction, KeyBindingSpec> _defaults = {
    StudioShortcutAction.playPause: KeyBindingSpec(keyLabel: 'SPACE'),
    StudioShortcutAction.cueDeckA: KeyBindingSpec(keyLabel: 'Q'),
    StudioShortcutAction.cueDeckB: KeyBindingSpec(keyLabel: 'P'),
    StudioShortcutAction.toggleLoop: KeyBindingSpec(keyLabel: 'L', ctrl: true),
    StudioShortcutAction.nextWorkspace: KeyBindingSpec(
      keyLabel: 'TAB',
      ctrl: true,
    ),
    StudioShortcutAction.prevWorkspace: KeyBindingSpec(
      keyLabel: 'TAB',
      ctrl: true,
      shift: true,
    ),
  };

  final Map<StudioShortcutAction, KeyBindingSpec> _bindings;

  KeyBindingSpec bindingFor(StudioShortcutAction action) => _bindings[action]!;

  StudioShortcutAction? findConflict(
    StudioShortcutAction targetAction,
    KeyBindingSpec candidate,
  ) {
    final sig = candidate.signature;
    for (final entry in _bindings.entries) {
      if (entry.key != targetAction && entry.value.signature == sig) {
        return entry.key;
      }
    }
    return null;
  }

  /// Assigns [candidate] if no conflict exists; returns conflicting action
  /// otherwise.
  StudioShortcutAction? tryReassign(
    StudioShortcutAction action,
    KeyBindingSpec candidate,
  ) {
    final conflict = findConflict(action, candidate);
    if (conflict != null) return conflict;
    _bindings[action] = candidate;
    return null;
  }

  String toJsonString() => jsonEncode({
    for (final e in _bindings.entries) e.key.name: e.value.toJson(),
  });

  factory GlobalShortcutRegistry.fromJsonString(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final map = <StudioShortcutAction, KeyBindingSpec>{};
    for (final action in StudioShortcutAction.values) {
      final entry = decoded[action.name] as Map<String, dynamic>?;
      map[action] = entry != null
          ? KeyBindingSpec.fromJson(entry)
          : _defaults[action]!;
    }
    return GlobalShortcutRegistry(initial: map);
  }
}
