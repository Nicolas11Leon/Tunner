# ADR-0331 — Indicador de fase
## Estado
Aceptado.
## Contexto
El HUD muestra una barra de fase sin expresar el desfase temporal ni la disponibilidad.
## Decisión
Calcular la diferencia normalizada en el dominio y convertirla a milisegundos según el tempo audible del deck B. Mostrar el resultado en el HUD.
## Consecuencias
La lectura es relativa a B y se actualiza con la telemetría disponible. Su precisión queda limitada por la resolución del reloj de reproducción.
