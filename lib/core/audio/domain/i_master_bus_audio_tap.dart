import 'dart:typed_data';

/// Contrato puro de dominio para capturar bloques estereo renderizados desde
/// el bus maestro final de un motor de audio nativo o hardware sin acoplar
/// `lib/core/` hacia `lib/features/`.
abstract class IMasterBusAudioTap {
  /// Frecuencia de muestreo del motor en Hz.
  int get sampleRate;

  /// Indica si el backend nativo subyacente se encuentra disponible.
  bool get isNativeAvailable;

  /// Habilita (`true`) o deshabilita (`false`) el volcado del bus maestro
  /// hacia el anillo SPSC lock-free de captura. Retorna `0` en exito.
  int setMasterCaptureEnabled(bool enabled);

  /// Lee hasta [maxFrames] tramas estereo renderizadas del bus maestro hacia
  /// [leftOut] y [rightOut]. Retorna el numero de tramas leidas o `< 0` en error.
  int readMasterCapturePcm(
    Float32List leftOut,
    Float32List rightOut,
    int maxFrames,
  );
}
