# Caso de Uso UC-274: Aislamiento de adaptadores de Terminal OS (ARCH-10)

- **ID:** `UC-274`
- **Actor primario:** Raíz de composición de Tunner (Flutter o headless)
- **Objetivo:** Construir Terminal OS con adaptadores explícitos manteniendo su núcleo desacoplado de infraestructura.
- **Precondiciones:** Los puertos de dominio de Terminal OS y los adaptadores concretos necesarios están disponibles.
- **Postcondiciones:** El kernel ejecuta comandos con las dependencias inyectadas; cada recurso se libera por un propietario definido.

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  Root[Raíz de composición app] --> UC1((Componer Terminal OS))
  Operator[Usuario o cliente MCP] --> UC2((Ejecutar comando))
  CI[Compuerta de arquitectura] --> UC3((Verificar frontera y regresiones))
  subgraph App[lib/app]
    Adapter[Adaptadores concretos]
  end
  subgraph Core[core/terminal]
    Kernel[Kernel y handlers dependientes de puertos]
  end
  UC1 --> Adapter --> Kernel
  UC2 --> Kernel
  UC3 --> Kernel
```

## Diagrama de Flujo / Secuencia

```mermaid
sequenceDiagram
  participant R as Raíz de composición (app)
  participant A as Adaptador Terminal OS (app)
  participant K as TunnerOsKernel (core)
  participant H as AudioDspCommandHandler (core)
  participant P as Puertos de dominio
  R->>A: Construye implementaciones y define ownership
  R->>K: Inyecta bridge, runner y cadena DSP
  K->>K: Registra handlers sin crear infraestructura
  R->>K: execute("dsp bench")
  K->>H: Despacha comando
  H->>P: Solicita benchmark mediante runner y chain
  P-->>H: Resultado o dependencia ausente
  H-->>R: Resultado explícito del comando
  R->>A: dispose()
  A->>A: Libera una vez los recursos de su propiedad
```

## Flujo principal

1. La raíz de composición construye el bridge concreto de audio, el runner de cómputo y la cadena DSP.
2. La raíz los entrega al kernel por contratos de dominio y conserva ownership de los recursos concretos.
3. El kernel registra handlers y despacha comandos sin importar infraestructura.
4. El handler ejecuta el trabajo mediante los puertos inyectados y devuelve el resultado.
5. Al cerrar, la raíz libera una vez cada dependencia que creó.

## Flujos alternativos / error

- **A1 — DSP no configurado:** `dsp bench` devuelve un error claro; no construye una cadena implícitamente.
- **A2 — Servicio de hardware ausente:** los comandos dependientes informan que el servicio no está conectado; los comandos independientes siguen disponibles.
- **E1 — Falla el comando:** el error mantiene el contrato observable del resultado de terminal y no cambia ownership.
- **E2 — Cierre repetido:** la composición ignora la segunda disposición sin liberar dos veces el mismo recurso.
