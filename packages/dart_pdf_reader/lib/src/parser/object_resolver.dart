// Tunner modification: enforce bounded document reads. See TUNNER_CHANGES.md.
import '../model/indirect_object_table.dart';
import '../utils/pdf_read_budget.dart';
import '../model/pdf_types.dart';
import 'indirect_object_parser.dart';

/// Helper to resolve indirect objects to their actual object.
class ObjectResolver {
  final IndirectObjectParser _indirectObjectParser;
  final IndirectObjectTable _indirectObjectTable;
  final bool _cacheResolvedObjects;
  PdfReadBudget? get budget => _indirectObjectParser.budget;

  ObjectResolver(
    this._indirectObjectParser,
    this._indirectObjectTable, {
    /// Hint indicating if resolved objects should be cached.
    /// This is useful when the same object is resolved multiple times.
    /// Default is `true`.
    /// Note: This is only a hint
    bool cacheResolvedObjects = true,
  }) : _cacheResolvedObjects = cacheResolvedObjects;

  /// Resolves the given object to its actual object, reading it from the document
  /// if necessary.
  Future<T?> resolve<T extends PDFObject>(PDFObject? toResolve) async {
    final visited = <int>{};
    while (toResolve is PDFIndirectObject || toResolve is PDFObjectReference) {
      if (toResolve is PDFIndirectObject) {
        toResolve = toResolve.object;
      } else {
        final id = (toResolve as PDFObjectReference).objectId;
        if (visited.length >= (budget?.maxDepth ?? 128) || !visited.add(id)) {
          throw const FormatException(
              'Referencia PDF circular o demasiado profunda.');
        }
        toResolve = await getObject(id);
      }
    }
    return toResolve as T?;
  }

  /// Gets the object with the given id.
  Future<PDFObject?> getObject(int id) {
    final indirectObject = _indirectObjectTable[id];
    if (indirectObject != null) {
      return Future.value(indirectObject.object);
    }
    return _indirectObjectParser
        .readObjectAt(
          _indirectObjectTable.getObjectReferenceFor(id)!,
          memoryCache: _cacheResolvedObjects,
        )
        .then((value) => value.object);
  }
}
