# UC 830: restaurar miniaturas de la bóveda

Actor: músico. Precondición: existe un catálogo guardado. Postcondición: el catálogo muestra los picos disponibles.

```mermaid
flowchart LR
  M[Músico] --> A((Abrir bóveda))
  A --> C((Restaurar miniaturas))
```

```mermaid
sequenceDiagram
  participant V as Bóveda
  participant C as Caché
  participant D as Códec
  V->>C: Consultar picos ausentes
  alt Entrada válida
    C-->>V: Picos
  else Sin entrada
    V->>D: Calcular desde PCM disponible
    D-->>V: Picos
    V->>C: Guardar entrada
  end
```

Flujo principal: restaurar catálogo, consultar picos y mostrar miniaturas. Alternativas: si la caché falla, calcular cuando haya PCM; si no hay PCM, conservar la miniatura vacía.
