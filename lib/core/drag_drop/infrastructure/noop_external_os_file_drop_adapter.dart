import '../domain/i_external_os_file_drop_port.dart';

/// Safe no-op implementation of [IExternalOsFileDropPort] used in tests,
/// headless environments, and platforms without desktop OS file-drop support.
class NoOpExternalOsFileDropAdapter implements IExternalOsFileDropPort {
  const NoOpExternalOsFileDropAdapter();

  @override
  bool get isSupported => false;

  @override
  Stream<ExternalOsDropEvent> get dropStream =>
      const Stream<ExternalOsDropEvent>.empty();

  @override
  Stream<bool> get hoverStream => const Stream<bool>.empty();

  @override
  Future<void> initialize() => Future<void>.value();

  @override
  Future<void> dispose() => Future<void>.value();
}
