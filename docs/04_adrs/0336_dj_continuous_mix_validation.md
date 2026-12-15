# ADR 0336: Validación determinista de mezcla DJ

## Estado
Aceptado

## Contexto
La estabilidad de dos decks requiere cubrir transporte, tempo y mezcla en conjunto.

## Decisión
Renderizar una sesión virtual mediante el grafo nativo y controlar los decks desde la consola. Usar señales deterministas y medir energía y finitud por bloque.

## Consecuencias
La prueba es reproducible en CI sin hardware. La salida física y su reloj requieren validación adicional en dispositivos.
