# ADR 0360: Adaptador de arrastre de escritorio

## Status
Accepted

## Context
La aplicación tiene acciones de apertura y clasificación de archivos, pero necesita eventos nativos del explorador.

## Decision
Usar desktop_drop 0.8.4 en escritorio y convertir sus eventos a entidades del estudio mediante un adaptador de lectura limitada. La versión 0.9 requiere Flutter posterior al fijado en CI.

## Consequences
Se incorporan componentes nativos del plugin para los tres sistemas. La integración requiere validar compilaciones de escritorio y límites de lectura.
