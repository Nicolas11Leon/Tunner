# UC 823: Validar mezcla continua

## Actor
Sistema de CI

## Casos de uso
```mermaid
flowchart LR
  CI((CI)) --> A((Iniciar sesión))
  CI --> B((Cambiar tempo y loops))
  CI --> C((Verificar salida))
```

## Secuencia
```mermaid
sequenceDiagram
  participant CI
  participant VM as Consola
  participant E as Motor
  CI->>VM: Cargar y activar decks
  CI->>VM: Cambiar tempo y loops
  VM->>E: Aplicar controles
  CI->>E: Renderizar bloques
  E-->>CI: Muestras de salida
  CI->>CI: Verificar energía y finitud
```

## Precondiciones
Motor nativo disponible y señales sintéticas preparadas.

## Flujo principal
Renderizar una sesión virtual, variar controles y comprobar ambos canales.

## Flujos alternativos y errores
El motor ausente o una salida inválida hacen fallar la prueba.

## Postcondiciones
El motor se libera y la prueba informa el resultado.
