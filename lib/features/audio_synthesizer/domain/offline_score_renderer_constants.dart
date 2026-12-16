/// Parámetros temporales y de bloque conservados del renderer offline.
///
/// El tamaño del bloque está expresado en frames; las duraciones en segundos.
/// El bloque de 1024 frames limita el buffer de trabajo; a 44.1 kHz representa
/// 23.22 ms por llamada y no cambia las posiciones temporales de los eventos.
/// El piso de 20 ms evita eventos con cero frames después del redondeo a la tasa
/// de muestreo. Las grace notes conservan 50 ms como duración breve audible.
abstract final class OfflineScoreRendererConstants {
  static const int renderBlockFrames = 1024;
  static const double minimumEventDurationSeconds = 0.02;
  static const double graceNoteDurationSeconds = 0.05;
}
