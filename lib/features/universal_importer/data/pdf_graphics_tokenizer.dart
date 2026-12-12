part of 'pdf_score_parser.dart';

/// Tokeniza un flujo de contenido PDF preservando literales de cadena `(...)` para texto,
/// e ignorando comentarios `%` y diccionarios/hexadecimales para evitar falsos operadores gráficos.
List<_PdfToken> _tokenizePdfStream(String streamText) {
  final tokens = <_PdfToken>[];
  final len = streamText.length;
  int i = 0;

  bool isWhitespace(int code) => code <= 0x20;
  bool isDelimiter(int code) =>
      code == 0x28 || // (
      code == 0x29 || // )
      code == 0x3C || // <
      code == 0x3E || // >
      code == 0x5B || // [
      code == 0x5D || // ]
      code == 0x7B || // {
      code == 0x7D || // }
      code == 0x2F || // /
      code == 0x25; // %

  while (i < len) {
    final code = streamText.codeUnitAt(i);
    if (isWhitespace(code)) {
      i++;
      continue;
    }

    // Comentario PDF (% ... fin de línea)
    if (code == 0x25) {
      while (i < len &&
          streamText.codeUnitAt(i) != 0x0A &&
          streamText.codeUnitAt(i) != 0x0D) {
        i++;
      }
      continue;
    }

    // Cadena literal (...)
    if (code == 0x28) {
      final strBuf = StringBuffer();
      int depth = 1;
      i++;
      while (i < len && depth > 0) {
        final c = streamText.codeUnitAt(i);
        if (c == 0x5C) {
          if (i + 1 < len) {
            final esc = streamText.codeUnitAt(i + 1);
            switch (esc) {
              case 0x6E: // \n
                strBuf.write('\n');
              case 0x72: // \r
                strBuf.write('\r');
              case 0x74: // \t
                strBuf.write('\t');
              default:
                strBuf.writeCharCode(esc);
            }
          }
          i += 2;
          continue;
        }
        if (c == 0x28) {
          depth++;
          strBuf.writeCharCode(c);
        } else if (c == 0x29) {
          depth--;
          if (depth > 0) {
            strBuf.writeCharCode(c);
          }
        } else {
          strBuf.writeCharCode(c);
        }
        i++;
      }
      tokens.add(_PdfToken(strBuf.toString(), isStringLiteral: true));
      continue;
    }

    // Cadenas hexadecimales <...> o diccionarios <<...>>
    if (code == 0x3C) {
      if (i + 1 < len && streamText.codeUnitAt(i + 1) == 0x3C) {
        i += 2;
        int dictDepth = 1;
        while (i < len && dictDepth > 0) {
          if (i + 1 < len &&
              streamText.codeUnitAt(i) == 0x3C &&
              streamText.codeUnitAt(i + 1) == 0x3C) {
            dictDepth++;
            i += 2;
          } else if (i + 1 < len &&
              streamText.codeUnitAt(i) == 0x3E &&
              streamText.codeUnitAt(i + 1) == 0x3E) {
            dictDepth--;
            i += 2;
          } else {
            i++;
          }
        }
      } else {
        i++;
        while (i < len && streamText.codeUnitAt(i) != 0x3E) {
          i++;
        }
        if (i < len) i++;
      }
      continue;
    }

    // Arreglos [...] o llaves {...}
    if (code == 0x5B || code == 0x5D || code == 0x7B || code == 0x7D) {
      tokens.add(_PdfToken(streamText[i]));
      i++;
      continue;
    }

    // Nombres (/F1) u operadores/números regulares
    final start = i;
    if (code == 0x2F) i++;
    while (i < len) {
      final c = streamText.codeUnitAt(i);
      if (isWhitespace(c) || isDelimiter(c)) break;
      i++;
    }
    if (i == start) {
      throw const FormatException('Delimitador PDF inesperado.');
    }
    tokens.add(_PdfToken(streamText.substring(start, i)));
  }

  return tokens;
}
