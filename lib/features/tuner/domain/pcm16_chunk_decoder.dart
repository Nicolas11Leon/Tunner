import 'dart:typed_data';

import 'package:tunner/core/music_domain/mcleod_pitch_method.dart';

/// Decodificador PCM 16-bit little-endian con signo hacia `Float64` normalizado,
/// con buffer de trabajo preasignado y reutilizado entre bloques.
///
/// Resuelve dos problemas de la ruta caliente del worker DSP:
///
/// 1. **Sin reservas por bloque.** El buffer de trabajo crece solo cuando llega
///    un bloque mayor que cualquiera anterior; en regimen estacionario no hay
///    asignaciones.
/// 2. **Alineacion a 16 bits sin concatenar.** Un bloque de plataforma puede
///    terminar en un byte impar (lectura de tuberia de `parecord`, PipeWire).
///    Una muestra ocupa 2 bytes, luego el resto de dividir un bloque por 2 es
///    0 o 1: basta conservar como maximo **un byte** pendiente (`_leftover`,
///    memoria $O(1)$) y completar con el primer byte del bloque siguiente la
///    muestra $v = b_{lo} \;|\; (b_{hi} \ll 8)$, en lugar de crear un buffer
///    fusionado de $O(n)$ por cada bloque impar.
///
/// Propiedad de memoria: el `Float64List` devuelto por [decode] es una vista del
/// buffer de trabajo valida **solo hasta la siguiente llamada**. El llamador no
/// debe retenerlo ni enviarlo entre Isolates sin copiarlo.
class Pcm16ChunkDecoder {
  Float64List _scratch;
  int _leftover = -1;

  Pcm16ChunkDecoder({int initialCapacitySamples = 4096})
    : _scratch = Float64List(initialCapacitySamples);

  /// Capacidad actual del buffer de trabajo, en muestras.
  int get capacity => _scratch.length;

  /// Identidad del buffer de trabajo (para verificar la ausencia de reservas).
  Object get scratchIdentity => _scratch;

  /// `true` si hay un byte pendiente de completar una muestra.
  bool get hasLeftoverByte => _leftover >= 0;

  /// Descarta el byte pendiente (por ejemplo al reiniciar la captura).
  void reset() => _leftover = -1;

  /// Decodifica [bytes] y devuelve una vista de las muestras normalizadas.
  Float64List decode(Uint8List bytes) {
    if (bytes.isEmpty) return Float64List.sublistView(_scratch, 0, 0);

    final hasLeft = _leftover >= 0;
    final maxSamples = (bytes.length + (hasLeft ? 1 : 0)) >> 1;
    if (maxSamples > _scratch.length) {
      _scratch = Float64List(maxSamples);
    }

    int written = 0;
    int inputOffset = 0;
    if (hasLeft) {
      int value = _leftover | (bytes[0] << 8);
      if (value >= 0x8000) value -= 0x10000;
      _scratch[0] = value / 32768.0;
      written = 1;
      inputOffset = 1;
      _leftover = -1;
    }

    final remaining = bytes.length - inputOffset;
    final pairBytes = remaining & ~1;
    if (pairBytes > 0) {
      written += McleodPitchMethod.convertPcm16BytesToFloatsInto(
        Uint8List.sublistView(bytes, inputOffset, inputOffset + pairBytes),
        _scratch,
        targetOffset: written,
      );
    }
    if (remaining.isOdd) {
      _leftover = bytes[bytes.length - 1];
    }
    return Float64List.sublistView(_scratch, 0, written);
  }
}
