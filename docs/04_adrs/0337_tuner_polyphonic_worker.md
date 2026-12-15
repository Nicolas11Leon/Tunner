# ADR 0337: Tabla armónica reutilizable en el worker

## Estado
Aceptado

## Contexto
El reconocimiento polifónico calcula índices y frecuencias armónicas repetidamente dentro del isolate DSP.

## Decisión
Cachear la tabla por referencia A4 y frecuencia de muestreo. Mantener el cálculo FFT y croma en el worker existente y entregar a la UI solo resultados.

## Consecuencias
Se reduce el trabajo de cada hop a costa de una tabla pequeña y su reconstrucción cuando cambia la configuración.
