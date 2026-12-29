import 'dart:ffi';

import 'package:ffi/ffi.dart';

final class _Timespec extends Struct {
  // time_t y long: 64 bits en los sistemas de 64 bits donde corren las pruebas.
  @Int64()
  external int seconds;
  @Int64()
  external int nanoseconds;
}

typedef _ClockGettimeC = Int32 Function(Int32, Pointer<_Timespec>);
typedef _ClockGettime = int Function(int, Pointer<_Timespec>);

// CLOCK_THREAD_CPUTIME_ID según <time.h> de cada sistema; null donde no existe.
final int? _threadClockId = switch (Abi.current()) {
  Abi.linuxX64 || Abi.linuxArm64 || Abi.androidX64 || Abi.androidArm64 => 3,
  Abi.macosX64 || Abi.macosArm64 || Abi.iosX64 || Abi.iosArm64 => 16,
  _ => null,
};

/// Ejecuta [work] y devuelve cuánto trabajó el procesador en este hilo.
///
/// Un límite de velocidad medido con reloj de pared también cuenta el tiempo en
/// que el sistema atiende a otros procesos, y falla con el equipo ocupado. El
/// reloj del hilo no lo cuenta.
///
/// Solo vale para trabajo síncrono en el mismo hilo: lo que haga otro isolate o
/// lo que quede pendiente tras un `await` no se mide (y, tras un `await`, Dart
/// puede continuar en otro hilo del sistema). Donde no hay reloj por hilo se usa
/// el de pared.
Duration threadCpuTime(void Function() work) {
  final clockId = _threadClockId;
  if (clockId == null) {
    final watch = Stopwatch()..start();
    work();
    return watch.elapsed;
  }
  final clockGettime = DynamicLibrary.process()
      .lookupFunction<_ClockGettimeC, _ClockGettime>('clock_gettime');
  final spec = calloc<_Timespec>();
  int nowMicros() {
    if (clockGettime(clockId, spec) != 0) {
      throw StateError('clock_gettime($clockId) falló');
    }
    return spec.ref.seconds * Duration.microsecondsPerSecond +
        spec.ref.nanoseconds ~/ 1000;
  }

  try {
    final start = nowMicros();
    work();
    return Duration(microseconds: nowMicros() - start);
  } finally {
    calloc.free(spec);
  }
}
