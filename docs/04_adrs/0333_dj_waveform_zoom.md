# ADR-0333 — Caché visual por niveles
## Estado
Aceptado.
## Contexto
El dibujo de toda la pista impide inspeccionar detalles y repetir cálculos aumenta el coste de pintura.
## Decisión
Generar 1536 bins de audio, 16 veces los 96 de la vista original. Preparar colores y amplitudes por bin al cambiar la fuente. Agregar pares en niveles sucesivos y seleccionar el nivel según la ventana visible. Aislar el lienzo con RepaintBoundary.
## Consecuencias
El consumo de memoria de los niveles es lineal. La ampliación conserva la resolución disponible en el análisis original.
