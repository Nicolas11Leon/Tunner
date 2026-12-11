# DOC-ARCH-14 · Validación de ajustes de matriz de audio

Estado: En revisión · Fase: Global · 2026-12-11

## Resumen y fundamento

Los archivos JSON pueden contener valores de otro tipo o dispositivos parcialmente dañados. La restauración debe preservar los campos válidos y aplicar los valores originales por defecto a las entradas incompatibles.

## Especificación

Un booleano se acepta únicamente si es bool; enteros únicamente si son int; valores de punto flotante únicamente si son num finitos. Un dispositivo anidado inválido se sustituye por el dispositivo por defecto del mismo sentido. Las rutas aceptan mapas con claves String y conservan la conversión previa de cada valor a texto.

## Arquitectura y pruebas

La validación vive en el dominio puro y no accede a disco ni plugins. Se verifican roundtrip, campos parciales, tipos incorrectos y objetos anidados dañados; la persistencia sigue siendo responsable de errores de sintaxis.
