# Especificacion Tecnica: NSDF por FFT, Ventana Adaptativa, Descarte de Backlog y Refinamiento Espectral > 2 kHz

## Metadatos del Documento

- **ID del Documento:** `DOC-AUDIO-2026-112`
- **Titulo Oficial:** `NSDF mediante Teorema de Wiener-Khinchin por FFT, Ventana Adaptativa por Instrumento, Descarte de Backlog y Refinamiento Espectral > 2 kHz`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-01`
- **Ultima Modificacion:** `2026-12-01`
- **Fase Asociada:** `Fase P1 (Auditoria v2 - A2-US-1.12 / Issue #321)`
- **Autor / Revisor Principal:** `Equipo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

La evaluacion directa en el dominio temporal de la Normalized Square Difference Function (NSDF) tiene complejidad $O(N \cdot L)$, consumiendo ~7.1-7.6 ms por hop a 44.1/48 kHz y ~29 ms por hop a 96 kHz, mientras una ventana fija de `4096` muestras impone ~92.9 ms de latencia fisica incluso para guitarra o voz. Ademas, `NativeDspFfiBridge` no se instanciaba dentro del Isolate DSP en tiempo real, el trabajador DSP carecia de politica de descarte ante congestion de cola, y los picos estrechos por encima de 2 kHz presentaban sesgo fino residual (`DSP-02`).

Esta especificacion formaliza: (1) el calculo exacto de NSDF en $O(N \log N)$ por el teorema de Wiener-Khinchin usando FFT real empaquetada en C99 (`libtunner_dsp`) dentro del Isolate DSP y un fallback equivalente en Dart puro; (2) la ventana adaptativa segun la frecuencia minima del instrumento (`2048` para instrumentos $\ge 55\text{ Hz}$ y `4096` bajo `55 Hz` a 44.1/48 kHz) con hop en tiempo real de `256-512` muestras; (3) el descarte de frames obsoletos en cola para preservar la latencia en tiempo real; y (4) el refinamiento espectral con ventana de Hann por encima de `2000 Hz`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
1. **Costo cuadratico de la NSDF temporal:** para $N = 4096$ y $\tau_{\max} = \lceil 48000 / 25 \rceil = 1920$, el lazo directo ejecuta $\approx 6 \times 10^6$ multiplicaciones-acumulaciones por hop.
2. **Bridge FFI desconectado del Isolate DSP:** `PitchDetectorService._dspWorkerEntryPoint` instanciaba `PitchAnalysisPipeline()` sin `INativeDspBridge`.
3. **Ventana fija sobredimensionada para instrumentos medios/agudos:** una guitarra ($E_2 = 82.41\text{ Hz}$) o voz ($65\text{ Hz}$) solo requieren $\ge 2.25$ periodos ($\approx 1456\text{--}1846$ muestras a 48 kHz), por lo que `2048` muestras reducen a la mitad la latencia de ventana frente a `4096`.
4. **Acumulacion de cola (backlog) sin cota de frescura:** si el Isolate DSP recibe bloques mas rapido de lo que logra procesarlos, la cola del `ReceivePort` introduce latencia creciente.
5. **Sesgo fino $> 2\text{ kHz}$ (`DSP-02`):** cerca de Nyquist ($F^\sharp_7, B_7$ a 48 kHz con serie armonica $1/\sqrt{h}$), el retardo entero $\tau \approx 12\text{--}16$ equivale a $> 100\text{ cents/muestra}$ y la atenuacion de banda del nucleo Lanczos-8 introduce un desplazamiento de $+4\text{ a }+5\text{ cents}$.

### 2.2 Fundamento Teorico / Fisico / Musical

**1. Autocorrelacion lineal exacta por Wiener-Khinchin:**
Para $x[0 \dots N-1]$ y retardo maximo $\tau_{\max} \le N - 2$, se rellena con ceros hasta una potencia de dos $M \ge N + \tau_{\max}$ (e.g. $M = 2N$ para ventanas potencia de dos). Al evitar la superposicion circular ($j + \tau < M$ siempre que $j < N$ y $\tau \le \tau_{\max}$), la autocorrelacion lineal resulta exactamente:
$$r(\tau) = \sum_{j=0}^{N-1-\tau} x[j]\,x[j+\tau] = \frac{1}{M} \sum_{k=0}^{M-1} |X[k]|^2 e^{+i 2\pi k \tau / M}$$
Como $x[n] \in \mathbb{R}$, el calculo se realiza mediante una FFT compleja de tamano $K = M/2$ empaquetando $z[m] = x[2m] + i\,x[2m+1]$, reduciendo a la mitad las operaciones trigonometricas. El denominador de la NSDF permanece en $O(1)$ por retardo via sumas prefijo de energia $E[k] = \sum_{j=0}^{k-1} x[j]^2$:
$$r'(\tau) = \frac{2\,r(\tau)}{E[N-\tau] + E[N] - E[\tau]}$$

**2. Ventana adaptativa por frecuencia minima ($f_{\text{umbral}} = 55.0\text{ Hz} = A_1$):**
Para garantizar al menos $P_{\min} = 2.25$ periodos de la fundamental mas grave esperada $f_{\min}^{\text{ventana}}$:
$$N(f_s, f_{\min}) = 2^{\lceil \log_2(P_{\min} \cdot f_s / f_{\text{eff}}) \rceil}$$
donde $f_{\text{eff}} = 27.5\text{ Hz}$ ($A_0$) si el instrumento/modo cubre frecuencias $< 55.0\text{ Hz}$ (bajo electrico 41.2 Hz, contrabajo 30.87 Hz, tuba 43.65 Hz, piano de cola 27.5 Hz, modo universal sin aislamiento), o $f_{\text{eff}} = 55.0\text{ Hz}$ ($A_1$) para instrumentos con $f_{\min} \ge 55.0\text{ Hz}$ (guitarra 82.41 Hz / 74.17 Hz con margen, voz 65 Hz, chelo 65.41 Hz / 58.87 Hz, violin 196 Hz, flauta 261.63 Hz). Esto produce $N = 2048$ a 44.1/48 kHz para guitarra/voz y $N = 4096$ bajo $55\text{ Hz}$.

**3. Hop en tiempo real acotado:**
$$H = \operatorname{clamp}(N / 4,\; 256,\; 512)$$
Mantiene cadencia de actualizacion $\approx 10.7\text{--}11.6\text{ ms}$ a 48/44.1 kHz ($86\text{--}94\text{ Hz}$ de refresco) independientemente de si la ventana es `2048` o `4096`.

**4. Refinamiento espectral $> 2000\text{ Hz}$:**
Por encima de $2000\text{ Hz}$, la distancia al segundo armonico ($2f_0 - f_0 > 2000\text{ Hz}$) supera decenas de lobulos principales de la ventana de Hann de longitud $N$ ($\Delta f_{\text{lobulo}} = 4 f_s / N \approx 47\text{ Hz}$ para $N=4096, f_s=48\text{ kHz}$). Una busqueda local refinada del maximo de la DTFT con ventana de Hann alrededor de la estimacion MPM $f_{\text{MPM}}$ elimina la deriva por atenuacion Lanczos cerca de Nyquist manteniendo la inmunidad a saltos de octava del MPM.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** `native/dsp/` exporta `tunner_nsdf_fft` (y `tunner_nsdf_fft_scratch_size`) en doble precision sin asignaciones dinamicas internas.
- **REQ-02:** `McleodPitchMethod.computeNsdf` utiliza `bridge.computeNsdf` cuando `bridge != null && bridge.isNativeAvailable`; si no hay libreria nativa, ejecuta su implementacion equivalente Wiener-Khinchin por FFT real empaquetada en Dart puro con `McleodScratch` (cero asignaciones $O(N)$ en regimen estacionario).
- **REQ-03:** `PitchDetectorService` instancia `NativeDspFfiBridge` dentro del Isolate DSP, respeta la carga segura por bundle (A2-US-0.8, permitiendo inyeccion explicita `nativeLibraryPath` para pruebas) y libera los buffers nativos al detener el worker.
- **REQ-04:** `PitchAnalysisPipeline` adapta `windowSize` y `hopSize` ($256\text{--}512$) al perfil del instrumento activo sin realocar innecesariamente cuando el tamano de ventana no cambia.
- **REQ-05:** `PitchDetectorService` aplica una politica de descarte de backlog basada en antiguedad del frame (`maxFrameAgeMs = 45 ms`) y control de cuadros en vuelo (`maxInFlightFrames = 4`), contabilizando `droppedBacklogFrames`.
- **REQ-06:** `McleodPitchMethod.estimatePitch` aplica refinamiento espectral con ventana de Hann cuando `pitchHz > 2000.0` siempre que exista un pico espectral local consistente en la vecindad de $f_{\text{MPM}}$.

### 3.2 Casos de Borde y Condiciones de Error
- **Buffer pequeno ($N < 64$):** retorna `unpitched` de forma segura.
- **Libreria nativa ausente o corrupta:** `NativeDspFfiBridge` cae limpiamente al fallback FFT en Dart puro.
- **Rafagas sincronas dentro del presupuesto temporal (pruebas deterministas):** frames con antiguedad $\le 45\text{ ms}$ no se descartan falsamente.
- **Senal $> 2\text{ kHz}$ con fundamental debil o ruido:** el refinamiento espectral se acota a $\pm 35\text{ cents}$ alrededor de $f_{\text{MPM}}$ y exige maximo local interior para no desviarse hacia armonicos ni ruido.

---

## 4. Diseño Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)
- `INativeDspBridge.computeNsdf(Float64List input, Float64List nsdfOut, int maxLag)` y `NativeDspBridgeFallback`.
- `McleodPitchMethod` + `McleodScratch` (buffers FFT reales preasignados).
- `TunerDspConstants.subBassThresholdHz`, `realtimeHopSamples`, `analysisWindowSamples(sampleRate, {minFrequencyHz})`.
- `InstrumentAcousticFilterConfig.adaptiveWindowMinFrequencyHz` y `PitchAnalysisPipeline`.
- Cero dependencias de `dart:io`, `dart:ffi`, `dart:isolate` o `package:flutter/` en `domain/`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- `native/dsp/tunner_dsp.{h,c}`: `tunner_nsdf_fft_scratch_size`, `tunner_nsdf_fft`.
- `NativeDspFfiBridge`: reserva scratch `Pointer<Double>` en `_NativeScratchPool` y ejecuta `tunner_nsdf_fft`.
- `PitchDetectorService`: gestion de ciclo de vida de `NativeDspFfiBridge` en el Isolate DSP, transferencia sin copias redundantes (`TransferableTypedData`) con marca de tiempo y politica de descarte de backlog.

### 4.3 Capa de Presentacion (Presentation Layer)
- `TunerViewModel._syncInstrumentAcousticFilter` propaga `adaptiveWindowMinFrequencyHz` para voz (`65.0 Hz`) e instrumentos especificos.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia de computo NSDF por hop:** reduccion sustancial frente a ~7.1 ms (`O(N*L)` en Dart a 44.1/48 kHz) y soporte en tiempo real a 96 kHz (antes > 136% de presupuesto).
- **Latencia de ventana adaptativa:** `2048` muestras = `42.7 ms` a 48 kHz / `46.4 ms` a 44.1 kHz (primera estimacion $N/2 = 21.3\text{--}23.2\text{ ms}$), hop `512` = `10.7\text{--}11.6\text{ ms}`.
- **Memoria:** cero asignaciones $O(N)$ en regimen estacionario tanto en Dart como en C FFI.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] Paridad numerica entre C FFI `tunner_nsdf_fft` y fallback Pure Dart FFT NSDF (`< 1e-6`).
- [ ] Ventana adaptativa (`2048` para guitarra/voz, `4096` para bajo/contrabajo/piano A0) y hop `256-512`.
- [ ] Politica de descarte de backlog bajo sobrecarga simulada.
- [ ] Refinamiento $> 2\text{ kHz}$ y reactivacion de casos `DSP-02` $> 2\text{ kHz}$ en `pitch_truth_corpus_test.dart`.
- [ ] Benchmarks reales medidos en `docs/spikes/002_pitch_latency_by_platform.md`.

---

## 7. Referencias Tecnicas y Bibliografia

1. Philip McLeod & Geoff Wyvill (2005), *A Smarter Way to Find Pitch*, ICMC.
2. Teorema de Wiener-Khinchin y correlacion lineal por relleno con ceros (Oppenheim & Schafer, *Discrete-Time Signal Processing*).
3. Especificacion `DOC-AUDIO-2026-109` y `Spike 005` del repositorio Tunner.
