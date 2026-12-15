# ADR 0353: Progresión de práctica lenta

## Estado
Aceptado

## Contexto
El estudiante necesita aumentar el tempo según resultados reales.

## Decisión
Usar un estado de dominio por sesión que consume informes de ejecuciones completas y devuelve el BPM de la etapa.

## Consecuencias
El transporte conserva el control del reloj. La progresión se reinicia al desactivar el modo.
