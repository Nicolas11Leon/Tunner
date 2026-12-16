# ADR 0341: restauración del catálogo de la bóveda

- Estado: Aceptado

## Contexto
La restauración del catálogo requiere acceso al estado privado del ViewModel y ya concentra la coordinación de persistencia.

## Decisión
Mantener la restauración en una unidad Dart vinculada al ViewModel. La caché de picos permanece en la capa de datos y utiliza el contrato de archivos existente.

## Consecuencias
Se conserva el encapsulamiento y se reduce el tamaño del ViewModel. La prueba de arquitectura registra explícitamente las unidades vinculadas.
