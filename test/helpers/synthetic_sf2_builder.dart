import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Construye un archivo SoundFont 2 sintetico minimo (1 preset, 1 instrumento,
/// 1 muestra) con [samples] como chunk `smpl` PCM 16-bit little-endian.
Uint8List buildSyntheticSf2Bytes({
  required String bankName,
  required String presetName,
  required int patch,
  required Int16List samples,
}) {
  void writeFourCC(BytesBuilder b, String tag) {
    final codes = ascii.encode(tag.padRight(4).substring(0, 4));
    b.add(codes);
  }

  void writeUint32(BytesBuilder b, int val) {
    final d = ByteData(4)..setUint32(0, val, Endian.little);
    b.add(d.buffer.asUint8List());
  }

  void writeUint16(BytesBuilder b, int val) {
    final d = ByteData(2)..setUint16(0, val, Endian.little);
    b.add(d.buffer.asUint8List());
  }

  void writeFixed20(BytesBuilder b, String s) {
    final out = Uint8List(20);
    final raw = ascii.encode(s);
    final len = math.min(raw.length, 19);
    out.setRange(0, len, raw);
    b.add(out);
  }

  Uint8List makeChunk(String tag, Uint8List payload) {
    final b = BytesBuilder(copy: false);
    writeFourCC(b, tag);
    writeUint32(b, payload.length);
    b.add(payload);
    if (payload.length.isOdd) b.addByte(0);
    return b.takeBytes();
  }

  Uint8List makeList(String listType, List<Uint8List> subChunks) {
    final inner = BytesBuilder(copy: false);
    writeFourCC(inner, listType);
    for (final c in subChunks) {
      inner.add(c);
    }
    return makeChunk('LIST', inner.takeBytes());
  }

  // INFO
  final nameRaw = Uint8List.fromList([...ascii.encode(bankName), 0]);
  final infoList = makeList('INFO', [makeChunk('INAM', nameRaw)]);

  // sdta/smpl (little endian 16-bit PCM)
  final smplBytes = Uint8List(samples.length * 2);
  final smplData = ByteData.sublistView(smplBytes);
  for (int i = 0; i < samples.length; i++) {
    smplData.setInt16(i * 2, samples[i], Endian.little);
  }
  final sdtaList = makeList('sdta', [makeChunk('smpl', smplBytes)]);

  // pdta chunks (minimal valid 1 preset -> 1 inst -> 1 sample + EOP/EOI/EOS)
  final phdr = BytesBuilder();
  writeFixed20(phdr, presetName);
  writeUint16(phdr, patch);
  writeUint16(phdr, 0); // bank
  writeUint16(phdr, 0); // bagNdx
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);
  // EOP
  writeFixed20(phdr, 'EOP');
  writeUint16(phdr, 0);
  writeUint16(phdr, 0);
  writeUint16(phdr, 1);
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);
  writeUint32(phdr, 0);

  final pbag = BytesBuilder();
  writeUint16(pbag, 0);
  writeUint16(pbag, 0);
  writeUint16(pbag, 1);
  writeUint16(pbag, 0);

  final pgen = BytesBuilder();
  writeUint16(pgen, 41); // instrument
  writeUint16(pgen, 0);

  final inst = BytesBuilder();
  writeFixed20(inst, 'Inst0');
  writeUint16(inst, 0);
  writeFixed20(inst, 'EOI');
  writeUint16(inst, 1);

  final ibag = BytesBuilder();
  writeUint16(ibag, 0);
  writeUint16(ibag, 0);
  writeUint16(ibag, 1);
  writeUint16(ibag, 0);

  final igen = BytesBuilder();
  writeUint16(igen, 53); // sampleID
  writeUint16(igen, 0);

  final shdr = BytesBuilder();
  writeFixed20(shdr, 'Sample0');
  writeUint32(shdr, 0);
  writeUint32(shdr, samples.length);
  writeUint32(shdr, 0);
  writeUint32(shdr, samples.length);
  writeUint32(shdr, 44100);
  shdr.addByte(60); // originalPitch
  shdr.addByte(0); // pitchCorrection
  writeUint16(shdr, 0);
  writeUint16(shdr, 1);
  // EOS
  writeFixed20(shdr, 'EOS');
  for (int i = 0; i < 26; i++) {
    shdr.addByte(0);
  }

  final pdtaList = makeList('pdta', [
    makeChunk('phdr', phdr.takeBytes()),
    makeChunk('pbag', pbag.takeBytes()),
    makeChunk('pgen', pgen.takeBytes()),
    makeChunk('inst', inst.takeBytes()),
    makeChunk('ibag', ibag.takeBytes()),
    makeChunk('igen', igen.takeBytes()),
    makeChunk('shdr', shdr.takeBytes()),
  ]);

  final riffBody = BytesBuilder(copy: false);
  writeFourCC(riffBody, 'sfbk');
  riffBody.add(infoList);
  riffBody.add(sdtaList);
  riffBody.add(pdtaList);
  return makeChunk('RIFF', riffBody.takeBytes());
}
