import 'package:flutter/foundation.dart';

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

/// Non-intrusive toast & bounded error history store.
class StudioNotificationCenter extends ChangeNotifier {
  StudioNotificationCenter({this.maxHistory = 50});

  final int maxHistory;
  final List<StudioNoticeEntry> _history = <StudioNoticeEntry>[];
  StudioNoticeEntry? _activeToast;

  List<StudioNoticeEntry> get history =>
      List<StudioNoticeEntry>.unmodifiable(_history);
  StudioNoticeEntry? get activeToast => _activeToast;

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
    notifyListeners();
  }

  void dismissToast() {
    _activeToast = null;
    notifyListeners();
  }
}
