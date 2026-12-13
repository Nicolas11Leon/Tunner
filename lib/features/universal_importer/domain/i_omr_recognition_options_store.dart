import 'omr_recognition_options.dart';

abstract interface class IOmrRecognitionOptionsStore {
  Future<OmrRecognitionOptions> loadActive();
  Future<void> save(OmrRecognitionOptions options);
}

/// Lightweight fallback for view models created outside the app composition root.
/// Production persistence is provided by the data-layer JSON adapter.
class InMemoryOmrRecognitionOptionsStore
    implements IOmrRecognitionOptionsStore {
  OmrRecognitionOptions _options = const OmrRecognitionOptions();

  @override
  Future<OmrRecognitionOptions> loadActive() async => _options;

  @override
  Future<void> save(OmrRecognitionOptions options) async {
    _options = options.sanitized();
  }
}
