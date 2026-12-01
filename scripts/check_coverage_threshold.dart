import 'dart:io';

/// Resumen de lineas encontradas y cubiertas en `lib/` a partir de un LCOV.
class CoverageSummary {
  const CoverageSummary({
    required this.totalFound,
    required this.totalHit,
    required this.fileCount,
  });

  final int totalFound;
  final int totalHit;
  final int fileCount;

  /// Porcentaje global de lineas cubiertas (`totalHit / totalFound * 100`).
  double get percent => totalFound <= 0 ? 0.0 : (totalHit / totalFound) * 100.0;
}

/// Resultado de validar la cobertura global frente a un umbral minimo.
class CoverageThresholdResult {
  const CoverageThresholdResult({
    required this.passed,
    required this.minPercent,
    required this.summary,
    required this.message,
  });

  final bool passed;
  final double minPercent;
  final CoverageSummary summary;
  final String message;
}

/// Opciones CLI parseadas para la verificacion de cobertura.
class CoverageCliOptions {
  const CoverageCliOptions({required this.lcovPath, required this.minPercent});

  final String lcovPath;
  final double minPercent;
}

/// Determina si una ruta `SF:` pertenece al codigo fuente bajo `lib/`.
bool isLibSourcePath(String rawPath) {
  final normalized = rawPath.trim().replaceAll(r'\', '/');
  return normalized.startsWith('lib/') || normalized.contains('/lib/');
}

/// Parsea el contenido de un archivo `lcov.info` sumando `LF:` y `LH:` para `SF:lib/...`.
CoverageSummary parseLcovLibCoverage(String content) {
  var totalFound = 0;
  var totalHit = 0;
  var fileCount = 0;

  var inLibRecord = false;
  int? recordFound;
  int? recordHit;

  void flushRecord() {
    if (inLibRecord) {
      fileCount += 1;
      totalFound += recordFound ?? 0;
      totalHit += recordHit ?? 0;
    }
    inLibRecord = false;
    recordFound = null;
    recordHit = null;
  }

  for (final rawLine in content.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      continue;
    }
    if (line.startsWith('SF:')) {
      flushRecord();
      final path = line.substring(3);
      inLibRecord = isLibSourcePath(path);
    } else if (line.startsWith('LF:') && inLibRecord) {
      recordFound = int.tryParse(line.substring(3).trim()) ?? 0;
    } else if (line.startsWith('LH:') && inLibRecord) {
      recordHit = int.tryParse(line.substring(3).trim()) ?? 0;
    } else if (line == 'end_of_record') {
      flushRecord();
    }
  }
  flushRecord();

  return CoverageSummary(
    totalFound: totalFound,
    totalHit: totalHit,
    fileCount: fileCount,
  );
}

/// Evalua un contenido LCOV frente al porcentaje minimo requerido.
CoverageThresholdResult evaluateLcovContent(
  String content, {
  double minPercent = 70.0,
}) {
  if (content.trim().isEmpty) {
    const emptySummary = CoverageSummary(
      totalFound: 0,
      totalHit: 0,
      fileCount: 0,
    );
    return CoverageThresholdResult(
      passed: false,
      minPercent: minPercent,
      summary: emptySummary,
      message: 'ERROR: El archivo lcov.info esta vacio.',
    );
  }

  final summary = parseLcovLibCoverage(content);
  if (summary.fileCount == 0 || summary.totalFound <= 0) {
    return CoverageThresholdResult(
      passed: false,
      minPercent: minPercent,
      summary: summary,
      message:
          'ERROR: No se encontraron registros de cobertura validos para lib/ (LF=0).',
    );
  }

  final actualPercent = summary.percent;
  final passed = actualPercent >= minPercent;
  final status = passed ? 'PASS' : 'FAIL';
  final formattedActual = actualPercent.toStringAsFixed(2);
  final formattedMin = minPercent.toStringAsFixed(2);

  final message =
      '[$status] Cobertura global en lib/: ${summary.totalHit}/${summary.totalFound} '
      'lineas ($formattedActual%) across ${summary.fileCount} archivos '
      '(umbral minimo: $formattedMin%).';

  return CoverageThresholdResult(
    passed: passed,
    minPercent: minPercent,
    summary: summary,
    message: message,
  );
}

/// Evalua un archivo `lcov.info` en disco y retorna el resultado completo.
CoverageThresholdResult evaluateLcovFile({
  String lcovPath = 'coverage/lcov.info',
  double minPercent = 70.0,
}) {
  final file = File(lcovPath);
  if (!file.existsSync()) {
    const emptySummary = CoverageSummary(
      totalFound: 0,
      totalHit: 0,
      fileCount: 0,
    );
    return CoverageThresholdResult(
      passed: false,
      minPercent: minPercent,
      summary: emptySummary,
      message: 'ERROR: No existe el archivo de cobertura en "$lcovPath".',
    );
  }

  final content = file.readAsStringSync();
  return evaluateLcovContent(content, minPercent: minPercent);
}

/// Parsea argumentos CLI (`--lcov=...` y `--min-percent=...`).
CoverageCliOptions parseCliArgs(List<String> args) {
  var lcovPath = 'coverage/lcov.info';
  var minPercent = 70.0;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg.startsWith('--lcov=')) {
      lcovPath = arg.substring('--lcov='.length).trim();
    } else if (arg == '--lcov' && i + 1 < args.length) {
      lcovPath = args[++i].trim();
    } else if (arg.startsWith('--min-percent=')) {
      final rawValue = arg.substring('--min-percent='.length).trim();
      final parsed = double.tryParse(rawValue);
      if (parsed == null || parsed.isNaN || parsed < 0 || parsed > 100) {
        throw FormatException('Valor invalido para --min-percent: $rawValue');
      }
      minPercent = parsed;
    } else if (arg == '--min-percent' && i + 1 < args.length) {
      final rawValue = args[++i].trim();
      final parsed = double.tryParse(rawValue);
      if (parsed == null || parsed.isNaN || parsed < 0 || parsed > 100) {
        throw FormatException('Valor invalido para --min-percent: $rawValue');
      }
      minPercent = parsed;
    } else {
      throw FormatException('Argumento no reconocido: $arg');
    }
  }

  if (lcovPath.isEmpty) {
    throw const FormatException('La ruta --lcov no puede estar vacia.');
  }

  return CoverageCliOptions(lcovPath: lcovPath, minPercent: minPercent);
}

void main(List<String> args) {
  final CoverageCliOptions options;
  try {
    options = parseCliArgs(args);
  } on FormatException catch (error) {
    stderr.writeln('ERROR: ${error.message}');
    exitCode = 1;
    return;
  }

  final result = evaluateLcovFile(
    lcovPath: options.lcovPath,
    minPercent: options.minPercent,
  );

  if (result.passed) {
    stdout.writeln(result.message);
    exitCode = 0;
  } else {
    stderr.writeln(result.message);
    exitCode = 1;
  }
}
