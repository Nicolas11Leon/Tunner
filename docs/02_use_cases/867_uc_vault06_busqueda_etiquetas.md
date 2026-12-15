# VAULT-06: Etiquetar y buscar activos

## Actor y objetivo
El músico encuentra activos por texto, etiquetas, tempo, tonalidad y duración.

```mermaid
flowchart LR
  M((Músico)) --> B([Buscar activos])
  M --> E([Editar etiquetas])
  B --> C([Consultar catálogo])
  E --> G([Guardar catálogo])
```

## Precondiciones
La bóveda tiene un catálogo cargado.

## Flujo principal
El músico introduce criterios, consulta los resultados y edita las etiquetas de un activo. El catálogo guarda las etiquetas y permite encontrarlas al buscar.

```mermaid
sequenceDiagram
  actor M as Músico
  participant UI as Bóveda
  participant V as ViewModel
  participant C as Catálogo
  M->>UI: Introduce consulta
  UI->>V: Filtra criterios
  V-->>UI: Activos coincidentes
  M->>UI: Edita etiquetas
  UI->>V: Guarda etiquetas
  V->>C: Actualiza y persiste
  C-->>V: Resultado
```

## Flujos alternativos y errores
Un criterio numérico inválido no coincide con activos. Cancelar el editor conserva las etiquetas. Una consulta vacía muestra todos los activos del tipo seleccionado.

## Postcondiciones
El filtro se aplica sin modificar audio; las etiquetas confirmadas quedan en los metadatos del catálogo.
