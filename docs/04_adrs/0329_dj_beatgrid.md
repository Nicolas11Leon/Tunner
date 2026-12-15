# ADR-0329 — Cuadrícula uniforme editable
## Estado
Aceptado.
## Contexto
El tempo estimado de una pista puede requerir corrección manual y un origen distinto de cero.
## Decisión
Representar la cuadrícula mediante BPM y un origen en tiempo de pista. Mantener la edición en el estado local del deck y aplicar cambios explícitos sin alterar la velocidad del reproductor.
## Consecuencias
La solución permite corrección inmediata y cálculo constante de fase. Una sola cuadrícula uniforme no representa cambios de tempo dentro de la pista. La persistencia requiere un alcance independiente.
