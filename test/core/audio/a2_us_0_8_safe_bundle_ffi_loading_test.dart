import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/ffi/native_dsp_ffi_bridge.dart';

String _platformNativeLibraryFileName() {
  if (Platform.isLinux) return 'libtunner_dsp.so';
  if (Platform.isMacOS) return 'libtunner_dsp.dylib';
  if (Platform.isWindows) return 'tunner_dsp.dll';
  throw UnsupportedError(
    'Plataforma no soportada para pruebas FFI de escritorio',
  );
}

String _resolveBuiltNativeLibraryPath() {
  final root = Directory.current.path;
  final sep = Platform.pathSeparator;
  final fileName = _platformNativeLibraryFileName();
  final direct = '$root${sep}build${sep}native$sep$fileName';
  if (File(direct).existsSync()) {
    return direct;
  }
  if (Platform.isWindows) {
    final releasePath =
        '$root${sep}build${sep}native${sep}Release$sep$fileName';
    if (File(releasePath).existsSync()) {
      return releasePath;
    }
  }
  return direct;
}

String _relativeBuiltNativeLibraryPath() {
  final fileName = _platformNativeLibraryFileName();
  final sep = Platform.pathSeparator;
  final direct = 'build${sep}native$sep$fileName';
  if (File(direct).existsSync()) {
    return direct;
  }
  if (Platform.isWindows) {
    final releasePath = 'build${sep}native${sep}Release$sep$fileName';
    if (File(releasePath).existsSync()) {
      return releasePath;
    }
  }
  return direct;
}

void main() {
  group('A2-US-0.8 Safe Bundle Native FFI Loading', () {
    test(
      'No existe libtunner_dsp.so ni binarios nativos en la raiz del repositorio',
      () {
        final root = Directory.current.path;
        final sep = Platform.pathSeparator;
        expect(File('$root${sep}libtunner_dsp.so').existsSync(), isFalse);
        expect(File('$root${sep}libtunner_dsp.dylib').existsSync(), isFalse);
        expect(File('$root${sep}tunner_dsp.dll').existsSync(), isFalse);
      },
    );

    test(
      'NativeDspFfiBridge() sin customLibraryPath ignora libreria plantada en CWD y cae a fallback Dart',
      () {
        final builtPath = _resolveBuiltNativeLibraryPath();
        final builtFile = File(builtPath);
        expect(
          builtFile.existsSync(),
          isTrue,
          reason:
              'Se requiere compilar build/native con scripts/build_native_dsp.sh antes del test.',
        );

        final fileName = _platformNativeLibraryFileName();
        final plantedFile = File(
          '${Directory.current.path}${Platform.pathSeparator}$fileName',
        );
        final alreadyExisted = plantedFile.existsSync();
        if (!alreadyExisted) {
          builtFile.copySync(plantedFile.path);
        }

        try {
          expect(plantedFile.existsSync(), isTrue);

          final bridge = NativeDspFfiBridge();
          addTearDown(bridge.dispose);

          expect(bridge.isNativeAvailable, isFalse);
          expect(bridge.dynamicLibrary, isNull);
          expect(bridge.engineName, contains('Pure Dart SIMD Fallback'));

          final gainBuffer = Float32List.fromList([1.0, -2.0, 4.0]);
          bridge.applyGain(gainBuffer, 0.5);
          expect(gainBuffer[0], closeTo(0.5, 1e-6));
          expect(gainBuffer[1], closeTo(-1.0, 1e-6));
          expect(gainBuffer[2], closeTo(2.0, 1e-6));
        } finally {
          if (!alreadyExisted && plantedFile.existsSync()) {
            plantedFile.deleteSync();
          }
        }
      },
    );

    test(
      'customLibraryPath relativo o inexistente es rechazado y cae limpiamente a fallback Dart',
      () {
        final relativePath = _relativeBuiltNativeLibraryPath();
        expect(File(relativePath).isAbsolute, isFalse);
        expect(File(relativePath).existsSync(), isTrue);

        final relativeBridge = NativeDspFfiBridge(
          customLibraryPath: relativePath,
        );
        addTearDown(relativeBridge.dispose);
        expect(relativeBridge.isNativeAvailable, isFalse);
        expect(relativeBridge.dynamicLibrary, isNull);
        expect(relativeBridge.engineName, contains('Pure Dart SIMD Fallback'));

        final bareNameBridge = NativeDspFfiBridge(
          customLibraryPath: _platformNativeLibraryFileName(),
        );
        addTearDown(bareNameBridge.dispose);
        expect(bareNameBridge.isNativeAvailable, isFalse);
        expect(bareNameBridge.dynamicLibrary, isNull);

        final emptyPathBridge = NativeDspFfiBridge(customLibraryPath: '');
        addTearDown(emptyPathBridge.dispose);
        expect(emptyPathBridge.isNativeAvailable, isFalse);
        expect(emptyPathBridge.dynamicLibrary, isNull);

        final missingAbsoluteBridge = NativeDspFfiBridge(
          customLibraryPath:
              '${Directory.current.path}${Platform.pathSeparator}build${Platform.pathSeparator}native${Platform.pathSeparator}missing_libtunner_dsp.so',
        );
        addTearDown(missingAbsoluteBridge.dispose);
        expect(missingAbsoluteBridge.isNativeAvailable, isFalse);
        expect(missingAbsoluteBridge.dynamicLibrary, isNull);
      },
    );

    test(
      'customLibraryPath absoluto hacia build/native carga la libreria nativa real y ejecuta DSP',
      () {
        final absolutePath = _resolveBuiltNativeLibraryPath();
        expect(File(absolutePath).isAbsolute, isTrue);
        expect(File(absolutePath).existsSync(), isTrue);

        final bridge = NativeDspFfiBridge(customLibraryPath: absolutePath);

        expect(bridge.isNativeAvailable, isTrue);
        expect(bridge.dynamicLibrary, isNotNull);
        expect(bridge.engineName, contains('Native C/Rust SIMD'));

        final gainBuf = Float32List.fromList([1.0, -0.5, 2.0, 4.0]);
        bridge.applyGain(gainBuf, 0.5);
        expect(gainBuf[0], closeTo(0.5, 1e-5));
        expect(gainBuf[1], closeTo(-0.25, 1e-5));
        expect(gainBuf[2], closeTo(1.0, 1e-5));
        expect(gainBuf[3], closeTo(2.0, 1e-5));

        final sumA = Float32List.fromList([0.25, 0.5, 0.75, 1.0]);
        final sumB = Float32List.fromList([0.75, 0.5, 0.25, 0.0]);
        final sumOut = Float32List(4);
        bridge.vectorSum(sumA, sumB, sumOut);
        for (int i = 0; i < 4; i++) {
          expect(sumOut[i], closeTo(1.0, 1e-5));
        }

        final corrIn = Float32List.fromList([1.0, 1.0, 1.0, 1.0]);
        final corrOut = Float32List(3);
        bridge.autoCorrelate(corrIn, corrOut);
        expect(corrOut[0], closeTo(4.0, 1e-5));
        expect(corrOut[1], closeTo(3.0, 1e-5));
        expect(corrOut[2], closeTo(2.0, 1e-5));

        bridge.dispose();
        expect(bridge.isNativeAvailable, isFalse);
      },
    );
  });
}
