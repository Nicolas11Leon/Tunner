# UC-219: Capturar audio con frecuencia de muestreo efectiva y pipeline sin copias

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-219-EFFECTIVE-SAMPLE-RATE-CAPTURE`
- **Nombre Canonico:** Capturar audio del microfono propagando la frecuencia de muestreo efectiva al DSP
- **Fase Asociada:** Fase P1 (Auditoria v2, A2-US-1.9)
- **Actor Principal:** Musico / Estudiante
- **Actores Secundarios:** Hardware de microfono, Sistema Operativo, Plugin `record`, Isolate DSP
- **Estado:** Approved

---

## 1. Descripcion Breve y Proposito

Mientras el musico afina, el sistema determina la frecuencia de muestreo con la que la plataforma realmente entrega el audio y la usa en todo el pipeline DSP, de modo que el tono mostrado sea exacto (menos de 1 cent) aunque la plataforma negocie una frecuencia distinta de la solicitada. El audio viaja al Isolate DSP con una unica copia por bloque.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Actor((Musico))
    SO((Sistema Operativo))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local)"]
        UC1(["UC-219: Capturar con frecuencia efectiva"])
        Neg(["Negociar frecuencia con la plataforma"])
        Med(["Medir caudal real (SampleRateEstimator)"])
        Pipe(["Pipeline DSP sin copias (worker)"])
        Restart(["Reiniciar worker conservando la frecuencia"])
    end
    Actor --> UC1
    SO --> UC1
    UC1 --> Neg
    UC1 --> Med
    UC1 --> Pipe
    UC1 -. caida del worker .-> Restart
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El usuario concedio el permiso de microfono.
2. `PitchDetectorService.startRecording` fue invocado con una frecuencia solicitada (por defecto 44100 Hz).

### 3.2 Postcondiciones
1. El worker analiza con la frecuencia efectiva vigente; `PitchDetectorService.effectiveSampleRate` la refleja.
2. Cada bloque cruzo el limite de Isolates con una unica copia; el worker no reservo memoria $O(N)$ en regimen estacionario.
3. Tras cualquier reinicio del worker el nuevo worker uso la frecuencia efectiva vigente.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Musico
    participant PD as PitchDetectorService
    participant E as StudioAudioInputEngine
    participant P as Plugin record / SO
    participant W as Isolate DSP (PitchAnalysisPipeline)

    U->>PD: startRecording(sampleRate: 44100)
    PD->>W: spawn + handshake (perfil, filtro, 44100)
    PD->>E: startCapture(44100)
    E->>E: negociar (recorte 48000 en iOS/macOS)
    E->>P: startStream(RecordConfig negociada)
    E-->>PD: effectiveSampleRate
    PD->>W: int (frecuencia efectiva) si difiere
    loop cada bloque PCM16
        P-->>E: Uint8List
        E->>E: SampleRateEstimator.addSamples
        E-->>PD: AudioPcmFrame(sampleRate = efectiva)
        alt frame.sampleRate cambio
            PD->>W: int (nueva frecuencia)
        end
        PD->>W: TransferableTypedData (1 copia)
        W->>W: decodificar, condicionar in situ, MPM con scratch
        W-->>PD: pitch, clarity, rms, ventana (TransferableTypedData)
        PD-->>U: tono en cents (UI)
    end
    Note over W: Caida del worker
    PD->>W: nuevo spawn + handshake con la frecuencia efectiva vigente
```

---

## 5. Flujo Principal de Eventos (Happy Path)

1. El musico inicia la escucha; el servicio levanta el worker y espera su handshake.
2. El motor negocia la frecuencia con la plataforma y arranca el stream con la negociada.
3. El servicio comunica la efectiva al worker antes del primer bloque.
4. Cada bloque se transfiere al worker con una copia; el worker lo decodifica y analiza con scratch preasignado.
5. El estimador mide el caudal; si confirma dos veces una frecuencia estandar distinta, los cuadros siguientes la llevan y el servicio la reenvia al worker (que reajusta ventana y hop).
6. La UI recibe tono, claridad y ventana de telemetria.

---

## 6. Flujos Alternativos y Excepciones

### Flujo Alternativo A1: La plataforma recorta la frecuencia (iOS/macOS)
- Si se solicita mas de 48000 Hz, el motor solicita y reporta 48000 Hz.

### Flujo Alternativo A2: La plataforma entrega otra frecuencia estandar
- Tras ~4 s el estimador corrige 44100 a 48000 (o viceversa) y el worker reajusta; hasta entonces se usa la negociada.

### Flujo de Excepcion E1: Caida del Isolate DSP
- El servicio reinicia el worker (maximo 3 veces) y le envia la frecuencia efectiva vigente, no la solicitada.

### Flujo de Excepcion E2: Medida fuera de tolerancia o estancamiento transitorio
- Se conserva la frecuencia negociada; nunca se ajusta a un valor dudoso.

---

## 7. Criterios de Calidad y No Negociables Asociados

- **Exactitud:** error menor a 1 cent hasta 2 kHz a 16000, 44100 y 48000 Hz.
- **Copias:** una por bloque de entrada y una por ventana de telemetria.
- **CPU:** sin busy-waiting ni asignaciones $O(N)$ en regimen estacionario.
- **Documentacion:** derivacion de constantes en DOC-AUDIO-2026-109.
