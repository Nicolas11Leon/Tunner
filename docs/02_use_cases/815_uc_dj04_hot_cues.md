# UC-815: Gestionar Hot Cues

## Diagrama de casos de uso
```mermaid
flowchart LR
  DJ[DJ] --> Set[Registrar o saltar a cue]
  DJ --> Edit[Editar color y etiqueta]
  DJ --> Clear[Borrar cue]
  DJ --> Keys[Asignar atajos]
```

## Diagrama de secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant UI as Consola
  participant VM as Controlador
  participant Store as Catálogo local
  DJ->>UI: Pulsar pad
  UI->>VM: Activar slot
  alt Vacío
    VM->>VM: Registrar posición
    VM->>Store: Guardar si existe ruta
  else Registrado
    VM->>VM: Saltar a posición y reproducir
  end
  DJ->>UI: Editar o borrar
  UI->>VM: Actualizar cue
  VM->>Store: Guardar si existe ruta
```

## Precondiciones
Deck disponible y slot entre 1 y 8.

## Postcondiciones
El deck refleja el cue actualizado y el catálogo local conserva los cambios cuando hay ruta.

## Flujo principal
1. El DJ pulsa un pad vacío.
2. La consola registra su posición.
3. El DJ edita color y etiqueta.
4. Al pulsar de nuevo, la reproducción salta al cue.

## Flujos alternativos y de error
- Una pulsación larga borra el cue.
- Una pista sin ruta mantiene los datos durante la sesión.
- Una restauración inválida se omite y una carga posterior invalida resultados antiguos.
