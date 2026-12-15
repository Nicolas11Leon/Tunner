# ADR 0340: edición de clips de la bóveda

- Estado: Aceptado

## Contexto
El dominio de la línea de tiempo y su ViewModel ya concentran operaciones de edición y se acercan al límite de tamaño de archivo.

## Decisión
Agrupar la envolvente y las operaciones de corte en una unidad Dart vinculada al dominio. Mantener las acciones que requieren estado privado en una unidad vinculada al ViewModel. El menú y el diálogo se mantienen en una biblioteca independiente.

## Consecuencias
Las operaciones conservan los contratos existentes y los archivos respetan el límite de tamaño. La prueba de arquitectura enumera estas unidades de forma explícita.
