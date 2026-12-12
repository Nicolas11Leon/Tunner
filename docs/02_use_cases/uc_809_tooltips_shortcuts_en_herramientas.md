# Caso de Uso UX-11: descubrir atajos desde controles de herramientas

## Diagrama de casos de uso

```mermaid
flowchart LR
  musician[Músico] --> hover[Enfocar o señalar control]
  hover --> tooltip[Ver acción y atajo registrado]
  musician --> press[Presionar atajo existente]
  press --> action[Ejecutar acción de herramienta]
```

## Diagrama de secuencia

```mermaid
sequenceDiagram
  actor Músico
  participant UI as Control de herramienta
  participant Spec as Catálogo de atajos
  participant Action as MainShellShortcuts
  Músico->>UI: Enfoca o señala control
  UI->>Spec: Lee etiqueta del atajo registrado
  Spec-->>UI: Devuelve texto canónico
  UI-->>Músico: Muestra tooltip accesible
  Músico->>Action: Presiona la tecla indicada
  Action-->>Músico: Ejecuta la acción ya vinculada
```

## Precondiciones

- La herramienta tiene un atajo registrado.
- El control está habilitado y visible.

## Flujo principal

1. El músico señala o enfoca una pestaña o botón del Quick Action Dock.
2. La interfaz muestra su nombre y el atajo existente.
3. El músico puede activar el control con el ratón o presionar la tecla indicada.

## Flujos alternativos y de error

- Si la herramienta no tiene atajo, se conserva el tooltip descriptivo actual.
- Si el control está deshabilitado, el tooltip no habilita la acción.
- Una tecla no registrada no se muestra como atajo.

## Postcondiciones

La acción mantiene exactamente su comportamiento previo; solo aumenta su descubribilidad.
