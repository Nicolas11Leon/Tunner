# ADR-0294: Catálogo por algoritmo para parámetros DSP

## Estado

Aceptado para QA-15.

## Contexto

La búsqueda de literales en los motores DSP también encuentra bytes de WAV/MIDI/SF2, notas y coeficientes algebraicos. Una sustitución global no distingue parámetros editables/documentables de esos valores y puede corromper formatos o volver opacas las ecuaciones.

## Decisión

Crear un archivo de constantes Dart puro en el dominio de audio, agrupado por algoritmo. La migración usa los mismos valores, documenta unidades y fundamento y deja los coeficientes propios de ecuaciones junto a la fórmula. Los valores de protocolo y datos musicales permanecen junto a su contrato.

## Consecuencias

- Mejora la trazabilidad y la revisión de parámetros entre motores.
- No agrega costos por ejecución, dependencias o comunicación entre capas.
- Una centralización única puede crecer; conservar agrupaciones por algoritmo y crear archivos separados si el catálogo deja de ser navegable.
- Los valores sin base suficiente quedan como pendiente de spike y no reciben justificación especulativa.
