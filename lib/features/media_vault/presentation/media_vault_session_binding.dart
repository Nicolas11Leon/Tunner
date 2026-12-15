part of 'media_vault_viewmodel.dart';

extension MediaVaultSessionBinding on MediaVaultViewModel {
  Future<void> _restoreSession() async {
    final recovered = await _sessionRecovery?.load();
    if (recovered == null || _isDisposed || _timelineRevision != 0) return;
    _timelineState = recovered;
    notifyListeners();
  }
}
