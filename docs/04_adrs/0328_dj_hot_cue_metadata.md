# ADR-0328: Metadatos de Hot Cues

- **Estado:** Aprobado
- **Fecha:** 2026-12-14

## Contexto
Los decks conservan posiciones de cuatro cues y las acciones mezclan índices desde cero y desde uno. Se necesitan ocho pads con identificación visual y recuperación local.

## Decisión
Usar slots de 1 a 8 en la interfaz y las acciones. Mantener las posiciones existentes y añadir metadatos de etiqueta y color independientes. Guardar los cues por ruta local mediante un puerto de almacenamiento asíncrono. Las pistas sin ruta mantienen su estado en memoria. Las cargas antiguas no pueden sobrescribir ediciones posteriores.

## Consecuencias
La orquestación y las vistas de la consola se dividen en partes de la misma biblioteca para conservar los métodos privados y cumplir el límite de 700 líneas. Las rutas se registran en el control de arquitectura.

Las acciones existentes conservan sus nombres. El almacenamiento añade un catálogo local pequeño y requiere manejar archivos ausentes o inválidos. El catálogo cubre Hot Cues y puede ampliarse en DJ-12.
