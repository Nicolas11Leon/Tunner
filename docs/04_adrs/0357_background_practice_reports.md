# ADR 0357 — Informes en segundo plano
## Estado
Aceptado
## Contexto
La agregación de notas al finalizar una toma extensa puede bloquear la interfaz.
## Decisión
Ejecutar la agregación mediante el puerto de cómputo existente con una instantánea de entradas y publicar el resultado en orden.
## Consecuencias
Se reduce el trabajo en el hilo principal en plataformas nativas. Existe coste de transferencia y la ruta web depende del ejecutor disponible.
