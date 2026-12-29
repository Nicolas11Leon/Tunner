# Caso de Uso 226: Efectos DSP y Consola DJ sobre el Grafo de Audio Nativo

- **ID:** `UC-226`
- **Historia Relacionada:** `A2-US-4.8` (`#348`)
- **Actor Principal:** Interprete / DJ (`DjConsoleViewModel` / `DjConsoleHeadlessController`)
- **Actores Secundarios:** Motor Nativo `libtunner_audio_engine` (`tunner_dj_fx.c` / `tunner_audio_engine.c`), `DjDeckAudioService`, `IrConvolutionProcessor`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    DJ["Usuario / Controlador DJ"]
    Callback["Callback Pull-Graph Real-Time (C11)"]

    subgraph DSP["Grafo de Audio y Efectos DJ (A2-US-4.8)"]
        UC1(("UC-226.1: Cargar Pista con loop=false"))
        UC2(("UC-226.2: Aplicar EQ Biquad LR4 y Filtro Bipolar"))
        UC3(("UC-226.3: Modular Tempo WSOLA y Sinc"))
        UC4(("UC-226.4: Aplicar Reverb 8x4 y Convolucion FFT"))
        UC5(("UC-226.5: Conmutar Bypass Crossfade y Fader dB"))
        UC6(("UC-226.6: Validar calidad WSOLA por ratio y estéreo"))
    end

    DJ --> UC1
    DJ --> UC2
    DJ --> UC3
    DJ --> UC4
    DJ --> UC5
    QA["QA / Corpus determinista"] --> UC6
    Callback --> UC2
    Callback --> UC3
    Callback --> UC4
    Callback --> UC5
    Callback --> UC6
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant UI as Consola DJ (ViewModel / Controls)
    participant Service as DjDeckAudioService / Processor
    participant FFI as NativeAudioEngineFfi (SPSC)
    participant Graph as TunnerAudioEngine + tunner_dj_fx (C11)

    UI->>Service: loadDeckTrack(deckId, loop: false)
    Service->>FFI: setTrackLoop(track, false)
    UI->>Service: setDeckVolume(deckId, faderPos)
    Service->>FFI: setTrackGainDb(track, faderPosToDb(pos), rampMs: 5.0)
    UI->>Service: setEqGains / toggleEqKill / setChannelFilter
    Service->>FFI: setTrackEqBand / setTrackFilter (con estado biquad persistente)
    UI->>Service: toggleKeyLock / adjustPitch / setReverbSend
    Service->>FFI: setTrackTimePitch(WSOLA + Sinc) / setBusReverb(Freeverb 8+4)
    Graph->>Graph: Pull fuentes -> detectar ataque -> WSOLA estéreo/Sinc -> EQ LR4 -> Filter -> Delay -> Pan dB -> Bus Reverb/FFT -> Limiter
    QA->>Graph: Renderizar corpus por bloques y ratios 0.5/0.85/1.15/2.0
    Graph-->>QA: PCM estéreo incremental y métricas de referencia
    QA->>QA: Comparar pitch, duración, transientes y balance L/R
    Note over Graph: Cero malloc/free en callback; crossfade suave en bypass
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- El motor nativo `TunnerAudioEngine` ha sido inicializado con memoria preasignada para pistas, buses y buffers DSP (`EQ`, `Filter`, `Delay`, `Sinc`, `WSOLA`, `Freeverb`, `FFTConvolver`).
- Las fuentes de audio de Deck A y Deck B han sido cargadas en formato PCM `float32` o archivo local con `loop: false` por defecto.

### Postcondiciones
- El procesamiento de EQ de 3 bandas y filtro bipolar mantiene continuidad de fase y memoria entre bloques consecutivos sin reinicios ni clics.
- El ajuste de tempo con Key-Lock activo preserva el tono fundamental mediante WSOLA sin cortes entre tramas, y con Key-Lock desactivado remuestrea mediante nucleo *windowed-sinc* con filtro anti-aliasing.
- La correlación WSOLA usa ambos canales; ante un ataque detectado dentro del avance de análisis, alinea la ventana candidata al instante de salida esperado dentro de la tolerancia de búsqueda existente.
- El reverberador Freeverb/Schroeder procesa 8 filtros peine en paralelo y 4 paso-todo en serie; la convolucion por IR opera en dominio frecuencial FFT en $O(N \log M)$.
- El cambio de estado de bypass aplica un crossfade suave libre de clics y el fader de volumen opera en escala logaritmica dB con piso de silencio en $-96.0\text{ dB}$.
- La validación de WSOLA mide el procesador persistente con tonos, señales polifónicas y transientes; los resultados quedan registrados junto con ratio, bloques, sample rate y entorno.

---

## 4. Flujo Principal

1. Al cargar una pista en Deck A o Deck B, `DjDeckAudioService` y el grafo nativo configuran la reproduccion con `loop: false` por defecto.
2. El usuario ajusta el fader de volumen de canal; el controlador convierte la posicion normalizada a ganancia en decibelios y la envia por la cola SPSC con rampa lineal por muestra.
3. El usuario ajusta las perillas de EQ (`LOW`, `MID`, `HIGH`), interruptores `KILL` o la perilla `FILTER` bipolar (`LPF`/`HPF`); el motor actualiza los coeficientes biquad y rampas en caliente conservando los retardos internos (`z1`, `z2`) de cada deck.
4. Si el usuario modifica el tempo (`pitchMultiplier`), el bloqueo de tono o la tonalidad, la pista pasa por una sola cadena: WSOLA estira `tempo / tono` y el remuestreador *windowed-sinc* lee a `ritmo = tono` (ADR 0365). La tonalidad nunca cambia el tempo. Con `p = 2^(semitonos/12)`, el tono es `p` con `KEY LOCK` activo y `tempo * p` con `KEY LOCK` desactivado; la canción avanza a `tempo` en los dos casos. WSOLA compara ambos canales, detecta ataques mediante la energía de derivada y alinea la ventana al tiempo de salida nominal dentro de ±256 muestras. Con tempo 1 y sin tonalidad, y sin haberlos cambiado desde que se cargó la canción, la pista suena idéntica muestra a muestra.
5. Si se activa el envio de reverb o convolucion en bus, el motor procesa las reflexiones mediante Freeverb (8 combs + 4 all-pass) o el convolucionador particionado por FFT.
6. Al activar o desactivar el bypass de un efecto, la senal transiciona mediante un crossfade por muestra entre senal seca y procesada.
7. La suite determinista procesa cada ratio soportado usando bloques completos y parciales sin reiniciar el estado; QA compara pitch estacionario, duración, transientes y energía por canal contra la señal de referencia.
8. Los cambios de ratio durante reproducción conservan el estado persistente, y EOF/silencio generan salida finita sin retener audio obsoleto.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Fin de pista con `loop: false`):** Al alcanzar el final de las muestras cargadas sin loop activo, la pista emite silencio limpio (`0.0`) y detiene el avance sin reiniciar ciclicamente.
- **FA-02 (Convolucion con IR o senal vacia):** Si la senal de entrada o la respuesta al impulso esta vacia, `IrConvolutionProcessor` y `TunnerFftConvolver` retornan buffer vacio o senal seca sin divisiones por cero ni asignaciones invalidas.
- **FA-03 (Parametro no finito o fuera de rango):** Valores `NaN`, infinitos o relaciones de tempo extremas se acotan a rangos seguros (`[0.5, 2.0]` para tempo/rate, `[-96.0, 24.0] dB` para ganancia).
- **FA-04 (Silencio o referencia con energía insuficiente):** La métrica de pitch se marca no aplicable; el test sigue verificando salida finita, estado incremental y balance energético sin dividir por energía cero.
- **FA-05 (Desbalance de canales):** Si la correlación o energía de salida altera la diferencia L/R de la referencia más allá de la tolerancia caracterizada, la prueba falla y se investiga el selector de coincidencia WSOLA antes de ajustar el algoritmo.
- **FA-06 (Pista sin efectos):** Una orden de delay, Beat FX, pulso de Beat FX o tempo a una pista que no tiene ese efecto no se encola: `tunner_engine_enqueue_command` devuelve `TUNNER_ENGINE_ERR_TRACK_WITHOUT_FX`. Tienen efectos las pistas 0 a 3 y las de los platos A y B (7 y 8).
