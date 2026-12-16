# ADR-0348: Intercambio de planes
- Estado: Propuesto
- Fecha: 2026-12-15

## Contexto
Los profesores necesitan compartir rutinas sin conexión entre dispositivos.

## Decisión
Usar un documento JSON versionado con lecciones autocontenidas y almacenamiento local mediante el puerto de archivos existente. Validar antes de guardar.

## Consecuencias
Los planes pueden utilizarse sin red. Las versiones desconocidas se rechazan para evitar interpretaciones silenciosas.

La vista de lecciones se divide en unidades de biblioteca Dart para conservar auxiliares privados bajo el límite de tamaño. ARCH-2 enumera estas unidades.
