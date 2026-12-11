# Caso de uso 650: Transición de controles de audio

## Actores y diagrama de casos de uso

```mermaid
flowchart LR
    U[Usuario] --> P([Elegir perfil y ajustar transición])
    U --> A([Modificar ganancia o silencio])
    A --> M[Motor de audio local]
```

## Precondiciones
El motor procesa una fuente y recibe comandos válidos.

## Flujo principal
1. El usuario modifica un control de mezcla.
2. El usuario puede elegir una duración de transición entre 1 y 100 ms en preferencias avanzadas; el valor inicial es 5 ms.
3. El motor recibe el objetivo al comienzo de un bloque.
4. El motor interpola desde la ganancia actual hasta el objetivo en cada frame.
5. El motor conserva el objetivo tras finalizar la transición.

## Flujo alternativo y errores
Un nuevo comando antes del final retoma desde el valor corriente. Duraciones no finitas o fuera de rango se ignoran y se conserva la configuración anterior. Un cambio de duración afecta transiciones posteriores. Objetivos inválidos siguen las validaciones existentes; pausa y cambios de fuente no son mute.

## Postcondiciones
La ganancia alcanza el objetivo sin salto instantáneo de control y el procesamiento mantiene memoria acotada.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    actor U as Usuario
    participant C as Cola de comandos
    participant M as Motor de audio
    participant P as Preferencias locales
    U->>C: Elegir duración para el perfil
    C-->>P: Guardar duración tras aceptar el comando
    U->>C: Cambiar ganancia o mute
    C->>M: Entregar objetivo
    loop Cada frame hasta N
        M->>M: Interpolar desde valor actual
    end
    M->>M: Fijar objetivo exacto
```
