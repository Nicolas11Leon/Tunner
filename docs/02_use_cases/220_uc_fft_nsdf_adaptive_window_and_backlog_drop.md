# UC-220: Detectar tono en tiempo real con NSDF por FFT, ventana adaptativa y descarte de backlog

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-220-FFT-NSDF-ADAPTIVE-WINDOW-BACKLOG`
- **Nombre Canonico:** Detectar tono en tiempo real mediante NSDF por FFT (C FFI / fallback Dart), ventana adaptativa al instrumento y descarte de backlog
- **Fase Asociada:** Fase P1 (Auditoria v2, A2-US-1.12)
- **Actor Principal:** Musico / Estudiante
- **Actores Secundarios:** Microfono del sistema, Isolate DSP (`PitchDetectorService`), Libreria nativa `libtunner_dsp`
- **Estado:** Approved

---

## 1. Descripcion Breve y Proposito

Cuando el musico selecciona un instrumento (por ejemplo guitarra, voz, bajo electrico o piano) e inicia el afinador, el Isolate DSP ejecuta la NSDF en tiempo $O(N \log N)$ usando `libtunner_dsp` por `dart:ffi` (o el fallback FFT equivalente en Dart puro), adapta el tamano de ventana a la tesitura minima del instrumento, mantiene hops cortos de 256 a 512 muestras, refina frecuencias superiores a 2 kHz en el dominio espectral y descarta cuadros atrasados en cola para conservar respuesta en tiempo real.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Musico((Musico))
    LibC((libtunner_dsp C99))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local)"]
        UC1(["UC-220: Detectar tono baja latencia"])
        Adapt(["Adaptar ventana al instrumento"])
        FftC(["Calcular NSDF por FFT C FFI"])
        FftD(["Fallback NSDF por FFT Pure Dart"])
        Drop(["Descartar frames viejos en backlog"])
        Spec(["Refinar espectro > 2 kHz"])
    end
    Musico --> UC1
    UC1 --> Adapt
    UC1 --> FftC
    FftC -. libreria ausente .-> FftD
    FftC --- LibC
    UC1 --> Drop
    UC1 --> Spec
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El servicio `PitchDetectorService` ha iniciado el Isolate DSP y configurado el filtro de instrumento y perfil de calibracion.
2. El flujo de captura entrega cuadros PCM16 con `effectiveSampleRate` conocida.

### 3.2 Postcondiciones
1. La NSDF se calcula en $O(N \log N)$ via C FFI si `libtunner_dsp` esta disponible en el bundle, o mediante FFT en Dart puro sin degradar exactitud.
2. Instrumentos con fundamental minima $\ge 55\text{ Hz}$ usan ventana `2048` (a 44.1/48 kHz); instrumentos bajo `55 Hz` o modo universal usan `4096`.
3. Cuadros que exceden el presupuesto de frescura en cola se descartan para evitar deriva de latencia.
4. Senales por encima de `2 kHz` se refinan espectralmente eliminando el sesgo `DSP-02` cerca de Nyquist.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Musico
    participant VM as TunerViewModel
    participant PD as PitchDetectorService
    participant W as Isolate DSP (Pipeline)
    participant C as NativeDspFfiBridge (C99)

    U->>VM: Selecciona instrumento (ej. Guitarra / Bajo)
    VM->>PD: setInstrumentAcousticFilter(config)
    PD->>W: config
    W->>W: Ajusta ventana (2048 >= 55 Hz, 4096 < 55 Hz) y hop (256-512)
    loop cada cuadro AudioPcmFrame
        PD->>PD: Verifica inFlight y edad de cola
        alt backlog excede presupuesto
            PD->>PD: Descarta cuadro obsoleto (droppedBacklogFrames++)
        else en presupuesto
            PD->>W: TransferableTypedData + timestamp
            alt edad en worker > presupuesto
                W-->>PD: ack dropped
            else fresco
                W->>C: computeNsdf (Wiener-Khinchin FFT)
                alt nativo no disponible
                    W->>W: Fallback FFT Dart puro (McleodScratch)
                end
                opt pitchHz > 2000 Hz
                    W->>W: Refinamiento espectral ventana Hann
                end
                W-->>PD: pitchHz, clarity, rms, ventana
                PD-->>VM: onPitchDetected(pitchHz)
            end
        end
    end
```

---

## 5. Flujo Principal de Eventos (Happy Path)

1. El musico selecciona su instrumento en `TunerViewModel` y activa el afinador.
2. El Isolate DSP inicializa `NativeDspFfiBridge` y configura la ventana adaptativa (`2048` para guitarra/voz, `4096` para bajo/contrabajo/piano) y hop `512` (o `256` a 16 kHz).
3. Cada bloque PCM16 llega al Isolate DSP con marca temporal monotona mediante `TransferableTypedData`.
4. El estimador ejecuta `computeNsdf` en C FFI (`tunner_nsdf_fft`) en $O(N \log N)$ usando buffers preasignados.
5. Si la fundamental detectada supera `2000 Hz`, el estimador aplica refinamiento espectral Hann local y devuelve la frecuencia refinada.

---

## 6. Flujos Alternativos y Excepciones

### Flujo Alternativo A1: Libreria nativa no cargada
- `NativeDspFfiBridge.isNativeAvailable` es `false` (por ejemplo en pruebas sin bundle o plataformas sin `.dylib`). `McleodPitchMethod` ejecuta la ruta FFT equivalente en Dart puro manteniendo paridad numerica.

### Flujo Alternativo A2: Cambio de instrumento en caliente
- Al cambiar entre guitarra (`2048`) y bajo (`4096`), `PitchAnalysisPipeline` reajusta ventana y hop conservando el resto del estado del worker.

### Flujo de Excepcion E1: Sobrecarga de CPU / acumulacion en cola
- Si el worker acumula cuadros cuya antiguedad supera `45 ms`, tanto el productor como el worker descartan cuadros viejos para procesar inmediatamente el audio mas reciente.

---

## 7. Criterios de Calidad y No Negociables Asociados

- **Complejidad:** $O(N \log N)$ por hop en C FFI y en Dart puro.
- **Exactitud:** error $< 1\text{ cent}$ hasta $2\text{ kHz}$ y $< 3\text{ cents}$ por encima de $2\text{ kHz}$.
- **Arquitectura:** capa `domain/` 100% Pure Dart; cero binarios `.so` en la raiz del repositorio.
