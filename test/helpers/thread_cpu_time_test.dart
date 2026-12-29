import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'thread_cpu_time.dart';

void main() {
  // Dormir no gasta procesador y trabajar sí. Ninguna de las dos afirmaciones
  // empeora con el equipo cargado: la carga alarga el reloj de pared, no el
  // trabajo del hilo.
  test(
    'threadCpuTime cuenta el trabajo del hilo, no la espera',
    () {
      final asleep = threadCpuTime(
        () => sleep(const Duration(milliseconds: 300)),
      );
      // Entrar y salir de sleep cuesta microsegundos; 100 ms es un tercio de la
      // espera y deja margen a una pausa del recolector.
      expect(asleep, lessThan(const Duration(milliseconds: 100)));

      var sum = 0;
      final busy = threadCpuTime(() {
        // Trabaja hasta 200 ms de reloj de pared: no depende de la velocidad.
        final watch = Stopwatch()..start();
        while (watch.elapsedMilliseconds < 200) {
          sum++;
        }
      });
      expect(sum, greaterThan(0));
      // Con ocho procesos por hilo aún le tocan unos 25 ms de los 200.
      expect(busy, greaterThan(const Duration(milliseconds: 5)));
    },
    // Sin reloj por hilo la ayuda usa el de pared, y dormir cuenta.
    testOn: 'linux || mac-os',
  );
}
