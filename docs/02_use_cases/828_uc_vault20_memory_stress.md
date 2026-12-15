# UC 828: verificar memoria de la bóveda

Actor: mantenedor. Precondición: catálogo de prueba disponible.
Postcondición: presupuesto de PCM y referencias verificados.

```mermaid
flowchart LR
  M[Mantenedor] --> V((Verificar memoria))
  V --> C((Cargar clips))
  V --> B((Liberar referencias))
```

```mermaid
sequenceDiagram
  participant T as Prueba
  participant R as Repositorio
  participant S as Selector
  T->>R: Cargar 64 activos
  T->>S: Seleccionar PCM audible
  S-->>T: Referencias
  T->>R: Eliminar activos
  R-->>T: Catálogo vacío
```

Flujo principal: cargar, medir y eliminar. Alternativas: omitir pistas
silenciadas y activos sin PCM.
