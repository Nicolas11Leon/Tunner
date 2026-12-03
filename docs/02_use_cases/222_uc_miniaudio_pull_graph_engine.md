# Caso de Uso 222: Motor de Audio Nativo Real-Time con Grafo Pull, Buses y Limitador Master

- **ID:** `UC-222`
- **Historia Relacionada:** `A2-US-4.2` (`#342`)
- **Actor Principal:** Sistema de Audio de Tunner (Dart / Controlador de Estudio)
- **Actores Secundarios:** Callback de Audio Real-Time (`miniaudio`), Dispositivo de Hardware Full-Duplex

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Control["Controlador Dart (UI / Secuenciador)"]
    Callback["Hilo Audio Real-Time (miniaudio)"]
    Hardware["Dispositivo Full-Duplex (DAC / ADC)"]

    subgraph Motor["libtunner_audio_engine (C11)"]
        UC1(("UC-222.1: Encolar Comandos SPSC"))
        UC2(("UC-222.2: Renderizar Grafo Pull"))
        UC3(("UC-222.3: Aplicar Limitador Master"))
        UC4(("UC-222.4: Leer Medidores Compartidos"))
        UC5(("UC-222.5: Iniciar/Detener Duplex"))
    end

    Control --> UC1
    Control --> UC4
    Control --> UC5
    Callback --> UC2
    UC2 --> UC3
    UC3 --> Hardware
    Hardware --> Callback
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant Dart as NativeAudioEngineFfi (Dart)
    participant SPSC as Cola SPSC Lock-Free (<stdatomic.h>)
    participant Engine as tunner_engine_render_block (C11)
    participant Limiter as Master Look-Ahead Limiter
    participant Meters as Memoria Compartida (Meters)

    Dart->>SPSC: enqueueCommand(SET_TRACK_GAIN_DB, -6.0 dB, 10 ms)
    Note over SPSC: Escritura atomica release en write_idx
    Engine->>SPSC: drainCommands() al inicio del bloque
    Note over SPSC: Lectura atomica acquire en read_idx
    Engine->>Engine: Pull Fuentes -> Pistas (ramp dB + pan cos/sin + mute/solo)
    Engine->>Engine: Acumular Pistas y Sends en Buses (float sin clipping)
    Engine->>Engine: Sumar Buses activos -> Bus Master (float)
    Engine->>Limiter: processStereo(masterL, masterR) con look-ahead
    Limiter-->>Engine: Salida Master acotada al ceiling
    Engine->>Meters: Actualizar picos, RMS y gain_reduction_db (seq atomic)
    Dart->>Meters: readMeters() en memoria compartida a vsync (sin locks)
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- El motor nativo fue inicializado mediante `tunner_engine_create(sampleRate, blockSize)` con memoria preasignada.
- Los indices de pista (`0..15`) y bus (`0..3`) se encuentran dentro de los limites estaticos del motor.

### Postcondiciones
- Todo comando encolado se aplica mediante rampas por muestra sin saltos abruptos ni *zipper noise*.
- Las senales de pista y bus mantienen linealidad en punto flotante sin saturacion intermedia.
- El bloque Master respeta el techo configurado por el limitador *look-ahead*.
- El callback finaliza sin haber ejecutado ninguna asignacion dinamica de memoria (`malloc`/`free`).

---

## 4. Flujo Principal

1. Dart crea el motor nativo y opcionalmente inicia el dispositivo `miniaudio` full-duplex.
2. Dart encola comandos de configuracion (ganancia en dB, paneo, mute, solo, envios, fuente senoidal, limitador) en la cola SPSC.
3. En cada callback de audio (o llamada explicita a `renderBlock` en pruebas), el motor drena la cola SPSC sin bloqueos.
4. Por cada pista activa y audible segun reglas `mute`/`solo`, el motor extrae muestras de su fuente, aplica rampa de ganancia y paneo de potencia constante por muestra, y suma el resultado a su bus destino y a los buses auxiliares segun sus `sends`.
5. Cada bus activo y audible aplica su propia rampa de ganancia/paneo y se suma en punto flotante al bus Master.
6. El Master aplica su ganancia con rampa y ejecuta el limitador *look-ahead* sobre la salida estereo.
7. El motor publica picos, RMS, reduccion de ganancia y contadores atomicos en la estructura de medidores compartida.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Cola SPSC llena):** Si `write_idx - read_idx == capacity`, el comando no se inserta, se incrementa `command_queue_dropped` y la funcion retorna `-2` sin bloquear.
- **FA-02 (Entorno sin hardware de audio):** Si `tunner_engine_start_duplex` no detecta backend fisico (CI Linux headless), retorna error de `miniaudio` sin abortar el proceso y `renderBlock` sigue funcionando en memoria.
- **FA-03 (Parametro no finito):** Si llega `NaN` o infinito en ganancia o frecuencia, el motor ignora o acota el valor de forma segura para evitar propagacion de `NaN` al bus Master.
