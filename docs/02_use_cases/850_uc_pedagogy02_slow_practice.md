# UC 850: Práctica lenta automática

## Actor y objetivo
Estudiante: alcanzar el tempo objetivo mediante repeticiones.

```mermaid
flowchart LR
  E[Estudiante] --> U((Practicar a tempo progresivo))
```

```mermaid
sequenceDiagram
  actor E as Estudiante
  participant T as Transporte
  participant P as Progresión
  E->>T: Activar modo
  T->>P: Fijar objetivo
  T->>P: Informe al terminar
  P-->>T: Tempo de etapa
```

## Precondiciones
Obra disponible y tempo objetivo válido.

## Flujo principal
Activar el modo, repetir la obra y avanzar tras tres ejecuciones limpias.

## Alternativas y errores
Un resultado incompleto o fallido reinicia la cuenta; desactivar restaura el tempo objetivo.

## Postcondiciones
El transporte mantiene la etapa alcanzada o el tempo restaurado.
