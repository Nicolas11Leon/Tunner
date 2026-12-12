/// Opciones de importación PDF. Páginas numeradas desde uno, extremos inclusivos.
enum PdfRepeatPolicy { preserve, expand }

class PdfImportOptions {
  final int? firstPage;
  final int? lastPage;
  final PdfRepeatPolicy repeatPolicy;

  const PdfImportOptions({
    this.firstPage,
    this.lastPage,
    this.repeatPolicy = PdfRepeatPolicy.preserve,
  });

  void validate(int pageCount) {
    final first = firstPage ?? 1;
    final last = lastPage ?? pageCount;
    if (first < 1 || last < first || last > pageCount) {
      throw FormatException(
        'Rango de páginas inválido: $first–$last (PDF: $pageCount páginas).',
      );
    }
  }
}
