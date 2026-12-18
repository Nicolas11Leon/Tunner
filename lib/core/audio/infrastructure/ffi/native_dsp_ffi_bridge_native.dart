import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../../logging/domain/i_studio_logger.dart';
import '../../domain/ffi/i_native_dsp_bridge.dart';
import '../../domain/ffi/native_dsp_bridge_fallback.dart';

typedef _ApplyGainC = Void Function(Pointer<Float>, Int32, Float);
typedef _ApplyGainDart = void Function(Pointer<Float>, int, double);

typedef _VectorSumC =
    Void Function(Pointer<Float>, Pointer<Float>, Pointer<Float>, Int32);
typedef _VectorSumDart =
    void Function(Pointer<Float>, Pointer<Float>, Pointer<Float>, int);

typedef _AutoCorrelateC =
    Void Function(Pointer<Float>, Int32, Pointer<Float>, Int32);
typedef _AutoCorrelateDart =
    void Function(Pointer<Float>, int, Pointer<Float>, int);

typedef _NsdfFftScratchSizeC = Int32 Function(Int32, Int32);
typedef _NsdfFftScratchSizeDart = int Function(int, int);

typedef _NsdfFftC =
    Int32 Function(
      Pointer<Double>,
      Int32,
      Pointer<Double>,
      Int32,
      Pointer<Double>,
      Int32,
    );
typedef _NsdfFftDart =
    int Function(
      Pointer<Double>,
      int,
      Pointer<Double>,
      int,
      Pointer<Double>,
      int,
    );

typedef _AecNlmsProcessBlockC =
    Int32 Function(
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      Int32,
      Pointer<Float>,
      Pointer<Float>,
      Int32,
      Pointer<Float>,
    );
typedef _AecNlmsProcessBlockDart =
    int Function(
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      int,
      Pointer<Float>,
      Pointer<Float>,
      int,
      Pointer<Float>,
    );

class _NativeScratchPool {
  Pointer<Float>? ptrA;
  int capA = 0;

  Pointer<Float>? ptrB;
  int capB = 0;

  Pointer<Float>? ptrOut;
  int capOut = 0;

  Pointer<Double>? ptrDoubleIn;
  int capDoubleIn = 0;

  Pointer<Double>? ptrDoubleOut;
  int capDoubleOut = 0;

  Pointer<Double>? ptrDoubleScratch;
  int capDoubleScratch = 0;

  Pointer<Float>? ptrAecWeights;
  int capAecWeights = 0;

  Pointer<Float>? ptrAecRefHistory;
  int capAecRefHistory = 0;

  Pointer<Float>? ptrAecState;
  int capAecState = 0;

  void freeAll() {
    if (ptrA != null) {
      calloc.free(ptrA!);
      ptrA = null;
      capA = 0;
    }
    if (ptrB != null) {
      calloc.free(ptrB!);
      ptrB = null;
      capB = 0;
    }
    if (ptrOut != null) {
      calloc.free(ptrOut!);
      ptrOut = null;
      capOut = 0;
    }
    if (ptrDoubleIn != null) {
      calloc.free(ptrDoubleIn!);
      ptrDoubleIn = null;
      capDoubleIn = 0;
    }
    if (ptrDoubleOut != null) {
      calloc.free(ptrDoubleOut!);
      ptrDoubleOut = null;
      capDoubleOut = 0;
    }
    if (ptrDoubleScratch != null) {
      calloc.free(ptrDoubleScratch!);
      ptrDoubleScratch = null;
      capDoubleScratch = 0;
    }
    if (ptrAecWeights != null) {
      calloc.free(ptrAecWeights!);
      ptrAecWeights = null;
      capAecWeights = 0;
    }
    if (ptrAecRefHistory != null) {
      calloc.free(ptrAecRefHistory!);
      ptrAecRefHistory = null;
      capAecRefHistory = 0;
    }
    if (ptrAecState != null) {
      calloc.free(ptrAecState!);
      ptrAecState = null;
      capAecState = 0;
    }
  }
}

/// Implementación de infraestructura para la aceleración DSP nativa mediante `dart:ffi`.
/// Resuelve y enlaza símbolos de bajo nivel en C/C++ (`libtunner_dsp`).
/// Reutiliza un pool de memoria nativa preasignado para evitar sobrecarga de `calloc`/`free`
/// por cada bloque de audio, con liberación determinista vía `dispose()` y respaldo `Finalizer`.
class NativeDspFfiBridge implements INativeDspBridge {
  static final Finalizer<_NativeScratchPool> _finalizer =
      Finalizer<_NativeScratchPool>((pool) => pool.freeAll());

  final INativeDspBridge _fallback;
  final IStudioLogger _logger;
  final _NativeScratchPool _pool = _NativeScratchPool();
  DynamicLibrary? _dylib;
  bool _isNative = false;
  bool _isDisposed = false;
  String _activeEngineName = 'Pure Dart SIMD Fallback';

  _ApplyGainDart? _applyGainNative;
  _VectorSumDart? _vectorSumNative;
  _AutoCorrelateDart? _autoCorrelateNative;
  _NsdfFftScratchSizeDart? _nsdfFftScratchSizeNative;
  _NsdfFftDart? _nsdfFftNative;
  _AecNlmsProcessBlockDart? _aecNlmsNative;

  /// Acceso opcional a la biblioteca dinámica cargada (para depuración o inspección).
  DynamicLibrary? get dynamicLibrary => _dylib;

  NativeDspFfiBridge({
    INativeDspBridge? fallback,
    String? customLibraryPath,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : _fallback = fallback ?? const NativeDspBridgeFallback(),
       _logger = logger {
    _finalizer.attach(this, _pool, detach: this);
    _initDynamicLibrary(customLibraryPath);
  }

  void _initDynamicLibrary(String? customLibraryPath) {
    try {
      String? loadedSource;
      if (customLibraryPath != null) {
        final customFile = File(customLibraryPath);
        if (customLibraryPath.isEmpty ||
            !customFile.isAbsolute ||
            !customFile.existsSync()) {
          throw ArgumentError.value(
            customLibraryPath,
            'customLibraryPath',
            'Debe ser una ruta absoluta existente hacia la biblioteca nativa.',
          );
        }
        _dylib = DynamicLibrary.open(customFile.path);
        loadedSource = customFile.path;
      } else if (Platform.isIOS) {
        _dylib = DynamicLibrary.process();
        loadedSource = 'process';
      } else if (Platform.isAndroid) {
        _dylib = DynamicLibrary.open('libtunner_dsp.so');
        loadedSource = 'libtunner_dsp.so';
      } else {
        final bundlePath = _resolveBundleLibraryPath();
        if (bundlePath == null) {
          throw UnsupportedError(
            'Plataforma no soportada para carga nativa DSP.',
          );
        }
        final bundleFile = File(bundlePath);
        if (!bundleFile.existsSync()) {
          throw StateError(
            'Biblioteca nativa DSP no encontrada en el bundle esperado: $bundlePath',
          );
        }
        _dylib = DynamicLibrary.open(bundleFile.absolute.path);
        loadedSource = bundleFile.path;
      }

      if (_dylib != null) {
        _applyGainNative = _dylib!.lookupFunction<_ApplyGainC, _ApplyGainDart>(
          'tunner_apply_gain',
        );
        _vectorSumNative = _dylib!.lookupFunction<_VectorSumC, _VectorSumDart>(
          'tunner_vector_sum',
        );
        _autoCorrelateNative = _dylib!
            .lookupFunction<_AutoCorrelateC, _AutoCorrelateDart>(
              'tunner_autocorrelate',
            );
        if (_dylib!.providesSymbol('tunner_nsdf_fft_scratch_size') &&
            _dylib!.providesSymbol('tunner_nsdf_fft')) {
          _nsdfFftScratchSizeNative = _dylib!
              .lookupFunction<_NsdfFftScratchSizeC, _NsdfFftScratchSizeDart>(
                'tunner_nsdf_fft_scratch_size',
              );
          _nsdfFftNative = _dylib!.lookupFunction<_NsdfFftC, _NsdfFftDart>(
            'tunner_nsdf_fft',
          );
        }
        if (_dylib!.providesSymbol('tunner_aec_nlms_process_block')) {
          _aecNlmsNative = _dylib!
              .lookupFunction<_AecNlmsProcessBlockC, _AecNlmsProcessBlockDart>(
                'tunner_aec_nlms_process_block',
              );
        }

        _isNative = true;
        _activeEngineName = 'Native C/Rust SIMD ($loadedSource)';
      }
    } catch (e, st) {
      _logger.warning(
        'NativeDspFfiBridge',
        'Libreria nativa DSP no disponible, usando fallback Pure Dart: $e',
        error: e,
        stackTrace: st,
      );
      _dylib = null;
      _applyGainNative = null;
      _vectorSumNative = null;
      _autoCorrelateNative = null;
      _nsdfFftScratchSizeNative = null;
      _nsdfFftNative = null;
      _aecNlmsNative = null;
      _isNative = false;
      _activeEngineName = 'Pure Dart SIMD Fallback (Native dylib not found)';
    }
  }

  /// Resuelve exclusivamente la ruta canonica dentro del bundle del ejecutable.
  /// No consulta el directorio de trabajo actual (CWD) ni busqueda generica en el sistema.
  static String? _resolveBundleLibraryPath() {
    final exeDir = File(Platform.resolvedExecutable).parent;
    final sep = Platform.pathSeparator;
    if (Platform.isLinux) {
      return '${exeDir.path}${sep}lib${sep}libtunner_dsp.so';
    }
    if (Platform.isMacOS) {
      return '${exeDir.parent.path}${sep}Frameworks${sep}libtunner_dsp.dylib';
    }
    if (Platform.isWindows) {
      return '${exeDir.path}${sep}tunner_dsp.dll';
    }
    return null;
  }

  Pointer<Float> _ensureBufferA(int requiredLength) {
    if (_pool.ptrA == null || _pool.capA < requiredLength) {
      if (_pool.ptrA != null) calloc.free(_pool.ptrA!);
      _pool.ptrA = calloc<Float>(requiredLength);
      _pool.capA = requiredLength;
    }
    return _pool.ptrA!;
  }

  Pointer<Float> _ensureBufferB(int requiredLength) {
    if (_pool.ptrB == null || _pool.capB < requiredLength) {
      if (_pool.ptrB != null) calloc.free(_pool.ptrB!);
      _pool.ptrB = calloc<Float>(requiredLength);
      _pool.capB = requiredLength;
    }
    return _pool.ptrB!;
  }

  Pointer<Float> _ensureBufferOut(int requiredLength) {
    if (_pool.ptrOut == null || _pool.capOut < requiredLength) {
      if (_pool.ptrOut != null) calloc.free(_pool.ptrOut!);
      _pool.ptrOut = calloc<Float>(requiredLength);
      _pool.capOut = requiredLength;
    }
    return _pool.ptrOut!;
  }

  Pointer<Double> _ensureDoubleIn(int requiredLength) {
    if (_pool.ptrDoubleIn == null || _pool.capDoubleIn < requiredLength) {
      if (_pool.ptrDoubleIn != null) calloc.free(_pool.ptrDoubleIn!);
      _pool.ptrDoubleIn = calloc<Double>(requiredLength);
      _pool.capDoubleIn = requiredLength;
    }
    return _pool.ptrDoubleIn!;
  }

  Pointer<Double> _ensureDoubleOut(int requiredLength) {
    if (_pool.ptrDoubleOut == null || _pool.capDoubleOut < requiredLength) {
      if (_pool.ptrDoubleOut != null) calloc.free(_pool.ptrDoubleOut!);
      _pool.ptrDoubleOut = calloc<Double>(requiredLength);
      _pool.capDoubleOut = requiredLength;
    }
    return _pool.ptrDoubleOut!;
  }

  Pointer<Double> _ensureDoubleScratch(int requiredLength) {
    if (_pool.ptrDoubleScratch == null ||
        _pool.capDoubleScratch < requiredLength) {
      if (_pool.ptrDoubleScratch != null) calloc.free(_pool.ptrDoubleScratch!);
      _pool.ptrDoubleScratch = calloc<Double>(requiredLength);
      _pool.capDoubleScratch = requiredLength;
    }
    return _pool.ptrDoubleScratch!;
  }

  Pointer<Float> _ensureAecBuffer(
    Pointer<Float>? current,
    int currentCap,
    int requiredLength,
    void Function(Pointer<Float>, int) update,
  ) {
    if (current == null || currentCap < requiredLength) {
      if (current != null) calloc.free(current);
      final next = calloc<Float>(requiredLength);
      update(next, requiredLength);
      return next;
    }
    return current;
  }

  @override
  bool get isNativeAvailable => _isNative && !_isDisposed;

  @override
  String get engineName => _activeEngineName;

  @override
  void applyGain(Float32List buffer, double gain) {
    final fn = _applyGainNative;
    if (_isDisposed || !_isNative || fn == null || buffer.isEmpty) {
      _fallback.applyGain(buffer, gain);
      return;
    }

    final length = buffer.length;
    try {
      final ptr = _ensureBufferA(length);
      final nativeList = ptr.asTypedList(length);
      nativeList.setAll(0, buffer);
      fn(ptr, length, gain);
      buffer.setAll(0, nativeList);
    } catch (e, st) {
      _logger.warning(
        'NativeDspFfiBridge',
        'Fallback applyGain a Pure Dart: $e',
        error: e,
        stackTrace: st,
      );
      _fallback.applyGain(buffer, gain);
    }
  }

  @override
  void vectorSum(Float32List a, Float32List b, Float32List out) {
    final fn = _vectorSumNative;
    final lenAB = a.length < b.length ? a.length : b.length;
    final length = lenAB < out.length ? lenAB : out.length;
    if (_isDisposed || !_isNative || fn == null || length <= 0) {
      _fallback.vectorSum(a, b, out);
      return;
    }

    try {
      final ptrA = _ensureBufferA(length);
      final ptrB = _ensureBufferB(length);
      final ptrOut = _ensureBufferOut(length);
      ptrA.asTypedList(length).setRange(0, length, a);
      ptrB.asTypedList(length).setRange(0, length, b);
      fn(ptrA, ptrB, ptrOut, length);
      out.setRange(0, length, ptrOut.asTypedList(length));
    } catch (e, st) {
      _logger.warning(
        'NativeDspFfiBridge',
        'Fallback vectorSum a Pure Dart: $e',
        error: e,
        stackTrace: st,
      );
      _fallback.vectorSum(a, b, out);
    }
  }

  @override
  void autoCorrelate(Float32List input, Float32List output) {
    final fn = _autoCorrelateNative;
    if (_isDisposed ||
        !_isNative ||
        fn == null ||
        input.isEmpty ||
        output.isEmpty) {
      _fallback.autoCorrelate(input, output);
      return;
    }

    final inLen = input.length;
    final outLen = output.length;
    try {
      final ptrIn = _ensureBufferA(inLen);
      final ptrOut = _ensureBufferOut(outLen);
      ptrIn.asTypedList(inLen).setAll(0, input);
      fn(ptrIn, inLen, ptrOut, outLen);
      output.setAll(0, ptrOut.asTypedList(outLen));
    } catch (e, st) {
      _logger.warning(
        'NativeDspFfiBridge',
        'Fallback autoCorrelate a Pure Dart: $e',
        error: e,
        stackTrace: st,
      );
      _fallback.autoCorrelate(input, output);
    }
  }

  @override
  bool computeNsdf(Float64List input, Float64List nsdfOut, int maxLag) {
    final fn = _nsdfFftNative;
    final scratchSizeFn = _nsdfFftScratchSizeNative;
    if (_isDisposed ||
        !_isNative ||
        fn == null ||
        scratchSizeFn == null ||
        input.length <= 2 ||
        maxLag <= 0) {
      return false;
    }

    final clampedLag = math.min(maxLag, input.length - 2);
    if (clampedLag <= 0 || nsdfOut.length < clampedLag + 1) {
      return false;
    }

    final requiredScratch = scratchSizeFn(input.length, clampedLag);
    if (requiredScratch <= 0) {
      return false;
    }

    try {
      final ptrIn = _ensureDoubleIn(input.length);
      final ptrOut = _ensureDoubleOut(clampedLag + 1);
      final ptrScratch = _ensureDoubleScratch(requiredScratch);
      ptrIn.asTypedList(input.length).setAll(0, input);
      final ok = fn(
        ptrIn,
        input.length,
        ptrOut,
        clampedLag,
        ptrScratch,
        requiredScratch,
      );
      if (ok != 1) {
        return false;
      }
      nsdfOut.setRange(0, clampedLag + 1, ptrOut.asTypedList(clampedLag + 1));
      return true;
    } catch (e, st) {
      _logger.warning(
        'NativeDspFfiBridge',
        'Fallback computeNsdf a Pure Dart: $e',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  @override
  bool processAecNlms({
    required Float32List micIn,
    required Float32List refIn,
    required Float32List out,
    required Float32List weights,
    required Float32List refHistory,
    required Float32List state,
    required int tapCount,
  }) {
    final fn = _aecNlmsNative;
    final len = math.min(micIn.length, math.min(refIn.length, out.length));
    if (_isDisposed ||
        !_isNative ||
        fn == null ||
        len <= 0 ||
        tapCount < 16 ||
        weights.length < tapCount ||
        refHistory.length < tapCount * 2 ||
        state.length < 8) {
      return _fallback.processAecNlms(
        micIn: micIn,
        refIn: refIn,
        out: out,
        weights: weights,
        refHistory: refHistory,
        state: state,
        tapCount: tapCount,
      );
    }
    try {
      final ptrMic = _ensureBufferA(len);
      final ptrRef = _ensureBufferB(len);
      final ptrOut = _ensureBufferOut(len);
      final ptrW = _ensureAecBuffer(
        _pool.ptrAecWeights,
        _pool.capAecWeights,
        tapCount,
        (p, c) {
          _pool.ptrAecWeights = p;
          _pool.capAecWeights = c;
        },
      );
      final ptrHist = _ensureAecBuffer(
        _pool.ptrAecRefHistory,
        _pool.capAecRefHistory,
        tapCount * 2,
        (p, c) {
          _pool.ptrAecRefHistory = p;
          _pool.capAecRefHistory = c;
        },
      );
      final ptrState = _ensureAecBuffer(
        _pool.ptrAecState,
        _pool.capAecState,
        8,
        (p, c) {
          _pool.ptrAecState = p;
          _pool.capAecState = c;
        },
      );
      ptrMic.asTypedList(len).setRange(0, len, micIn);
      ptrRef.asTypedList(len).setRange(0, len, refIn);
      ptrW.asTypedList(tapCount).setRange(0, tapCount, weights);
      ptrHist.asTypedList(tapCount * 2).setRange(0, tapCount * 2, refHistory);
      ptrState.asTypedList(8).setRange(0, 8, state);
      final ok = fn(
        ptrMic,
        ptrRef,
        ptrOut,
        len,
        ptrW,
        ptrHist,
        tapCount,
        ptrState,
      );
      if (ok != 1) return false;
      out.setRange(0, len, ptrOut.asTypedList(len));
      weights.setRange(0, tapCount, ptrW.asTypedList(tapCount));
      refHistory.setRange(0, tapCount * 2, ptrHist.asTypedList(tapCount * 2));
      state.setRange(0, 8, ptrState.asTypedList(8));
      return true;
    } catch (e, st) {
      _logger.warning(
        'NativeDspFfiBridge',
        'Fallback processAecNlms a Pure Dart: $e',
        error: e,
        stackTrace: st,
      );
      return _fallback.processAecNlms(
        micIn: micIn,
        refIn: refIn,
        out: out,
        weights: weights,
        refHistory: refHistory,
        state: state,
        tapCount: tapCount,
      );
    }
  }

  /// Libera determinísticamente los búferes nativos asignados.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _finalizer.detach(this);
    _pool.freeAll();
  }
}
