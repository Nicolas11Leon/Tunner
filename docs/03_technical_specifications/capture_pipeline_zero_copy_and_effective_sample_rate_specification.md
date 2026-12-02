# Especificacion Tecnica: Pipeline de Captura sin Copias y Frecuencia de Muestreo Efectiva

## Metadatos del Documento

- **ID del Documento:** `DOC-AUDIO-2026-109`
- **Titulo Oficial:** `Pipeline de Captura PCM sin Copias Redundantes, Scratch Preasignado y Frecuencia de Muestreo Efectiva`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-11-30`
- **Ultima Modificacion:** `2026-11-30`
- **Fase Asociada:** `Fase P1 (Estabilidad y Rendimiento - A2-US-1.9 / Issue #318)`
- **Autor / Revisor Principal:** `Equipo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

La ruta de captura del afinador copiaba cada bloque PCM cinco o mas veces entre el plugin de grabacion y el estimador de tono, y suponia que la plataforma entrega la frecuencia de muestreo solicitada. Ambas hipotesis son falsas: los plugins no exponen la frecuencia realmente entregada y el sistema operativo puede negociar otra, lo que desplaza el tono estimado de forma sistematica (146 cents si se asumen 44100 Hz sobre una captura real a 48000 Hz).

Esta especificacion define (a) la propagacion de la frecuencia de muestreo **efectiva** desde la plataforma hasta el worker DSP, incluido el reinicio del worker por caida, (b) una ruta de datos con una unica copia obligatoria por bloque (`TransferableTypedData`) y buffers de trabajo preasignados, y (c) la derivacion matematica de cada constante DSP del worker, que antes carecia de ella (AGENTS.md, seccion 5.3).

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema

1. **Frecuencia solicitada en lugar de efectiva.** `StudioAudioInputEngine` etiquetaba cada `AudioPcmFrame` con el parametro `sampleRate` solicitado. El plugin `record` acepta `RecordConfig.sampleRate` pero ningun backend devuelve la frecuencia entregada; ademas iOS y macOS recortan a 48000 Hz (`sampleRate < 48000 ? sampleRate : 48000` en `RecorderFormatExtension.swift`). El worker recibia la solicitada y nunca la corregia. Tampoco la usaba el `SignalConditioningFilter` (polo del DC-blocker fijo a 44100 Hz).
2. **Copias redundantes.** Por cada bloque de $B$ muestras:
   - `AudioPcmFrame.fromPcm16Bytes`: copia a `Float32List` (1).
   - `_ringBuffer.write(frame.samples)`: copia al anillo, que ningun codigo leia (2).
   - `SendPort.send(Uint8List)`: copia estructurada (3).
   - Worker: fusion con el byte impar pendiente (4, cuando aplica), `convertPcm16BytesToFloats` (5) y `conditionSamples` (6).
   - Telemetria: `List<double>.from(Float64List...)` en el worker (7, con boxing de cada `double`), copia por el puerto (8) y `List<double>.from` en el hilo principal (9).
3. **Asignaciones por estimacion.** `McleodPitchMethod.estimatePitch` reservaba `energyPrefix` ($N+1$), `nsdf`, y tres listas dinamicas de picos en cada llamada, ~43 veces por segundo.

### 2.2 Fundamento Teorico / Fisico / Musical

**Error por frecuencia de muestreo supuesta.** El retardo medido en muestras es $\tau = f_s^{\text{real}}/f_0$. El estimador calcula $\hat f = f_s^{\text{supuesta}}/\tau = f_0 \cdot f_s^{\text{supuesta}}/f_s^{\text{real}}$, de modo que

$$\Delta_{\text{cents}} = 1200 \cdot \log_2\left(\frac{f_s^{\text{supuesta}}}{f_s^{\text{real}}}\right)$$

Para 44100 supuesto sobre 48000 real: $1200 \cdot \log_2(0.91875) = -146.7$ cents. Para 48000 sobre 44100: $+146.7$ cents. El requisito de exactitud (menos de 1 cent hasta 2 kHz) exige $|f_s^{\text{supuesta}}/f_s^{\text{real}} - 1| < 5.8\cdot 10^{-4}$, es decir, la frecuencia debe ser exacta, no aproximada.

**Resolucion de lag y cuantizacion.** Un retardo entero $\tau$ cuantiza la frecuencia en pasos de $\Delta f/f \approx f/f_s$. En cents por muestra de retardo: $\frac{1200}{\ln 2}\cdot\frac{f}{f_s}$.

| $f$ (Hz) | $f_s = 16000$ | $f_s = 44100$ | $f_s = 48000$ |
|---------:|--------------:|--------------:|--------------:|
| 27.5     | 3.0           | 1.08          | 0.99          |
| 440      | 47.6          | 17.3          | 15.9          |
| 4186     | 452           | 164           | 151           |

Valores en cents por muestra de retardo sin interpolacion: en todo el rango la cuantizacion entera es de al menos ~1 cent (y de cientos de cents en el registro agudo), por lo que la interpolacion parabolica (y Lanczos para picos estrechos, ADR 0211 y A2-US-1.10) es imprescindible, y cualquier error en $f_s$ se suma a ella sin atenuacion.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** `IStudioAudioInputEngine.effectiveSampleRate` expone en dominio, sin dependencias de plataforma, la frecuencia (Hz) con que se entrega el PCM. Todo `AudioPcmFrame` emitido lleva ese valor en `sampleRate`.
- **REQ-02:** La frecuencia efectiva se obtiene en dos etapas: (1) **negociacion** previa: la solicitada acotada por el limite conocido del plugin en la plataforma (48000 Hz en iOS/macOS) y esa misma frecuencia se pasa a `RecordConfig`; (2) **medicion** del caudal real con `SampleRateEstimator`, que sustituye a la negociada solo si dos ventanas disjuntas consecutivas confirman el mismo valor estandar distinto.
- **REQ-03:** `PitchDetectorService` reenvia la frecuencia al worker en el handshake, tras `startCapture` y siempre que cambie `frame.sampleRate` (un unico mensaje `int` por cambio, que llega antes del siguiente bloque por orden de mensajes del `SendPort`). Tras un reinicio por caida (`_handleIsolateCrash`) el handshake del nuevo worker envia la efectiva vigente, no la solicitada original.
- **REQ-04:** El worker reajusta la ventana, el hop y el umbral de primera estimacion cuando cambia la frecuencia (seccion 4.4) y usa la frecuencia efectiva en el MPM y en el polo del DC-blocker.
- **REQ-05:** Entre el plugin y el estimador existe **una sola copia obligatoria** por bloque de entrada (`TransferableTypedData.fromList`) y **una sola** por ventana de telemetria. `AudioPcmFrame.samples` es perezoso. El `AudioRingBuffer` sin lectores se elimina (clase y motor en memoria incluidos).
- **REQ-06:** El worker no reserva arreglos de tamano $O(N)$ en regimen estacionario: decodificacion, acondicionamiento (in situ), ventana deslizante, NSDF, energias de prefijo y tablas de picos usan buffers preasignados.

### 3.2 Casos de Borde y Condiciones de Error

- **Medida fuera de toda tolerancia o estancamiento transitorio:** se conserva la frecuencia negociada (fallo seguro: "no corregir").
- **Bytes impares por bloque:** un unico byte pendiente, completado con el primer byte del bloque siguiente (nunca se pierde alineacion).
- **Cambio de frecuencia en vuelo:** se descarta el estado deslizante porque las muestras previas pertenecen a otra base de tiempo.
- **Caida del worker:** el reinicio no reinicia la frecuencia al valor solicitado.
- **Bloque mayor que el scratch:** el decodificador crece una vez; despues no reasigna.
- **Entrada fuera de Nyquist:** el rango $27.5$ a $4186\text{ Hz}$ exige $f_s \ge 2 \cdot 4434.9 = 8870$ Hz (con el margen de +1 semitono); a 8000 Hz el limite superior efectivo es 4000 Hz, fuera de Nyquist para $C_8$; la frecuencia minima soportada de la ruta es 16000 Hz.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)

- `IStudioAudioInputEngine.effectiveSampleRate` (contrato) y `AudioPcmFrame` (metricas en una pasada; `samples` perezoso con `samplesMaterialized` para diagnostico).
- `SampleRateEstimator` (Dart puro): ver 4.2.
- `TunerDspConstants`: constantes con derivacion (4.4).
- `Pcm16ChunkDecoder`: decodificador PCM16 con scratch y un byte pendiente.
- `PitchAnalysisPipeline`: pipeline sincrono (decodificacion, condicionamiento in situ, ventana deslizante, MPM con `McleodScratch`, confirmacion tonal). No depende de `dart:isolate`.
- `McleodScratch`, `McleodPitchMethod.convertPcm16BytesToFloatsInto` y `SignalConditioningFilter.conditionInto`: variantes sin reserva.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

**Estimador de frecuencia efectiva.** Mide $\hat f_s = \sum n_k / (t_k - t_a)$ sobre **ventanas disjuntas** con reloj monotono: $t_a$ es la llegada del bloque que cerro el punto de control anterior (o el fin del calentamiento) y sus muestras no se cuentan. Cada ventana dura al menos `checkpointMicros`; un bloque con $t - t_a \ge 2T$ evalua una sola ventana y reancla. Constantes:

| Constante | Valor | Derivacion |
|---|---|---|
| `warmupMicros` | 500 ms | Pre-buffer en rafaga de hasta ~250 ms (PulseAudio/WASAPI) en la 2a llegada sesgaria +12.5 % la primera ventana; se descarta $2 \times 250$ ms |
| `checkpointMicros` | 2 s | La irregularidad de entrega esta acotada por un bloque ($B/f_s = 1024/44100 = 23.2$ ms); error $\le 23.2\text{ ms}/2\text{ s} = 1.16\%$ |
| `snapTolerance` | 4 % | Pares estandar mas cercanos: 44100 y 48000, razon 1.0884; semidistancia geometrica $\sqrt{1.0884}-1 = 4.3\%$. $4\% < 4.3\%$: ninguna medida se ajusta a dos candidatos; $1.16\% \ll 4\%$ |
| `requiredConsecutiveAgreements` | 2 | Un estancamiento de $s$ segundos sesga la ventana que lo contiene; exigir dos ventanas disjuntas ajustadas al mismo valor evita corregir por un evento puntual. La correccion llega a los 4.5 s como minimo (hasta entonces, hasta 146 cents de error si 44100 vs 48000 Hz). Tras `setInputDevice` o reinicio se crea un estimador nuevo y el lapso se repite |
| `maxCheckpoints` | 4 (8 s) | Acota el trabajo; despues el estimador deja de consumir CPU |

`StudioAudioInputEngine` negocia, mide, reetiqueta los cuadros y registra un aviso al corregir. El limite 48000 Hz de iOS/macOS se inyecta (`platformMaxSampleRate`) a partir de `defaultTargetPlatform`.

**Propiedad y flujo de buffers (sin copias redundantes).**

```
plugin Uint8List (propiedad del plugin/engine)
   |-- AudioPcmFrame.rawBytes (misma referencia, sin copia)
   |        |-- rmsDb/peakDb: una pasada, sin reservas
   |        '-- samples: Float32List solo si un consumidor lo lee (rack)
   '-- TransferableTypedData.fromList([rawBytes])   <- COPIA 1 (entrada)
            |  send (transferencia, sin copia estructurada)
            v
      worker: materialize().asUint8List()           (toma de propiedad, sin copia)
            |-- Pcm16ChunkDecoder.decode  -> scratch Float64 (conversion, no copia extra)
            |-- conditionInto in situ (mismo scratch)
            |-- setRange a ventana deslizante (memcpy tipado)
            '-- McleodScratch (NSDF, prefijos, picos) sin reservas
      ventana de telemetria: setRange -> _telemetryWindow (scratch)
            '-- TransferableTypedData.fromList([ventana]) <- COPIA 2 (salida)
            v
      hilo principal: materialize().asFloat64List()  (sin copia)
```

Reglas de propiedad: (i) un `TransferableTypedData` es de un solo uso (se crea uno por mensaje y nunca se reutiliza); (ii) `fromList` copia, de modo que el `Uint8List` del cuadro y los scratch del worker siguen siendo reutilizables; (iii) los `Float64List` devueltos por el decodificador, la NSDF con scratch y la ventana de telemetria son vistas validas solo hasta la siguiente llamada; (iv) la ventana entregada a `onAudioWindowCaptured` es un `Float64List` recien materializado de propiedad del consumidor (el `TunerViewModel` la retiene).

Comparacion de copias por bloque de entrada: antes 3 (cuadro, anillo, puerto) en el hilo principal mas 3 en el worker (fusion impar, conversion, condicionamiento); ahora 1 copia (transferencia) y 0 asignaciones en el worker. Por ventana de telemetria: antes 3 copias con boxing de `double`; ahora 2 copias tipadas (instantanea en scratch y transferencia).

**Worker.** `_dspWorkerEntryPoint` es una carcasa fina: traduce `TransferableTypedData`, `int`, `MicrophoneCalibrationProfile` e `InstrumentAcousticFilterConfig` a llamadas de `PitchAnalysisPipeline`.

### 4.3 Capa de Presentacion (Presentation Layer)

Sin cambios de widgets. `TunerViewModel` sigue recibiendo `List<double>` en `onAudioWindowCaptured`; el valor es ahora un `Float64List`.

### 4.4 Derivacion de las Constantes DSP del Worker

Todas dependen de la frecuencia efectiva $f_s$. Rango de diseno: $f_{\min} = 27.5$ Hz ($A_0$) a $f_{\max} = 4186$ Hz ($C_8$).

**Ventana de analisis $N$.** Debe contener al menos $k = 2.25$ periodos de $A_0$ para que la NSDF en $\tau_{A_0} = f_s/27.5$ disponga de mas de un periodo de solapamiento ($N - \tau \ge 1.25\,\tau$). $N$ es la menor potencia de dos $\ge \lceil 2.25 \cdot f_s/27.5 \rceil$:

| $f_s$ (Hz) | $\tau_{A_0}$ (muestras) | minimo | $N$ | $N/f_s$ (ms) | $f_s/N$ (Hz) |
|-----------:|------------------------:|-------:|----:|-------------:|-------------:|
| 16000 | 581.8 | 1310 | 2048 | 128.0 | 7.81 |
| 44100 | 1603.6 | 3608 | 4096 | 92.9 | 10.77 |
| 48000 | 1745.5 | 3928 | 4096 | 85.3 | 11.72 |
| 96000 | 3490.9 | 7855 | 8192 | 85.3 | 11.72 |

El valor previo fijo $N = 4096$ solo era correcto a 44100 y 48000 Hz; a 96000 Hz contenia 1.17 periodos de $A_0$ y no resolvia las notas por debajo de $2.25 \cdot 96000/4096 = 52.7$ Hz. El umbral de 4096 queda como caso particular de la formula.

**Latencia.** La latencia de analisis es $N/f_s$ (85 a 128 ms) y la de captura un bloque ($1024/44100 = 23.2$ ms). El objetivo "sub-10 ms" de AGENTS.md 4.1 aplica a buffers de captura y reloj; la resolucion fisica de $A_0$ (periodo $1/27.5 = 36.4$ ms) impide que una estimacion fiable del registro grave sea menor que ~2 periodos (73 ms). Se reporta tono confirmado a partir de $N/2$ para el registro agudo (ver abajo).

**Hop $H = N/4$.** Solapamiento del 75 %. A 44100 Hz: $H = 1024$ muestras = 23.2 ms, ~43 estimaciones/s, por encima de 30 fps de la UI y dando al `ToneLockTracker` (2 cuadros) una confirmacion en ~46 ms. Con $H = N/2$ la latencia de confirmacion crece a ~93 ms; con $H = N/8$ el costo $O(N \cdot \tau_{\max})$ por estimacion se duplica sin informacion nueva apreciable. A 96000 Hz, $H = 2048$ = 21.3 ms, manteniendo una cadencia temporal casi constante.

**Umbral de primera estimacion $N/2$.** A 44100 Hz son 2048 muestras (46.4 ms), con $\ge 1.28$ periodos de $A_0$ y $> 10$ periodos de $C_4$: el registro agudo se confirma en la mitad de tiempo, el grave alcanza resolucion plena con la ventana llena ($N/f_s$). Por debajo de $N/2$ el solapamiento a $\tau_{\max}$ es insuficiente.

**Ventana de telemetria $= 1024$.** $2^{10}$ (FFT radix-2) con resolucion espectral $f_s/1024 = 43.07$ Hz a 44100 Hz, adecuada para el medidor de espectro y el reconocimiento de acordes, no para la estimacion de tono (tarea de la NSDF).

**`minClarity` $= 0.65$.** Para una senal periodica de potencia $S$ y ruido blanco incorrelado de potencia $N_p$, el pico de la NSDF es

$$r'(\tau) = \frac{2\sum x_j x_{j+\tau}}{\sum (x_j^2 + x_{j+\tau}^2)} \to \frac{2S}{2(S + N_p)} = \frac{1}{1 + N_p/S}$$

Despejando $\mathrm{SNR} = S/N_p = c/(1-c)$. Con $c = 0.65$: $\mathrm{SNR} = 1.857$ ($+2.69$ dB). El suelo admite tonos con ese ruido en banda; los perfiles de instrumento aplican `minClarity` propio (0.70 a 0.82). Con $c = 0.40$ (valor por defecto del MPM) la SNR seria $0.667$ ($-1.76$ dB), insuficiente para rechazar voz hablada y ruido.

**`leftoverBytes` (un byte).** Una muestra PCM16 ocupa 2 bytes; $\text{len} \bmod 2 \in \{0, 1\}$. Basta conservar a lo sumo 1 byte ($O(1)$) y completar $v = b_{lo} \mid (b_{hi} \ll 8)$ con el primer byte del bloque siguiente, en lugar de fusionar buffers de $O(n)$.

**Capacidad de picos de `McleodScratch`.** Un lobulo positivo exige $\ge 1$ muestra $> 0$ y los lobulos se separan por $\ge 1$ muestra $\le 0$; en $N-1$ valores de NSDF caben $\le \lceil (N-1)/2 \rceil$ lobulos. Capacidad: $\lfloor N/2 \rfloor + 2$.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** el cambio no anade latencia: el reenvio de frecuencia es un mensaje `int` y la transferencia elimina una copia estructurada por bloque.
- **Consumo de CPU:** el worker pasa de asignar ~$N$ doubles (energias, NSDF) mas tres listas dinamicas por estimacion a cero asignaciones $O(N)$ en regimen estacionario; el estimador de frecuencia se detiene tras 8 s.
- **Consumo de Memoria:** determinista. Scratch del worker a 44100 Hz: ventana $4096 \cdot 8 = 32$ KiB, decodificador $4096 \cdot 8 = 32$ KiB, MPM $(4097 + 4096) \cdot 8 + 2 \cdot 4096 \cdot 4 + 2050 \cdot (4 + 8 + 8) = 139312\text{ B} \approx 136$ KiB, ventana de telemetria $1024 \cdot 8 = 8$ KiB: ~208 KiB constantes.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] `test/core/audio/a2_us_1_9_effective_sample_rate_capture_test.dart`: estimador (ajuste, tolerancia, correccion tras 2 confirmaciones, resistencia a estancamientos), motor (cuadros etiquetados con la efectiva medida; recorte 48000 de iOS/macOS en `RecordConfig`), `AudioPcmFrame` perezoso.
- [x] `test/features/tuner/a2_us_1_9_zero_copy_capture_pipeline_test.dart`:
  - derivacion de constantes (ventana, hop, umbral, SNR de `minClarity`, desplazamiento de 146 cents);
  - decodificador (cortes impares equivalentes al flujo completo; scratch sin reasignacion);
  - MPM con y sin scratch bit a bit identicos; sin reasignacion en regimen estacionario;
  - exactitud $< 1$ cent a 16000, 44100 y 48000 Hz (82.41, 261.63, 440 y 1046.5 Hz), $A_0$ a 44100, 48000 y 96000 Hz;
  - contraste: analizar una captura de 48000 Hz asumiendo 44100 Hz da $-146$ cents;
  - servicio con Isolate real: efectiva (48000) distinta de la solicitada (44100) llega al worker y al tono; cambio en vuelo se reenvia una sola vez; la entrada usa `TransferableTypedData` en el 100 % de los bloques y ninguna copia estructurada; los cuadros no materializan `Float32List`; el worker reiniciado tras una caida recibe la efectiva vigente.
- [x] Regresion: `test/features/tuner`, `test/core/audio`, `test/golden_acoustic`, `test/features/modular_rack` en verde.

---

## 7. Referencias Tecnicas y Bibliografia

1. McLeod, P. y Wyvill, G. (2005). *A Smarter Way to Find Pitch.* ICMC.
2. Dart API: `TransferableTypedData`, `Isolate`, `SendPort`.
3. `record_ios` / `record_macos`: `RecorderFormatExtension.swift` (limite de 48000 Hz).
4. ADR 0218: Pipeline de captura sin copias y frecuencia de muestreo efectiva.
5. `DOC-AUDIT-2026-002`, hallazgos de captura y DSP.
