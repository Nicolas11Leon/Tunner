import 'omr_recognition_options.dart';

abstract interface class IOmrRecognitionOptionsStore {
  Future<OmrRecognitionOptions> loadActive();
  Future<void> save(OmrRecognitionOptions options);
}
