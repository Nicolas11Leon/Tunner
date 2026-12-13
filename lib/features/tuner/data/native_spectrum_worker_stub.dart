import 'dart:typed_data';

import '../domain/i_native_spectrum_worker.dart';

INativeSpectrumWorker createNativeSpectrumWorker({String? libraryPath}) =>
    _UnavailableNativeSpectrumWorker();

class _UnavailableNativeSpectrumWorker implements INativeSpectrumWorker {
  @override
  bool get isAvailable => false;
  @override
  int get fftSize => 0;
  @override
  int get sampleRate => 0;
  @override
  int get droppedWindows => 0;
  @override
  int get processingNanoseconds => 0;
  @override
  Float64List get magnitudes => Float64List(0);
  @override
  void configure({required int fftSize, required int sampleRate}) {}
  @override
  bool submit(
    List<double> samples, {
    required int start,
    required int length,
  }) => false;
  @override
  int readLatest() => 0;
  @override
  void dispose() {}
}
