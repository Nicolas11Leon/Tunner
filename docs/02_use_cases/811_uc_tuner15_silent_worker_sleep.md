# UC-811: Suspender DSP durante silencio continuo

## Objetivo

Reducir trabajo del worker DSP cuando el micrófono mantiene silencio por al menos 2 s y reanudar el análisis al primer cuadro con señal.

## Actores

- **Principal:** `PitchDetectorService` (productor de cuadros).
- **Secundario:** Isolate DSP de afinación.

## Precondiciones

- La captura está activa.
- Los cuadros incluyen RMS dBFS y timestamp de captura.

## Postcondiciones

- Tras 2 s de silencio se envía un reset único y el worker queda sin mensajes PCM.
- Al volver el sonido, se procesa inmediatamente con estado de análisis limpio.

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  Mic[Micrófono] --> Producer[Productor de cuadros]
  Producer --> UC((UC-811 Reposar DSP en silencio))
  UC --> Worker[Isolate DSP]
```

## Flujo Principal

1. El productor observa cada cuadro y su RMS dBFS.
2. Mientras el RMS está bajo el umbral, acumula duración con timestamps.
3. Al completar 2 s, envía un comando de reposo una sola vez y omite cuadros quietos posteriores.
4. El Isolate resetea estado recursivo y ventanas.
5. Al detectar RMS sobre el umbral, el productor vuelve a enviar cuadros inmediatamente.
6. El worker analiza desde un historial nuevo.

## Diagrama de Secuencia

```mermaid
sequenceDiagram
  participant Mic as Micrófono
  participant Producer as Productor
  participant Worker as Isolate DSP
  loop Antes de 2 s bajo umbral
    Mic->>Producer: cuadro PCM + rmsDb + timestamp
    Producer->>Worker: TransferableTypedData
    Worker-->>Producer: frameComplete / RMS
  end
  Mic->>Producer: cuadro bajo umbral al límite de 2 s
  Producer->>Worker: comando de reposo (una vez)
  Worker->>Worker: resetForSilence()
  Note over Producer,Worker: No se envían cuadros quietos; el Isolate queda ocioso
  Mic->>Producer: primer cuadro sobre umbral
  Producer->>Worker: TransferableTypedData
  Worker->>Worker: analizar con ventana limpia
  Worker-->>Producer: análisis actualizado
```

## Flujos Alternativos y de Error

- **A1: el sonido vuelve antes de 2 s.** Reiniciar el contador y seguir procesando normalmente.
- **A2: el timestamp retrocede.** Reiniciar el origen de la ventana; el tiempo no se acumula hacia atrás.
- **A3: RMS no finito.** Tratar como señal activa y procesar el cuadro.
- **A4: captura se detiene.** Resetear política y limpiar worker mediante el flujo de apagado existente.
