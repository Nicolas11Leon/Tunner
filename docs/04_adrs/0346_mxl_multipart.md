# ADR 0346: Contenedor MusicXML multiparte

## Estado
Aceptado.
## Contexto
El importador existente combina partes y el exportador del editor produce una sola parte.
## Decisión
Conservar las partes en el paquete musical y usar archive y xml para el contenedor. Preservar el XML de origen para intercambios sin modificaciones.
## Consecuencias
Se conserva la notación original cuando no se edita; tras editar se genera MusicXML a partir del modelo disponible. El contenedor no extrae archivos al sistema.
