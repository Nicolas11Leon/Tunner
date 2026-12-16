import 'dart:typed_data';

/// Optional asynchronous spectrum backend. Methods never wait for a window to
/// finish; a missing snapshot is represented by a zero return from
/// [readLatest]. Implementations own fixed-size scratch until [dispose].
abstract interface class INativeSpectrumWorker {
  bool get isAvailable;
  int get fftSize;
  int get sampleRate;
  int get droppedWindows;
  int get processingNanoseconds;
  Float64List get magnitudes;

  void configure({required int fftSize, required int sampleRate});
  bool submit(List<double> samples, {required int start, required int length});
  int readLatest();
  void dispose();
}
