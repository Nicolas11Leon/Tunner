# UC 846: Evaluar una interpretación

## Actor y objetivo
Estudiante: conocer precisión de ritmo y afinación sobre la partitura.

```mermaid
flowchart LR
  E[Estudiante] --> U((Evaluar interpretación))
```

```mermaid
sequenceDiagram
  actor E as Estudiante
  participant T as Transporte
  participant A as Evaluador
  E->>T: Ejecutar nota
  T->>A: Ataque, altura y nota esperada
  A-->>T: Desfase y puntuación
  T-->>E: Mostrar resultado
```

## Precondiciones
Partitura y modo de práctica activos.

## Flujo principal
El transporte asocia el ataque y el evaluador calcula ms y cents con el perfil.

## Alternativas y errores
El silencio o un ataque sin correspondencia se registra como falta de ejecución.

## Postcondiciones
El informe contiene las métricas de cada nota.
