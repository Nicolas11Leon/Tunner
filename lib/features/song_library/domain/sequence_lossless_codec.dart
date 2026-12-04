import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../sheet_music/domain/score_tree.dart';

/// Compression telemetry returned after encoding a song or PCM buffer.
class SequenceCompressionStats {
  final int originalBytes;
  final int compressedBytes;
  final int predictorOrder;
  final double compressionRatio;

  const SequenceCompressionStats({
    required this.originalBytes,
    required this.compressedBytes,
    required this.predictorOrder,
    required this.compressionRatio,
  });

  Map<String, dynamic> toJson() => {
    'originalBytes': originalBytes,
    'compressedBytes': compressedBytes,
    'predictorOrder': predictorOrder,
    'compressionRatio': compressionRatio,
  };
}

/// Lossless integer PCM16 codec using Newton finite-difference sequence
/// predictors ($\Delta^0, \Delta^1, \Delta^2, \Delta^3$) + ZigZag Varint + ZLib.
///
/// Guarantees bit-exact reconstruction (`decoded[i] == original[i]` for all `i`).
class LinearSequencePcmCodec {
  const LinearSequencePcmCodec._();

  static const List<int> _magic = [0x54, 0x53, 0x45, 0x51]; // 'TSEQ'
  static const int _version = 1;

  /// Encodes [samples] (`Int16List`) losslessly by picking the finite-difference
  /// order $k \in \{0, 1, 2, 3\}$ with lowest residual L1 energy.
  static ({Uint8List bytes, SequenceCompressionStats stats}) encodePcm16(
    Int16List samples, {
    int sampleRate = 44100,
  }) {
    final n = samples.length;
    int bestOrder = 0;
    int bestL1 = 1 << 62;

    for (int k = 0; k <= 3; k++) {
      if (n <= k) continue;
      int l1 = 0;
      for (int i = k; i < n; i++) {
        l1 += _residual(samples, i, k).abs();
      }
      if (l1 < bestL1) {
        bestL1 = l1;
        bestOrder = k;
      }
    }

    final rawBuilder = BytesBuilder(copy: false);
    for (int i = bestOrder; i < n; i++) {
      final r = _residual(samples, i, bestOrder);
      final zz = r >= 0 ? (r * 2) : (-r * 2 - 1);
      _writeVarUint(rawBuilder, zz);
    }

    final compressedPayload = const ZLibEncoder().encode(
      rawBuilder.takeBytes(),
    );
    final header = ByteData(14 + bestOrder * 2);
    for (int i = 0; i < 4; i++) {
      header.setUint8(i, _magic[i]);
    }
    header.setUint8(4, _version);
    header.setUint8(5, bestOrder);
    header.setUint32(6, n, Endian.little);
    header.setUint32(10, sampleRate, Endian.little);
    for (int i = 0; i < bestOrder; i++) {
      header.setInt16(14 + i * 2, samples[i], Endian.little);
    }

    final out = BytesBuilder(copy: false)
      ..add(header.buffer.asUint8List())
      ..add(compressedPayload);
    final resultBytes = out.takeBytes();
    final origBytes = n * 2;
    final ratio = resultBytes.isEmpty ? 0.0 : origBytes / resultBytes.length;

    return (
      bytes: resultBytes,
      stats: SequenceCompressionStats(
        originalBytes: origBytes,
        compressedBytes: resultBytes.length,
        predictorOrder: bestOrder,
        compressionRatio: ratio,
      ),
    );
  }

  /// Decodes a `TSEQ` payload back into the exact original `Int16List`.
  static ({Int16List samples, int sampleRate}) decodePcm16(Uint8List bytes) {
    if (bytes.length < 14) {
      throw const FormatException('Invalid TSEQ stream: header too short.');
    }
    for (int i = 0; i < 4; i++) {
      if (bytes[i] != _magic[i]) {
        throw const FormatException('Invalid TSEQ magic header.');
      }
    }
    final version = bytes[4];
    if (version != _version) {
      throw FormatException('Unsupported TSEQ version: $version');
    }
    final order = bytes[5];
    if (order > 3) {
      throw FormatException('Invalid TSEQ predictor order: $order');
    }

    final header = ByteData.sublistView(bytes, 0, 14 + order * 2);
    final n = header.getUint32(6, Endian.little);
    final sampleRate = header.getUint32(10, Endian.little);
    final out = Int16List(n);

    for (int i = 0; i < order && i < n; i++) {
      out[i] = header.getInt16(14 + i * 2, Endian.little);
    }

    final payload = const ZLibDecoder().decodeBytes(
      bytes.sublist(14 + order * 2),
    );
    int cursor = 0;
    for (int i = order; i < n; i++) {
      final (zz, nextCursor) = _readVarUint(payload, cursor);
      cursor = nextCursor;
      final r = (zz & 1) == 0 ? (zz >> 1) : -((zz >> 1) + 1);
      out[i] = switch (order) {
        0 => r,
        1 => r + out[i - 1],
        2 => r + 2 * out[i - 1] - out[i - 2],
        3 => r + 3 * out[i - 1] - 3 * out[i - 2] + out[i - 3],
        _ => r,
      };
    }

    return (samples: out, sampleRate: sampleRate);
  }

  /// Convenience helper converting normalized `Float32List` PCM (`[-1, 1]`) to `Int16List`.
  static Int16List float32ToInt16(Float32List pcm) {
    final out = Int16List(pcm.length);
    for (int i = 0; i < pcm.length; i++) {
      out[i] = (pcm[i].clamp(-1.0, 1.0) * 32767.0).round().clamp(-32768, 32767);
    }
    return out;
  }

  static int _residual(Int16List x, int i, int k) {
    return switch (k) {
      0 => x[i],
      1 => x[i] - x[i - 1],
      2 => x[i] - 2 * x[i - 1] + x[i - 2],
      3 => x[i] - 3 * x[i - 1] + 3 * x[i - 2] - x[i - 3],
      _ => x[i],
    };
  }

  static void _writeVarUint(BytesBuilder out, int value) {
    var v = value;
    while (v >= 0x80) {
      out.addByte((v & 0x7F) | 0x80);
      v >>= 7;
    }
    out.addByte(v & 0x7F);
  }

  static (int, int) _readVarUint(List<int> data, int start) {
    int result = 0;
    int shift = 0;
    int idx = start;
    while (idx < data.length) {
      final b = data[idx++];
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) return (result, idx);
      shift += 7;
    }
    throw const FormatException('Truncated VarUint in TSEQ stream.');
  }
}

/// Multi-track symbolic song container compressed via motif deduplication,
/// run-length sequence encoding (RLE), and ZLib (`TALX` format).
class AlexandriaSongDocument {
  final String id;
  final String title;
  final String genre;
  final double bpm;
  final List<String> chordProgression;
  final Map<String, List<MeasureEntity>> tracks;

  const AlexandriaSongDocument({
    required this.id,
    required this.title,
    required this.genre,
    required this.bpm,
    required this.chordProgression,
    required this.tracks,
  });

  /// Estimated equivalent 16-bit mono WAV size (44.1 kHz) for ratio comparison.
  int estimatedEquivalentWavBytes({int sampleRate = 44100}) {
    int maxMeasures = 1;
    for (final list in tracks.values) {
      if (list.length > maxMeasures) maxMeasures = list.length;
    }
    final beatsPerMeasure =
        tracks.values.isNotEmpty && tracks.values.first.isNotEmpty
        ? tracks.values.first.first.timeSignature.numerator
        : 4;
    final totalSeconds = (maxMeasures * beatsPerMeasure * 60.0) / bpm;
    return 44 + (totalSeconds * sampleRate * 2).round();
  }
}

/// Symbolic sequence codec (`TALX`) compressing multi-track [MeasureEntity]
/// scores using canonical motif tables + RLE + ZLib with zero symbolic loss.
class SymbolicSequenceCodec {
  const SymbolicSequenceCodec._();

  static const List<int> _magic = [0x54, 0x41, 0x4C, 0x58]; // 'TALX'
  static const int _version = 1;

  /// Encodes an [AlexandriaSongDocument] into compact `.tunner.seq` bytes.
  static ({Uint8List bytes, SequenceCompressionStats stats}) encodeSong(
    AlexandriaSongDocument song,
  ) {
    final motifTable = <Map<String, dynamic>>[];
    final motifIndex = <String, int>{};
    final encodedTracks = <String, List<List<int>>>{};

    for (final entry in song.tracks.entries) {
      final rleRuns = <List<int>>[];
      for (final measure in entry.value) {
        // Canonicalize measure ignoring its sequential index so identical bars deduplicate.
        final canonical = {
          'ts': measure.timeSignature.toString(),
          'ks': measure.keySignatureFifths,
          'notes': measure.notes.map((n) => n.toMap()).toList(),
        };
        final key = jsonEncode(canonical);
        final id = motifIndex.putIfAbsent(key, () {
          final nextId = motifTable.length;
          motifTable.add(canonical);
          return nextId;
        });

        if (rleRuns.isNotEmpty && rleRuns.last[0] == id) {
          rleRuns.last[1] += 1;
        } else {
          rleRuns.add([id, 1]);
        }
      }
      encodedTracks[entry.key] = rleRuns;
    }

    final payloadMap = {
      'id': song.id,
      'title': song.title,
      'genre': song.genre,
      'bpm': song.bpm,
      'chords': song.chordProgression,
      'motifs': motifTable,
      'tracks': encodedTracks,
    };

    final rawJsonBytes = utf8.encode(jsonEncode(payloadMap));
    final compressed = const ZLibEncoder().encode(rawJsonBytes);

    final out = BytesBuilder(copy: false)
      ..add(_magic)
      ..addByte(_version)
      ..add(compressed);
    final resultBytes = out.takeBytes();

    final equivWav = song.estimatedEquivalentWavBytes();
    return (
      bytes: resultBytes,
      stats: SequenceCompressionStats(
        originalBytes: equivWav,
        compressedBytes: resultBytes.length,
        predictorOrder: motifTable.length,
        compressionRatio: resultBytes.isEmpty
            ? 0.0
            : equivWav / resultBytes.length,
      ),
    );
  }

  /// Decodes `.tunner.seq` bytes back into an exact [AlexandriaSongDocument].
  static AlexandriaSongDocument decodeSong(Uint8List bytes) {
    if (bytes.length < 6) {
      throw const FormatException('Invalid TALX stream: too short.');
    }
    for (int i = 0; i < 4; i++) {
      if (bytes[i] != _magic[i]) {
        throw const FormatException('Invalid TALX magic header.');
      }
    }
    if (bytes[4] != _version) {
      throw FormatException('Unsupported TALX version: ${bytes[4]}');
    }

    final jsonStr = utf8.decode(
      const ZLibDecoder().decodeBytes(bytes.sublist(5)),
    );
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    final motifs = (map['motifs'] as List).cast<Map<String, dynamic>>();
    final rawTracks = (map['tracks'] as Map<String, dynamic>);

    final tracks = <String, List<MeasureEntity>>{};
    for (final entry in rawTracks.entries) {
      final runs = (entry.value as List).cast<List<dynamic>>();
      final measures = <MeasureEntity>[];
      int mIdx = 0;
      for (final run in runs) {
        final motifId = (run[0] as num).toInt();
        final count = (run[1] as num).toInt();
        final motif = motifs[motifId];
        final tsParts = (motif['ts'] as String).split('/');
        final ts = TimeSignature(int.parse(tsParts[0]), int.parse(tsParts[1]));
        final ks = (motif['ks'] as num?)?.toInt() ?? 0;
        final notes = (motif['notes'] as List)
            .map((n) => HierarchicalNote.fromMap(n as Map<String, dynamic>))
            .toList(growable: false);

        for (int r = 0; r < count; r++) {
          measures.add(
            MeasureEntity(
              index: mIdx++,
              timeSignature: ts,
              notes: notes,
              keySignatureFifths: ks,
            ),
          );
        }
      }
      tracks[entry.key] = measures;
    }

    return AlexandriaSongDocument(
      id: map['id'] as String,
      title: map['title'] as String,
      genre: map['genre'] as String,
      bpm: (map['bpm'] as num).toDouble(),
      chordProgression: (map['chords'] as List)
          .map((e) => e.toString())
          .toList(),
      tracks: tracks,
    );
  }
}
