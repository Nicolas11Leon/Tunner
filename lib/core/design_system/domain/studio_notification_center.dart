enum StudioNoticeSeverity { info, warning, error }

class StudioNoticeEntry {
  const StudioNoticeEntry({
    required this.id,
    required this.message,
    required this.severity,
    required this.timestamp,
  });

  final String id;
  final String message;
  final StudioNoticeSeverity severity;
  final DateTime timestamp;
}

/// Non-intrusive toast & bounded error history store (pure Dart domain).
class StudioNotificationCenter {
  StudioNotificationCenter({this.maxHistory = 50});

  final int maxHistory;
  final List<StudioNoticeEntry> _history = <StudioNoticeEntry>[];
  final List<void Function()> _listeners = <void Function()>[];
  StudioNoticeEntry? _activeToast;

  List<StudioNoticeEntry> get history =>
      List<StudioNoticeEntry>.unmodifiable(_history);
  StudioNoticeEntry? get activeToast => _activeToast;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void push({
    required String message,
    StudioNoticeSeverity severity = StudioNoticeSeverity.info,
  }) {
    final entry = StudioNoticeEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      message: message,
      severity: severity,
      timestamp: DateTime.now(),
    );
    _activeToast = entry;
    _history.insert(0, entry);
    if (_history.length > maxHistory) {
      _history.removeRange(maxHistory, _history.length);
    }
    _notify();
  }

  void dismissToast() {
    _activeToast = null;
    _notify();
  }
}
