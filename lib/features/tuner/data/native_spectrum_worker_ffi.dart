import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../domain/i_native_spectrum_worker.dart';

typedef _CreateNative = Pointer<Void> Function(Int32, Int32);
typedef _CreateDart = Pointer<Void> Function(int, int);
typedef _SubmitNative = Int32 Function(Pointer<Void>, Pointer<Double>, Int32);
typedef _SubmitDart = int Function(Pointer<Void>, Pointer<Double>, int);
typedef _ReadNative =
    Int32 Function(
      Pointer<Void>,
      Pointer<Double>,
      Int32,
      Pointer<Int32>,
      Pointer<Uint64>,
      Pointer<Uint64>,
    );
typedef _ReadDart =
    int Function(
      Pointer<Void>,
      Pointer<Double>,
      int,
      Pointer<Int32>,
      Pointer<Uint64>,
      Pointer<Uint64>,
    );
typedef _DestroyNative = Void Function(Pointer<Void>);
typedef _DestroyDart = void Function(Pointer<Void>);
typedef _CpuTimeNative = Uint64 Function();
typedef _CpuTimeDart = int Function();
typedef _AllocatedBytesNative = Uint64 Function(Pointer<Void>);
typedef _AllocatedBytesDart = int Function(Pointer<Void>);

INativeSpectrumWorker createNativeSpectrumWorker({String? libraryPath}) =>
    NativeSpectrumWorkerFfi(libraryPath: libraryPath);

/// FFI owner for the optional C11 worker. The callback-facing API is bounded:
/// submit copies one complete window into the preallocated SPSC queue and read
/// copies a ready snapshot into a persistent Dart buffer, both without waits.
class NativeSpectrumWorkerFfi implements INativeSpectrumWorker {
  DynamicLibrary? _library;
  Pointer<Void> _worker = nullptr;
  Pointer<Double> _input = nullptr;
  Pointer<Double> _output = nullptr;
  Pointer<Int32> _count = nullptr;
  Pointer<Uint64> _generation = nullptr;
  Pointer<Uint64> _processingNanos = nullptr;
  _CreateDart? _create;
  _SubmitDart? _submit;
  _ReadDart? _read;
  _DestroyDart? _destroy;
  _CpuTimeDart? _processCpuNanoseconds;
  _AllocatedBytesDart? _allocatedBytes;
  Float64List _magnitudes = Float64List(0);
  int _fftSize = 0;
  int _sampleRate = 0;
  int _lastGeneration = 0;
  int _lastProcessingNanos = 0;
  int _dropped = 0;
  bool _disposed = false;

  NativeSpectrumWorkerFfi({String? libraryPath}) {
    try {
      _library = Platform.isIOS
          ? DynamicLibrary.process()
          : DynamicLibrary.open(libraryPath ?? _defaultLibraryPath());
      final lib = _library!;
      _create = lib.lookupFunction<_CreateNative, _CreateDart>(
        'tunner_spectrum_worker_create',
      );
      _submit = lib.lookupFunction<_SubmitNative, _SubmitDart>(
        'tunner_spectrum_worker_submit',
      );
      _read = lib.lookupFunction<_ReadNative, _ReadDart>(
        'tunner_spectrum_worker_read',
      );
      _destroy = lib.lookupFunction<_DestroyNative, _DestroyDart>(
        'tunner_spectrum_worker_destroy',
      );
      _processCpuNanoseconds = lib.lookupFunction<_CpuTimeNative, _CpuTimeDart>(
        'tunner_dsp_process_cpu_nanoseconds',
      );
      _allocatedBytes = lib
          .lookupFunction<_AllocatedBytesNative, _AllocatedBytesDart>(
            'tunner_spectrum_worker_allocated_bytes',
          );
    } catch (_) {
      _library = null;
      _create = null;
      _submit = null;
      _read = null;
      _destroy = null;
      _processCpuNanoseconds = null;
      _allocatedBytes = null;
    }
  }

  static String _defaultLibraryPath() {
    if (Platform.isAndroid) {
      return 'libtunner_dsp.so';
    }
    final exeDir = File(Platform.resolvedExecutable).parent;
    if (Platform.isLinux) {
      return '${exeDir.path}/lib/libtunner_dsp.so';
    }
    if (Platform.isMacOS) {
      return '${exeDir.parent.path}/Frameworks/libtunner_dsp.dylib';
    }
    if (Platform.isWindows) {
      return '${exeDir.path}/tunner_dsp.dll';
    }
    throw UnsupportedError('No native DSP library path for this platform.');
  }

  @override
  bool get isAvailable => !_disposed && _create != null;
  @override
  int get fftSize => _fftSize;
  @override
  int get sampleRate => _sampleRate;
  @override
  int get droppedWindows => _dropped;
  @override
  int get processingNanoseconds => _lastProcessingNanos;
  int get processCpuNanoseconds => _processCpuNanoseconds?.call() ?? 0;
  int get nativeAllocatedBytes =>
      _worker == nullptr ? 0 : _allocatedBytes?.call(_worker) ?? 0;
  @override
  Float64List get magnitudes => _magnitudes;

  @override
  void configure({required int fftSize, required int sampleRate}) {
    if (_disposed ||
        !isAvailable ||
        sampleRate <= 0 ||
        (fftSize != 4096 && fftSize != 8192)) {
      return;
    }
    if (_fftSize == fftSize &&
        _sampleRate == sampleRate &&
        _worker != nullptr) {
      return;
    }
    _releaseWorker();
    final worker = _create!(fftSize, sampleRate);
    if (worker == nullptr) return;
    _worker = worker;
    _fftSize = fftSize;
    _sampleRate = sampleRate;
    _magnitudes = Float64List((fftSize >> 1) + 1);
    _input = calloc<Double>(fftSize);
    _output = calloc<Double>(_magnitudes.length);
    _count = calloc<Int32>();
    _generation = calloc<Uint64>();
    _processingNanos = calloc<Uint64>();
    _lastGeneration = 0;
  }

  @override
  bool submit(List<double> samples, {required int start, required int length}) {
    if (_worker == nullptr ||
        start < 0 ||
        length != _fftSize ||
        start + length > samples.length) {
      return false;
    }
    for (var i = 0; i < length; i++) {
      final value = samples[start + i];
      _input[i] = value.isFinite ? value : 0.0;
    }
    final accepted = _submit!(_worker, _input, length) == 1;
    if (!accepted) _dropped++;
    return accepted;
  }

  @override
  int readLatest() {
    if (_worker == nullptr ||
        _read == null ||
        _read!(
              _worker,
              _output,
              _magnitudes.length,
              _count,
              _generation,
              _processingNanos,
            ) !=
            1) {
      return 0;
    }
    final generation = _generation.value;
    if (generation <= _lastGeneration) return 0;
    _lastGeneration = generation;
    _lastProcessingNanos = _processingNanos.value;
    final count = math.min(_count.value, _magnitudes.length);
    for (var i = 0; i < count; i++) {
      _magnitudes[i] = _output[i];
    }
    return count;
  }

  void _releaseWorker() {
    if (_worker != nullptr) {
      _destroy?.call(_worker);
      _worker = nullptr;
    }
    if (_input != nullptr) calloc.free(_input);
    if (_output != nullptr) calloc.free(_output);
    if (_count != nullptr) calloc.free(_count);
    if (_generation != nullptr) calloc.free(_generation);
    if (_processingNanos != nullptr) calloc.free(_processingNanos);
    _input = nullptr;
    _output = nullptr;
    _count = nullptr;
    _generation = nullptr;
    _processingNanos = nullptr;
    _fftSize = 0;
    _sampleRate = 0;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _releaseWorker();
    _library = null;
    _magnitudes = Float64List(0);
  }
}
