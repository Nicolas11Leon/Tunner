# ADR 0345: Worker persistente para TD-PSOLA

## Estado
Aceptado para revisión.

## Contexto
El rack ejecuta la resíntesis vocal en el hilo de interfaz para cada bloque.

## Decisión
Usar un isolate por módulo vocal activo, conservar el cuantizador y limitar el trabajo pendiente a un bloque.

## Consecuencias
La comunicación añade un salto asíncrono. En saturación se conserva el bloque más reciente. Los workers se cierran al retirar el módulo.
