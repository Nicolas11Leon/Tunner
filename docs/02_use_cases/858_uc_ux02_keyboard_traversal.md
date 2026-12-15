# Caso de uso 858: Navegar el estudio por teclado

```mermaid
flowchart LR
  U([Músico]) --> F[Enfocar control visible]
  F --> A[Ajustar o avanzar]
```

```mermaid
sequenceDiagram
  actor U as Músico
  participant F as Foco
  participant C as Control
  U->>F: Tab o Shift+Tab
  F->>C: Activar foco visible
  U->>C: Flecha, Inicio o Fin
  C-->>U: Actualizar valor
```

## Precondiciones
El espacio de trabajo está visible.

## Postcondiciones
El foco permanece en controles visibles y el valor respeta sus límites.

## Flujo principal
Recorrer controles y ajustar el control seleccionado con flechas.

## Flujos alternativos y de error
Al cambiar de espacio se excluye el contenido anterior. Al llegar al límite el valor se mantiene dentro del rango.
