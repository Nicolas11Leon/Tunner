# UC 831: recuperar sesión de la bóveda

Actor: músico. Precondición: existe acceso al almacenamiento del proyecto. Postcondición: se recupera la última línea de tiempo guardada o se conserva la inicial.

```mermaid
flowchart LR
  M[Músico] --> E((Editar sesión))
  M --> R((Recuperar sesión))
  E --> G((Guardar automáticamente))
```

```mermaid
sequenceDiagram
  participant M as Músico
  participant V as Bóveda
  participant A as Autosave
  participant D as Disco
  M->>V: Editar línea de tiempo
  V->>A: Enviar estado
  A->>D: Reemplazar archivo
  M->>V: Abrir bóveda
  V->>A: Recuperar
  A->>D: Leer última versión
  D-->>V: Estado válido
```

Flujo principal: editar, guardar y restaurar al abrir. Alternativas: si el archivo está corrupto se conserva la sesión inicial; si falla la escritura se reintenta mientras la bóveda siga abierta.
