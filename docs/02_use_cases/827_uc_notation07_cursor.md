# UC 827: seguir la reproducción

Actor: músico. Precondición: partitura cargada. Postcondición: cursor detenido
en el punto de pausa o al final de la reproducción.

```mermaid
flowchart LR
  M[Músico] --> P((Reproducir partitura))
  P --> C((Seguir cursor))
```

```mermaid
sequenceDiagram
  participant T as Transporte
  participant C as Cursor
  participant P as Capa dinámica
  T->>C: Tick y reloj
  C->>P: Posición interpolada
  P-->>C: Frame
```

Flujo principal: iniciar transporte y actualizar cursor por frame.
Alternativas: al pausar se fija la posición; al terminar se detiene el ticker.
