# ADR-0330 — Cuantización en tiempo de pista
## Estado
Aceptado.
## Contexto
Los cues y loops libres pueden quedar fuera de la cuadrícula.
## Decisión
Guardar el modo por deck y calcular el pulso más cercano en el dominio usando el origen y BPM del beatgrid. Mantener la reproducción existente y comunicar los cambios de posición al reproductor.
## Consecuencias
El cálculo es determinista y no añade dependencias al audio. La precisión audible depende de la latencia de seek de la plataforma.
