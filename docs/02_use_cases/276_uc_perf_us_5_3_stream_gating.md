# UC-276: Gating de streams broadcast de alta frecuencia (PERF-US-5.3)

## Objetivo

Evitar cálculos, asignaciones y despacho que no observa ningún consumidor, preservando el funcionamiento de audio y reloj.

## Actores

- Productor de audio, transporte o señales modulares.
- Suscriptor activo de un stream broadcast.
- Motor de captura/reproducción que debe seguir activo con la UI oculta.

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  Producer[Productor de eventos] --> UC((Emitir evento))
  UC --> Check{¿Destino tiene listener?}
  Check -->|Sí| Deliver[Publicar payload]
  Check -->|No| Skip[Omitir evento y trabajo de despacho]
  Capture[Grabación maestra activa] --> Drain[Drenar ring buffer nativo]
  Drain --> File[Escribir WAV]
```

## Precondiciones

- El productor está inicializado y no fue dispuesto.
- Las rutas de stream y conexiones se registraron normalmente.
- La captura maestra, cuando existe, mantiene su propio estado independiente de los listeners visuales.

## Flujo Principal

1. El productor obtiene los listeners de sus salidas relevantes.
2. Si todas están vacías, omite construir el evento y retorna al siguiente trabajo interno.
3. Si alguna está escuchada, calcula un evento compartido una vez.
4. Publica únicamente en las salidas escuchadas.
5. SignalBus comprueba listeners de cada destino antes de escalar payloads.
6. El reloj y la captura continúan avanzando según su estado activo.

## Diagrama de Secuencia

```mermaid
sequenceDiagram
  participant P as Productor
  participant S as StreamController broadcast
  participant B as SignalBus
  participant D as Destinos
  participant A as Captura de audio
  P->>S: consultar hasListener
  alt sin suscriptores
    S-->>P: false
    P->>P: omitir creación/publicación
  else con suscriptores
    S-->>P: true
    P->>S: publicar evento compartido
  end
  P->>B: emit(source, payload)
  B->>D: consultar listeners del destino
  alt destino escuchado
    B->>D: escalar si aplica y publicar una vez
  else destino silencioso
    B-->>B: omitir escalado y publicación
  end
  A->>A: drenar tap mientras capture activa
```

## Postcondiciones

- Los consumidores activos reciben los eventos con la cadencia y valores previos.
- No se crea ni escala payload para destinos sin consumidores.
- El transporte y la captura activa no se detienen al desaparecer listeners.

## Flujos Alternativos y de Error

- Si un listener se elimina entre dos eventos, el siguiente callback omite esa salida.
- Si source no tiene listeners pero sí un destino escuchado, se enruta al destino sin perder la señal.
- Si no hay destinos escuchados, `SignalBus.emit` retorna sin trabajo de escalado.
- Después de `dispose`, no se publica en controladores cerrados.
