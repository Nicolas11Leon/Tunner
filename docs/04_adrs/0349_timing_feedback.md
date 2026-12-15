# ADR-0349: Feedback de tiempo
- Estado: Propuesto
- Fecha: 2026-12-15

## Contexto
La evaluación al final de una nota no informa al estudiante durante el ataque.

## Decisión
Calcular una desviación estimada desde el reloj de práctica y la detección de altura. Reutilizar la tolerancia rítmica de evaluación y mostrar una etiqueta temporal en el overlay.

## Consecuencias
La estimación depende del retardo de captura y del reconocimiento de ataques. Las notas repetidas sin separación detectable pueden compartir un ataque.
