# Caso de uso 861: Rejilla de la Bóveda

## Actor y objetivo
El músico selecciona la resolución temporal para colocar clips.

```mermaid
flowchart LR
  M([Músico]) --> S((Seleccionar rejilla))
  M --> P((Colocar clip))
  P --> Q((Cuantizar posición))
```

## Precondiciones
Proyecto abierto con BPM y métrica válidos.

## Flujo principal
1. El músico elige compás, negra o libre y la métrica.
2. Arrastra un clip.
3. El proyecto calcula el límite y resuelve colisiones.

```mermaid
sequenceDiagram
  actor M as Músico
  participant UI as Bóveda
  participant P as Proyecto
  M->>UI: Seleccionar modo y métrica
  M->>UI: Colocar clip
  UI->>P: Resolver posición
  P-->>UI: Posición válida
  UI-->>M: Mostrar clip
```

## Alternativas y errores
En modo libre se conserva la posición no negativa. Una métrica inválida al
cargar se sustituye por 4/4. Una colisión desplaza el clip al siguiente límite.

## Postcondiciones
El clip ocupa una posición válida y el modo queda guardado con el proyecto.
