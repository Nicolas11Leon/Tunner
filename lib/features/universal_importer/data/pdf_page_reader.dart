part of 'pdf_score_parser.dart';

/// Reads page programs in tree order, with one output budget per import.
class _PdfPageReader {
  final pdf.PDFPages _pages;
  final String? title;

  _PdfPageReader(this._pages, this.title);
  int get pageCount => _pages.pageCount;

  static Future<_PdfPageReader> open(
    Uint8List bytes, {
    required int maxStreamBytes,
    required int maxTotalBytes,
  }) async {
    if (bytes.length > PdfScoreParser.defaultMaxTotalDecompressedBytes) {
      throw const FormatException('El archivo PDF supera el máximo de 64 MiB.');
    }
    return _readStructure(() async {
      final budget = pdf.PdfReadBudget(
        maxStreamBytes: maxStreamBytes,
        maxTotalBytes: maxTotalBytes,
      );
      final doc = await pdf.PDFParser(
        pdf.ByteStream(bytes, budget: budget),
      ).parse();
      if (doc.mainTrailer.has(const pdf.PDFName('Encrypt'))) {
        throw const FormatException('El PDF está cifrado.');
      }
      final info = await doc.resolve<pdf.PDFDictionary>(
        doc.mainTrailer[pdf.PDFNames.info],
      );
      final title = await doc.resolve<pdf.PDFStringLike>(
        info?[pdf.PDFNames.title],
      );
      final text = title?.asString().trim();
      final pages = await (await doc.catalog).getPages();
      return _PdfPageReader(
        pages,
        (text != null && text.isNotEmpty) ? text : null,
      );
    });
  }

  Future<List<_PdfToken>> content(int index) => _readStructure(() async {
    final page = _pages.getPageAtIndex(index);
    final contents = await page.contentStreams;
    final program = StringBuffer();
    for (final stream in contents ?? const <pdf.PDFStreamObject>[]) {
      program.writeln(latin1.decode(await stream.read(page.objectResolver)));
    }
    final resources = await page.objectResolver.resolve<pdf.PDFDictionary>(
      page.getOrInherited(pdf.PDFNames.resources),
    );
    return _expandForms(
      _tokenizePdfStream(program.toString()),
      resources,
      page.objectResolver,
      {},
    );
  });

  /// Invoke vector forms in the graphics state of their caller (ISO 32000-1 8.10).
  Future<List<_PdfToken>> _expandForms(
    List<_PdfToken> tokens,
    pdf.PDFDictionary? resources,
    pdf.ObjectResolver resolver,
    Set<int> ancestors,
  ) async {
    if (resources == null ||
        !tokens.any((t) => !t.isStringLiteral && t.value == 'Do')) {
      return tokens;
    }
    final xobjects = await resolver.resolve<pdf.PDFDictionary>(
      resources[const pdf.PDFName('XObject')],
    );
    final result = <_PdfToken>[];
    for (final token in tokens) {
      if (token.isStringLiteral ||
          token.value != 'Do' ||
          result.isEmpty ||
          result.last.isStringLiteral ||
          !result.last.value.startsWith('/')) {
        result.add(token);
        continue;
      }
      final name = result.removeLast().value.substring(1);
      final form = await resolver.resolve<pdf.PDFStreamObject>(
        xobjects?[pdf.PDFName(name)],
      );
      if (form == null) throw FormatException('Recurso PDF ausente: /$name.');
      if (form.dictionary[const pdf.PDFName('Subtype')] !=
          const pdf.PDFName('Form')) {
        continue;
      }
      if (!ancestors.add(form.offset) || ancestors.length > 32) {
        throw const FormatException(
          'Anidamiento de formularios PDF no compatible.',
        );
      }
      final matrix = await resolver.resolve<pdf.PDFArray>(
        form.dictionary[const pdf.PDFName('Matrix')],
      );
      result.add(const _PdfToken('q'));
      if (matrix != null) {
        if (matrix.length != 6 ||
            matrix.any((value) => value is! pdf.PDFNumber)) {
          throw const FormatException('Matriz de formulario PDF inválida.');
        }
        result.addAll(
          matrix.cast<pdf.PDFNumber>().map(
            (n) => _PdfToken(n.toDouble().toString()),
          ),
        );
        result.add(const _PdfToken('cm'));
      }
      final local = await resolver.resolve<pdf.PDFDictionary>(
        form.dictionary[pdf.PDFNames.resources],
      );
      final program = latin1.decode(await form.read(resolver));
      result.addAll(
        await _expandForms(
          _tokenizePdfStream(program),
          local ?? resources,
          resolver,
          ancestors,
        ),
      );
      result.add(const _PdfToken('Q'));
      ancestors.remove(form.offset);
    }
    return result;
  }

  static Future<T> _readStructure<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FormatException {
      rethrow;
    } on Exception catch (error) {
      throw FormatException('Estructura PDF no válida: $error');
    } on TypeError {
      throw const FormatException('Objeto PDF ausente o de tipo incorrecto.');
    } on RangeError {
      throw const FormatException('Referencia PDF fuera del documento.');
    } on AssertionError {
      throw const FormatException('Estructura PDF incoherente.');
    }
  }
}
