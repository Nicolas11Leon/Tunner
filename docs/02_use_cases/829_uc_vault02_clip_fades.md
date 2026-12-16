# UC 829: editar un clip de la bóveda

Actor: músico. Precondición: existe un clip en la línea de tiempo. Postcondición: la edición queda guardada en el proyecto sin alterar la fuente.

```mermaid
flowchart LR
  M[Músico] --> C((Cortar clip))
  M --> F((Editar fundidos))
```

```mermaid
sequenceDiagram
  participant M as Músico
  participant V as Vista
  participant D as Dominio
  M->>V: Elegir corte o fundidos
  V->>D: Aplicar edición
  D-->>V: Proyecto actualizado
  V-->>M: Mostrar línea de tiempo
```

Flujo principal: seleccionar clip, cortar en el cabezal o editar fundidos, guardar cambios. Alternativas: cancelar conserva el proyecto; un corte fuera del clip se ignora.
