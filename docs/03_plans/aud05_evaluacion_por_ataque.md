# Plan AUD-05 · Evaluación de altura por ataque

En revisión · Global · 2026-12-10 · Base 4ce967ee

## Objetivo y alcance

Corregir la métrica del corpus de UC-252 cuando falta o sobra una nota. El primer emparejamiento temporal admisible que ya utiliza la prueba sirve para las dos métricas.

## Trabajo y dependencias

1. Extraer el recuento por caso en el archivo de pruebas.
2. Asociar la frecuencia detectada al índice temporal elegido.
3. Ejercitar inserción y omisión en medio de una secuencia y conservar las puertas del corpus de 30 casos.

## Riesgo y reversión

Una puntuación menor tras la corrección requeriría revisar los resultados por caso. Conservar los umbrales publicados. Revertir el commit documental y de prueba devuelve el evaluador anterior.

## Aceptación

El caso de inserción conserva tres alturas correctas y añade un falso positivo. El de omisión conserva dos alturas correctas y añade un falso negativo. El corpus mantiene sus criterios de UC-252.
