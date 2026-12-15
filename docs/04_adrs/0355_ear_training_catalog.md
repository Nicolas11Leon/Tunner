# ADR 0355 — Catálogo de entrenamiento auditivo
## Estado
Aceptado
## Contexto
El modal de intervalos supera 700 líneas y no ofrece acordes ni progresiones.
## Decisión
Crear un catálogo de dominio puro y una vista independiente para ejercicios armónicos. Separar componentes visuales del modal existente y reutilizar el transporte de tonos local.
## Consecuencias
Las fórmulas quedan comprobables sin Flutter. La reproducción secuencial necesita cancelación al salir o cambiar de pregunta.
