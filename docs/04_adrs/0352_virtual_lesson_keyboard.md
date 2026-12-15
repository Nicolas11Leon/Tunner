# ADR-0352: Entrada virtual de lecciones
- Estado: Propuesto
- Fecha: 2026-12-15
## Contexto
El estudiante puede carecer de instrumento físico.
## Decisión
Entregar al evaluador la altura MIDI de la tecla sostenida mediante el ViewModel. Suspender la entrada acústica al evaluador mientras la vista virtual esté activa.
## Consecuencias
La evaluación utiliza la misma tolerancia y duración. El teclado representa una altura a la vez para una lección monofónica.
