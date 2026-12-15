# UC-855 — Seleccionar referencia de 415 Hz

```mermaid
flowchart LR
  M[Músico] --> U((Seleccionar 415 Hz))
  U --> A((Actualizar referencia A4))
```

```mermaid
sequenceDiagram
  participant M as Músico
  participant V as Selector
  participant C as Controlador
  M->>V: Selecciona 415 Hz
  V->>C: setReferencePitch(415)
  C-->>V: Referencia actualizada
  V-->>M: Muestra 415 Hz
```

Precondición: selector abierto. Postcondición: referencia A4 de 415 Hz.
Flujo principal: seleccionar el preset y mostrar el valor.
Alternativa: ajustar con el deslizador. Error: los valores fuera del rango se limitan mediante el controlador existente.
