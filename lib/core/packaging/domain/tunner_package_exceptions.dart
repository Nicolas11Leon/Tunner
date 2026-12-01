/// Excepciones formales de dominio para el subsistema de empaquetado
/// canónico de proyectos Tunner (.tunner).
library;

/// Excepción base tipada de dominio para errores en el procesamiento
/// de paquetes `.tunner`.
abstract class TunnerPackageException implements Exception {
  const TunnerPackageException();

  String get message;
}

/// Se dispara cuando el contenedor binario no puede ser interpretado como
/// un archivo ZIP o carece del manifiesto obligatorio `manifest.json`.
class TunnerPackageInvalidFormatException extends TunnerPackageException {
  @override
  final String message;
  final String? path;

  const TunnerPackageInvalidFormatException(this.message, {this.path});

  @override
  String toString() {
    if (path != null) {
      return 'TunnerPackageInvalidFormatException: $message (en "$path")';
    }
    return 'TunnerPackageInvalidFormatException: $message';
  }
}

/// Se dispara cuando los bytes descomprimidos reales o declarados de un paquete
/// `.tunner` superan el presupuesto máximo permitido (prevención de Zip-Bomb).
class TunnerPackageSizeLimitExceededException
    extends TunnerPackageInvalidFormatException {
  final int maxAllowedBytes;
  final int observedBytes;

  const TunnerPackageSizeLimitExceededException({
    required this.maxAllowedBytes,
    required this.observedBytes,
    String? entryName,
    String? message,
  }) : super(
         message ??
             'Cuota maxima de descompresion superada ($observedBytes bytes > $maxAllowedBytes bytes permitidos).',
         path: entryName,
       );

  @override
  String toString() {
    if (path != null) {
      return 'TunnerPackageSizeLimitExceededException: $message (en "$path")';
    }
    return 'TunnerPackageSizeLimitExceededException: $message';
  }
}

/// Se dispara cuando la comprobación criptográfica SHA-256 de uno o más
/// archivos contenidos en el paquete `.tunner` no coincide con el digest
/// registrado en el `manifest.json`, evidenciando daño de almacenamiento
/// o manipulación externa no autorizada.
class TunnerPackageCorruptedException extends TunnerPackageException {
  final String filePath;
  final String expectedHash;
  final String actualHash;

  const TunnerPackageCorruptedException({
    required this.filePath,
    required this.expectedHash,
    required this.actualHash,
  });

  @override
  String get message => toString();

  @override
  String toString() {
    return 'TunnerPackageCorruptedException: Integridad violada en "$filePath". '
        'Hash esperado: $expectedHash, Hash calculado: $actualHash';
  }
}
