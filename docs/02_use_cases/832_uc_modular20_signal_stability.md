# UC 832: verificar cadenas del Rack

Actor: mantenedor. Precondición: puertos compatibles registrados. Postcondición: las señales respetan ganancias y no hay ciclos.

```mermaid
flowchart LR
  M[Mantenedor] --> V((Validar cadena))
  V --> G((Verificar ganancias))
  V --> C((Rechazar ciclos))
```

```mermaid
sequenceDiagram
  participant T as Prueba
  participant B as Bus
  participant N as Nodos
  T->>B: Emitir PCM
  B->>N: Entregar señal escalada
  N->>B: Reenviar
  B-->>T: Resultado final
```

Flujo principal: emitir bloques y comparar la salida. Alternativas: una conexión silenciada no entrega eventos; un ciclo se rechaza.
