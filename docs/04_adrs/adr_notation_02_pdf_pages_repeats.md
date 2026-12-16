# ADR: Páginas PDF y marcas de repetición

**Estado:** Propuesto; **Fecha:** 2026-12-11

## Contexto
Una página PDF puede referir varios streams y un stream de documento puede no pertenecer a ninguna página. El árbol de partitura carece de marcas de repetición.

## Decisión
Usar [dart_pdf_reader 2.2.0](https://pub.dev/packages/dart_pdf_reader/versions/2.2.0) para resolver índices y objetos PDF comprimidos en Dart puro. Resolver el orden y contenido de página en infraestructura; representar dirección de repetición en los compases de dominio y ofrecer expansión explícita opcional. Mantener procesamiento local y límites de memoria existentes.

## Consecuencias
Las marcas se conservan al serializar; expandir implica duplicar compases con índices nuevos. Los formatos PDF y símbolos no reconocidos requieren error o advertencia y no se afirman como soportados. Los sistemas acoplados son alcance separado (#876).

## Distribución del lector

Tunner integra la versión 2.2.0 como dependencia local con licencia Apache-2.0. El paquete publicado decodifica los índices y contenedores internamente. Exponer un presupuesto compartido en el lector permite limitar el trabajo antes de reservar la memoria de salida. Los cambios se identifican en el directorio del paquete para facilitar la comparación con futuras versiones.
