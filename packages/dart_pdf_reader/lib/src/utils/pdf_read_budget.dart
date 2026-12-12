// Tunner modification: bounded decoding and structure accounting.
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Mutable limits shared by a document and all its nested object streams.
class PdfReadBudget {
  final int maxStreamBytes;
  int _remaining;
  final int maxObjects;
  final int maxDepth;
  final int maxRevisions;
  int _entries = 0;
  int _subsections = 0;
  int _compressedObjects = 0;
  int _values = 0;
  final Set<int> _revisions = {};

  PdfReadBudget({
    required this.maxStreamBytes,
    required int maxTotalBytes,
    this.maxObjects = 65536,
    this.maxDepth = 64,
    this.maxRevisions = 128,
  }) : _remaining = maxTotalBytes;

  void countXrefEntries(int count) {
    if (++_subsections > maxObjects ||
        count < 0 ||
        count > maxObjects - _entries) {
      throw const FormatException('Demasiadas entradas en el índice PDF.');
    }
    _entries += count;
  }

  void countCompressedObjects(int count) {
    if (count < 0 || count > maxObjects - _compressedObjects) {
      throw const FormatException('Demasiados objetos comprimidos en el PDF.');
    }
    _compressedObjects += count;
  }

  void countValue(int depth) {
    // A value includes each array member and dictionary value.
    if (++_values > maxObjects * 16 || depth > maxDepth) {
      throw const FormatException(
          'Estructura de objetos PDF demasiado compleja.');
    }
  }

  void visitRevision(int offset) {
    if (_revisions.length >= maxRevisions || !_revisions.add(offset)) {
      throw const FormatException('Cadena de revisiones PDF inválida.');
    }
  }

  Uint8List readRaw(Uint8List raw) {
    if (raw.length > maxStreamBytes) {
      throw const FormatException('Cuota máxima por stream PDF superada.');
    }
    if (raw.length > _remaining) {
      throw const FormatException(
          'Presupuesto acumulado de descompresión PDF superado.');
    }
    _remaining -= raw.length;
    return raw;
  }

  Uint8List inflate(Uint8List raw) {
    // RFC 1950: CMF/FLG header, deflate data and big-endian Adler-32.
    if (raw.length < 7 ||
        raw[0] & 15 != 8 ||
        raw[0] >> 4 > 7 ||
        (raw[0] * 256 + raw[1]) % 31 != 0 ||
        raw[1] & 32 != 0) {
      throw const FormatException('Cabecera FlateDecode no válida.');
    }
    // Huffman lookahead may peek into the trailer. Inflate rewinds full bytes
    // after the end code. Check the resulting boundary before accepting it.
    final input = InputMemoryStream(raw)..setPosition(2);
    final trailerOffset = raw.length - 4;
    final output = _BoundedPdfOutputStream(
        maxStreamBytes: maxStreamBytes, maxRemainingDocumentBytes: _remaining);
    // Provide the sink directly to the RFC 1951 decoder on every platform.
    // Some platform zlib wrappers buffer an entire member before writing.
    final decoder = Inflate.lazy(input, output: output);
    while (decoder.inflateBlock()) {
      if (input.position >= trailerOffset) {
        throw const FormatException('Flujo FlateDecode truncado.');
      }
    }
    final result = output.getBytes();
    final checksum = ByteData.sublistView(raw).getUint32(raw.length - 4);
    if (input.position != trailerOffset || getAdler32(result) != checksum) {
      throw const FormatException('Datos FlateDecode no válidos.');
    }
    _remaining -= result.length;
    return result;
  }
}

/// OutputStream acotado que contabiliza los bytes inflados por chunks
/// y aborta inmediatamente al superar la cuota por stream o del documento.
class _BoundedPdfOutputStream extends OutputStream {
  final int maxStreamBytes;
  final int maxRemainingDocumentBytes;
  final OutputMemoryStream _inner = OutputMemoryStream();
  int _written = 0;

  _BoundedPdfOutputStream({
    required this.maxStreamBytes,
    required this.maxRemainingDocumentBytes,
  }) : super(byteOrder: ByteOrder.littleEndian);

  void _recordBytes(int count) {
    if (count <= 0) return;
    _written += count;
    if (_written > maxStreamBytes) {
      throw FormatException(
          'Stream PDF FlateDecode supera la cuota maxima segura por stream ($maxStreamBytes bytes).');
    }
    if (_written > maxRemainingDocumentBytes) {
      throw FormatException(
          'Presupuesto acumulado de descompresion PDF superado ($maxRemainingDocumentBytes bytes restantes).');
    }
  }

  @override
  int get length => _inner.length;

  @override
  void open() => _inner.open();

  @override
  Future<void> close() => _inner.close();

  @override
  void closeSync() => _inner.closeSync();

  @override
  bool get isOpen => _inner.isOpen;

  @override
  void clear() {
    _written = 0;
    _inner.clear();
  }

  @override
  void flush() => _inner.flush();

  @override
  void writeByte(int value) {
    _recordBytes(1);
    _inner.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _recordBytes(length ?? bytes.length);
    _inner.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _recordBytes(stream.length);
    _inner.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _recordBytes(count);
    _inner.writeBackReference(distance, count);
  }

  @override
  Uint8List subset(int start, [int? end]) => _inner.subset(start, end);

  @override
  Uint8List getBytes() => _inner.getBytes();
}
