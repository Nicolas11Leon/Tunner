// Tunner modification: enforce bounded document reads. See TUNNER_CHANGES.md.
import '../error/exceptions.dart';
import '../model/indirect_object_table.dart';
import '../model/pdf_constants.dart';
import '../model/pdf_types.dart';
import '../utils/byte_stream.dart';
import '../utils/pdf_read_budget.dart';
import '../utils/random_access_stream.dart';
import '../utils/reader_helper.dart';
import 'object_resolver.dart';
import 'pdf_object_parser.dart';
import 'token_stream.dart';
import 'xref_reader.dart';

class IndirectObjectParser {
  final RandomAccessStream _buffer;
  final Set<int> _reading = {};
  PdfReadBudget? get budget => _buffer.budget;
  late final PDFObjectParser _parser;
  final IndirectObjectTable _objectTable;
  final TokenStream _tokenStream;

  IndirectObjectParser(this._buffer, this._objectTable)
      : _tokenStream = TokenStream(_buffer) {
    _parser = PDFObjectParser(_buffer, this);
  }

  Future<PDFObject> getObjectFor(PDFObjectReference reference) {
    final referee = _objectTable[reference.objectId];
    if (referee != null) {
      return Future.value(referee.object);
    }

    final entry = _objectTable.getObjectReferenceFor(reference.objectId)!;
    return readObjectAt(entry);
  }

  Future<PDFIndirectObject> readObjectAt(
    XRefEntry entry, {
    bool memoryCache = true,
  }) async {
    if (_reading.length >= (budget?.maxDepth ?? 128) ||
        !_reading.add(entry.id)) {
      throw const FormatException(
          'Referencia PDF circular o demasiado profunda.');
    }
    try {
      return await _readObjectAt(entry, memoryCache);
    } finally {
      _reading.remove(entry.id);
    }
  }

  Future<PDFIndirectObject> _readObjectAt(
      XRefEntry entry, bool memoryCache) async {
    final previousPosition = await _buffer.position;
    if (entry.compressedObjectStreamId != null) {
      return _readFromCompressedStream(entry, {});
    }
    await _buffer.seek(entry.offset);

    await ReaderHelper.skipObjectHeader(_tokenStream);
    await ReaderHelper.skipUntilFirstNonWhitespace(_tokenStream);

    final object = await _parser.parse();
    await _buffer.seek(previousPosition);
    final reference = PDFIndirectObject(
      object: object,
      generationNumber: entry.generation,
      objectId: entry.id,
    );
    if (memoryCache) {
      _objectTable.put(entry.id, reference);
    }
    return reference;
  }

  Future<PDFIndirectObject> _readFromCompressedStream(
      XRefEntry entry, Set<int> containers) async {
    if (containers.length >= (budget?.maxDepth ?? 128) ||
        !containers.add(entry.compressedObjectStreamId!)) {
      throw const FormatException(
          'Cadena de contenedores de objetos PDF no válida.');
    }
    final resolver = ObjectResolver(this, _objectTable);

    final compressedContainer =
        _objectTable.getObjectReferenceFor(entry.compressedObjectStreamId!)!;
    final stream =
        (await readObjectAt(compressedContainer)).object as PDFStreamObject;
    if (stream.dictionary[PDFNames.type] != PDFNames.objStm) {
      throw const FormatException('Contenedor de objetos PDF inválido.');
    }

    final streamData = await stream.read(resolver);
    final internalStream = ByteStream(streamData, budget: budget);
    final tokenStream = TokenStream(internalStream);

    final first =
        (await resolver.resolve<PDFNumber>(stream.dictionary[PDFNames.first]))!
            .toInt();

    final n =
        (await resolver.resolve<PDFNumber>(stream.dictionary[PDFNames.n]))!
            .toInt();

    budget?.countCompressedObjects(n);
    if (first < 0 || first > streamData.length || n < 0 || n > first ~/ 3) {
      throw const FormatException('Cabecera de contenedor PDF no válida.');
    }
    final objectNumbers = List<int>.filled(n, 0);
    final addresses = List<int>.filled(n, 0);
    for (var k = 0; k < n; ++k) {
      objectNumbers[k] = await ReaderHelper.readNumber(tokenStream);
      final address = await ReaderHelper.readNumber(tokenStream);
      if (address < 0 || address >= streamData.length - first) {
        throw const FormatException('Dirección de objeto PDF no válida.');
      }
      addresses[k] = address + first;
    }
    PDFObject? returnObject;
    for (var k = 0; k < n; ++k) {
      // A later revision can replace individual members of an old container.
      // Only populate the cache for members still indexed at this location.
      final current = _objectTable.getObjectReferenceFor(objectNumbers[k]);
      if (current?.compressedObjectStreamId != entry.compressedObjectStreamId ||
          current?.offset != k) {
        continue;
      }
      await internalStream.seek(addresses[k]);
      final object = await PDFObjectParser(internalStream, this).parse();
      if (objectNumbers[k] == entry.id) {
        returnObject = object;
      }
      _objectTable.put(
        objectNumbers[k],
        PDFIndirectObject(
          object: object,
          objectId: objectNumbers[k],
          generationNumber: 0,
        ),
      );
    }
    if (returnObject == null) {
      // Could not find the object but this stream is known to extend another
      if (stream.dictionary.has(PDFNames.extend)) {
        return _readFromCompressedStream(
            XRefEntry(
              id: entry.id,
              offset: -1,
              generation: entry.generation,
              free: entry.free,
              compressedObjectStreamId:
                  (stream.dictionary[PDFNames.extend] as PDFObjectReference)
                      .objectId,
            ),
            containers);
      }
      throw const ParseException('Requested object not found');
    }

    final reference = PDFIndirectObject(
      object: returnObject,
      generationNumber: entry.generation,
      objectId: entry.id,
    );
    return reference;
  }
}
