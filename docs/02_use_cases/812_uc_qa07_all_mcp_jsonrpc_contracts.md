# UC-812: Verificar contratos JSON-RPC del catálogo MCP completo

## Objetivo

Validar que el servidor describe las herramientas registradas y responde de forma consistente ante solicitudes inválidas sin ejecutar sus operaciones.

## Actores

- **Actor primario:** suite de contratos JSON-RPC.
- **Sistema:** bootstrap Tunner MCP, registry y dispatcher.

## Precondiciones

1. Se construye el registry con el perfil completo en modo headless.
2. El dispatcher usa un logger silencioso y un workspace temporal.
3. El handshake `initialize` completa antes de llamadas ordinarias.

## Postcondiciones

- Los descriptores de las herramientas cumplen el contrato público.
- Las entradas inválidas se rechazan con código/id/cuerpo correcto.
- Ningún handler de producción se ejecuta por las solicitudes inválidas.
- El workspace temporal queda eliminado.

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  Suite[Suite de contratos] -->|initialize| Dispatcher[Dispatcher MCP]
  Suite -->|tools/list| Registry[Registry completo]
  Suite -->|tools/call inválido| Dispatcher
  Dispatcher -->|descriptores| Suite
  Dispatcher -->|error JSON-RPC o error MCP| Suite
  Dispatcher -.->|no invoca| Handler[Handler de herramienta]
```

## Flujo Principal y Alternativos

1. La suite crea workspace, facade, registry y dispatcher.
2. Envía `initialize` y verifica la respuesta correlacionada.
3. Solicita `tools/list` y verifica el catálogo completo, nombres únicos y schemas.
4. Para cada herramienta envía `arguments` no objeto y comprueba `-32602` con el mismo id.
5. Para cada parámetro requerido omite ese campo y verifica `result.isError`.
6. **Alternativa:** un schema inválido (tipo incorrecto, requerido ausente de propiedades) falla el assert con el nombre de la herramienta.
7. **Error:** toda excepción de setup propaga el fallo del test; `tearDown` intenta limpiar el workspace temporal.

```mermaid
sequenceDiagram
  participant T as Suite
  participant D as Dispatcher
  participant R as Registry
  participant H as Handler
  T->>D: initialize(id)
  D-->>T: result(id, protocolVersion, capabilities)
  T->>D: tools/list(id)
  D->>R: listTools()
  R-->>D: descriptores completos
  D-->>T: result(id, tools)
  loop cada herramienta y sus campos requeridos
    T->>D: tools/call(id, name, argumentos inválidos)
    D->>R: validar envelope/schema
    R-->>D: error o rechazo previo al handler
    D-->>T: respuesta con el mismo id
  end
  Note over D,H: Los argumentos del contrato son inválidos; el handler no se ejecuta.
```
