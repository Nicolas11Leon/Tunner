# Documentacion Tecnica: Efectos DSP y Consola DJ sobre el Grafo de Audio (A2-US-4.8)

- **ID del Documento:** `DOC-AUDIO-2026-A2-US-4-8`
- **Titulo Oficial:** `Procesadores DSP de Efectos, Reverberacion, Convolucion FFT, WSOLA, Sinc y Consola DJ sobre el Grafo de Audio Nativo`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-28`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura DSP y Consola DJ Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define el diseno matematico, nativo (C11) y de dominio/presentacion (Dart) para la integracion real de los efectos de audio y la Consola DJ sobre el grafo de audio pull de **Tunner** (`libtunner_audio_engine`). Resuelve la desconexion historica en la que la ecualizacion de 3 bandas y el filtro bipolar de la consola DJ solo afectaban la grabacion offline (`Solo grabacion`) y empleaban filtros de un polo sin memoria entre bloques, ademas de eliminar el comportamiento de bucle forzado (`loop: true`) en los decks.

La solucion incorpora en `native/engine/tunner_dj_fx.h` y `native/engine/tunner_dj_fx.c` (integrados dentro del grafo `tunner_audio_engine`) filtros biquad Direct Form II Transposed con estado persistente por deck, red Isolator Linkwitz-Riley de 4to orden (24 dB/oct), filtro bipolar resonante LPF/HPF con crossfade suave de bypass, remuestreo *windowed-sinc* polifasico con filtro anti-aliasing, estiramiento temporal WSOLA con preservacion de pitch, reverberacion estereo Freeverb/Schroeder de 8 filtros peine y 4 paso-todo, y convolucion particionada por FFT con complejidad $O(N \log M)$. Asimismo, conecta todos los controles de `lib/features/dj_console/` a este motor con ley de fader calibrada en dB y `loop: false` por defecto.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Antes de esta iteracion:
1. `DjAudioProcessor.apply3BandEq` y `applyBipolarFilter` reiniciaban sus variables de estado (`lpLow = 0.0`, `prev = 0.0`) en cada invocacion de bloque, introduciendo discontinuidades de fase y clics audibles en procesamiento por streaming.
2. Las perillas de `DjVerticalChannelStrip` etiquetaban EQ y filtro como `(Solo grabacion)` porque la reproduccion en vivo (`DjDeckAudioService`) solo delegaba volumen, rate y seek a `audioplayers`, sin grafo DSP audible.
3. `DjDeckAudioService.loadDeckTrack` fijaba `loop: true` de forma incondicional en todas las cargas de archivo, bytes WAV o demo groove.
4. `SchroederReverbEngine` operaba con 4 combs y 2 all-pass, y `IrConvolutionProcessor.convolve` realizaba convolucion directa en el tiempo $O(N \cdot M)$.
5. Los faders de canal de la consola DJ usaban ganancia lineal en lugar de escala logaritmica en decibelios, y el cambio de tempo carecia de WSOLA para Key-Lock y de remuestreo sinc limitado en banda.

### 2.2 Fundamento Teorico / Fisico / Matematico

1. **Filtros Biquad (Direct Form II Transposed) y Red Isolator Linkwitz-Riley (LR4):**
   Cada seccion biquad de segundo orden evalua:
   $$y[n] = b_0 x[n] + z_1[n-1], \quad z_1[n] = b_1 x[n] - a_1 y[n] + z_2[n-1], \quad z_2[n] = b_2 x[n] - a_2 y[n]$$
   Los estados $(z_1, z_2)$ por canal permanecen intactos cuando se actualizan coeficientes o entre bloques consecutivos.
   La red Isolator LR4 divide el espectro en $f_{c1} = 250\text{ Hz}$ y $f_{c2} = 2500\text{ Hz}$ mediante pares Butterworth en cascada ($Q = 1/\sqrt{2}$), cumpliendo la invariante de suma plana:
   $$|H_{\text{LP}}(j\omega)^2 + H_{\text{HP}}(j\omega)^2| \equiv 1.0 \quad \forall \omega$$
   Con filtro paso-todo de segundo orden en $f_{c2}$ aplicado a la banda grave, las tres salidas (`low`, `mid`, `high`) mantienen coherencia de fase para reconstruccion unitaria sin rizado y atenuacion de $24\text{ dB/oct}$ en corte (`KILL`).

2. **Filtro Bipolar de Canal (LPF / HPF Resonante):**
   Para $p \in [-1.0, 1.0]$:
   - $p < 0$ (Low-Pass): $f_c(p) = \operatorname{clamp}(20000 \cdot 10^{2.52 p}, 60, 20000)\text{ Hz}$, $Q = 1.0$.
   - $p > 0$ (High-Pass): $f_c(p) = \operatorname{clamp}(20 \cdot 10^{2.78 p}, 20, 12000)\text{ Hz}$, $Q = 1.0$.
   - $|p| \le 0.001$: crossfade suave hacia bypass (`wet -> 0.0`).

3. **Remuestreo Windowed-Sinc Bandlimited:**
   Nucleo de interpolacion de $2M = 32$ taps con ventana Blackman-Harris de 4 terminos ($-92\text{ dB}$ de rechazo de lobulos laterales):
   $$h(t) = f_c \cdot \operatorname{sinc}(f_c \cdot t) \cdot w_{\text{BH}}(t), \quad f_c = \min\left(1.0, \frac{0.90}{r}\right)$$
   donde $r = f_{\text{playback}}$ es la razon de velocidad de lectura. Al reducir $f_c$ inversamente con $r > 1.0$, toda energia por encima de la nueva frecuencia de Nyquist queda atenuada antes del muestreo, previniendo aliasing.

4. **Time-Stretch WSOLA (Waveform Similarity Overlap-Add):**
   - Ventana de analisis/sintesis Hann de longitud $W = 1024$ muestras con salto de sintesis fijo $H_s = W / 2 = 512$ muestras (garantizando condicion COLA $\sum_k w[n - k H_s] \equiv 1.0$).
   - Salto nominal de analisis $H_a = \operatorname{round}(H_s \cdot \tau)$, donde $\tau \in [0.25, 4.0]$ es la razon de estiramiento.
   - Busqueda del desplazamiento optimo $\delta^* \in [-256, +256]$ que maximiza la correlacion cruzada normalizada respecto a la continuacion natural de la trama previa:
     $$\rho(\delta) = \frac{\sum_{k=0}^{L_c-1} x[p_a + \delta + k] \cdot r[k]}{\sqrt{\left(\sum x^2\right)\left(\sum r^2\right) + \epsilon}}$$
   De este modo el tempo varia por $\tau$ manteniendo intacto el periodo fundamental $T_0 = 1/f_0$ sin cortes entre tramas.

5. **Reverberador Freeverb / Schroeder (8 Combs + 4 All-Pass):**
   - 8 filtros peine paralelos con amortiguación paso-bajo de un polo (tuning base a $44.1\text{ kHz}$: $\{1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617\}$ muestras, escalados por $f_s / 44100$, suma normalizada por $1/8 = 0.125$).
   - 4 filtros paso-todo en serie (tuning base a $44.1\text{ kHz}$: $\{556, 441, 341, 225\}$ muestras, $g = 0.5$).
   - Decorrelacion estereo mediante *spread* de $23$ muestras (escalado por $f_s / 44100$) en el canal derecho.

6. **Convolucion Particionada por FFT ($O(N \log M)$):**
   Para una senal de longitud $N$ y una respuesta al impulso de longitud $M$:
   Se particiona $h[n]$ en $P = \lceil M / B \rceil$ bloques de tamano $B$, con FFT de tamano $N_{\text{fft}} = 2B$. Cada bloque de entrada $X_m[k]$ se almacena en una linea de retardo frecuencial (FDL) y se acumula $Y_m[k] = \sum_{p=0}^{P-1} X_{m-p}[k] \cdot H_p[k]$, seguido de IFFT y suma por solapamiento (*Overlap-Add*). La complejidad total pasa de $O(N \cdot M)$ a $O(N \log B + N \cdot \lceil M/B \rceil)$, y a $O(N \log M)$ cuando $B \sim M$.

7. **Ley de Fader en dB y Crossfade de Bypass:**
   Para posicion de fader $u \in [0.0, 1.0]$:
   $$G_{\text{dB}}(u) = \begin{cases} -96.0\text{ dB}, & u \le 0.004 \\ 40.0 \cdot \log_{10}(u), & u > 0.004 \end{cases}, \quad g_{\text{lin}} = \begin{cases} 0.0, & G_{\text{dB}} \le -96.0 \\ 10^{G_{\text{dB}} / 20.0}, & G_{\text{dB}} > -96.0 \end{cases}$$
   Y para bypass sin clics, cada modulo aplica $y[n] = (1 - m[n]) \cdot x_{\text{dry}}[n] + m[n] \cdot x_{\text{wet}}[n]$ donde $m[n]$ avanza linealmente entre $0.0$ y $1.0$ durante $5\text{ ms}$.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Estado Persistente de Filtros):** Los filtros EQ de 3 bandas y filtro bipolar conservan sus registros internos de retardo entre bloques sucesivos para cada deck independiente.
- **REQ-02 (Sinc y WSOLA):** El remuestreador sinc atenua contenido sobre Nyquist ante razones $> 1.0$; WSOLA altera velocidad manteniendo frecuencia fundamental dentro de tolerancia de pitch sin discontinuidades entre tramas.
- **REQ-03 (`loop: false` por Defecto):** Toda carga de pista en decks DJ (`DjDeckAudioService`, `MemoryDjDeckAudioPlayer`, `TunnerAudioEngine`) inicia con `loop: false` salvo solicitud explicita.
- **REQ-04 (Reverb 8+4 y Convolucion FFT):** El motor de reverb cuenta con 8 combs paralelos + 4 all-pass en serie; `IrConvolutionProcessor` y `TunnerFftConvolver` implementan convolucion particionada por FFT $O(N \log M)$ exacta respecto a la convolucion lineal.
- **REQ-05 (Bypass Suave y Fader dB):** Toda transicion de bypass ejecuta crossfade por muestra sin clics; el fader opera en escala dB hasta $-96.0\text{ dB}$ de silencio digital.
- **REQ-06 (Conexion Real en `dj_console`):** `DjConsoleViewModel` y `DjDeckAudioService` despachan EQ, filtro, delay, reverb, key-lock WSOLA, loop y fader en dB al grafo nativo y al procesador persistente sin etiquetas engañosas de `(Solo grabacion)`.

### 3.2 Casos de Borde y Condiciones de Error
- Entradas con `NaN` o infinitos en coeficientes o muestras se sanean a `0.0` antes de escribir en registros de retardo de filtros IIR.
- Convolucion de senales cortas ($N, M \le 64$) o buffers vacios gestionada sin desbordamientos de indice.
- El tempo fuera de $[0.5, 2.0]$ y la tonalidad fuera de $\pm 12$ semitonos se acotan. WSOLA y el remuestreador acotan sus razones a $[0.25, 4.0]$.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa Nativa (`native/engine/`)
- `native/engine/tunner_dj_fx.h` / `native/engine/tunner_dj_fx.c`:
  - `TunnerBiquad`, `TunnerDjDeckEq` (LR4 3-band isolator), `TunnerBipolarFilter`, `TunnerStereoDelay`, `TunnerSincResampler`, `TunnerWsolaStretcher`, `TunnerFreeverb` (8 combs + 4 all-pass), `TunnerFftConvolver` (Radix-2 FFT + FDL), `TunnerBypassCrossfader`.
- `native/engine/tunner_audio_engine.h` / `native/engine/tunner_audio_engine.c`:
  - Integracion por pista (`eq`, `filter`, `delay`, `sinc`, `wsola`, `loop_enabled = 0`) y por bus (`reverb`, `convolver`), comandos SPSC dedicados y API FFI directa para DSP determinista.
- `hook/build.dart` y `native/engine/CMakeLists.txt`: compilacion C11 conjunta de `tunner_audio_engine.c` y `tunner_dj_fx.c`.

### 4.2 Capa de Dominio y Datos (`lib/core/audio/` y `lib/features/dj_console/`)
- `lib/core/audio/domain/reverb/schroeder_reverb_engine.dart`: actualizado a topologia canonica Freeverb/Schroeder de 8 combs paralelos + 4 all-pass en serie con crossfade suave de bypass.
- `lib/core/audio/domain/reverb/ir_convolution_processor.dart`: actualizado a convolucion particionada por FFT Radix-2 $O(N \log M)$.
- `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`: bindings FFI para los comandos de EQ, filtro, delay, WSOLA/sinc, reverb bus, convolver, bypass crossfade y loop, mas helpers de acceso directo DSP.
- `lib/features/dj_console/domain/`:
  - `dj_fader_law.dart`: conversion canonica dB <-> posicion de fader <-> ganancia lineal.
  - `dj_audio_processor.dart`: cadenas biquad persistentes por deck A/B, bypass crossfade suave, integracion de WSOLA/sinc/reverb.
  - `i_dj_deck_audio_player.dart` y `dj_deck_audio_graph_port.dart`: contrato de efectos sobre el grafo compatible con mocks existentes.
- `lib/features/dj_console/data/dj_deck_audio_service.dart`: `loop: false` por defecto y despacho hacia `NativeAudioEngineFfi` + `IStudioAudioEngine`.
- `lib/features/dj_console/presentation/`: `DjConsoleViewModel`, `DjVerticalChannelStrip`, `DjStudioWorkstationView`, `DjConsoleModal` conectados al grafo real con medicion en dB y sin etiquetas de `(Solo grabacion)`.

### 4.3 Cadena de tempo y tono (ADR 0365)
`native/engine/tunner_audio_engine_time_pitch.c` une las dos etapas en las pistas de memoria o de archivo con efectos (0 a 3, 7 y 8). Con $p = 2^{s/12}$ para $s$ semitonos y tempo $v$:

| Magnitud | Con bloqueo | Sin bloqueo |
|---|---|---|
| Tono que suena | $p$ | $v \cdot p$ |
| Estiramiento de WSOLA | $v / p$ | $1 / p$ |
| Ritmo del remuestreador | $p$ | $v \cdot p$ |

Combinar $v \in [0.5, 2]$ con $p \in [0.5, 2]$ da razones de $0.25$ a $4$. Cada etapa informa de las muestras que le faltan (`tunner_sinc_input_needed`, `tunner_wsola_input_needed`), así que no se acumula ni se descarta audio. La cadena trabaja en trozos de 512 muestras de salida y lee por adelantado: como mucho $16 \cdot v/p$ más el mayor de $1280$ y $512 \cdot v/p$ muestras de la canción.

La duración del delay y del eco cambia con un cruce de 5 ms entre la lectura vieja y la nueva.

Coste medido el 2026-12-28 en un i5-10300H con gcc y las opciones de `hook/build.dart`, mediana de cinco repeticiones, en nanosegundos de procesador por muestra de salida (bloques de 256, pista 0):

| Medida | Antes | Después |
|---|---|---|
| Remuestreador solo, ritmo 1,05 | 1640 (1632 a 1670) | 242 (242 a 248) |
| Remuestreador solo, ritmo 0,93 | 1623 (1616 a 1714) | 243 (239 a 243) |
| Motor, tempo 1 | 161 (160 a 162) | 164 (163 a 164) |
| Motor, tempo 1,05 con bloqueo | 246 (246 a 247) | 470 (470 a 474) |
| Motor, tempo 1,05 sin bloqueo | 1815 (1800 a 1894) | 483 (481 a 485) |

Con bloqueo cuesta más que antes porque ahora pasa siempre por las dos etapas. A 48 000 Hz, 470 ns por muestra son un 2,3 % de un núcleo.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia:** Bloques de 128 a 512 muestras a 48 kHz (2.67 ms a 10.67 ms), cero `malloc`/`free` dentro de `tunner_engine_render_block`.
- **Complejidad de Convolucion:** Convolucion por FFT particionada verificada en orden $O(N \log M)$ frente a $O(N \cdot M)$ para IRs de varios miles de muestras.
- **Continuidad de Fase:** Discontinuidad maxima en frontera de bloque $< 10^{-4}$ bajo seno continuo con filtros activos.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] `test/features/dj_console/a2_us_4_8_dj_effects_graph_test.dart`: valida filtros biquad persistentes, remuestreo sinc, WSOLA, `loop: false`, reverb 8+4, convolucion FFT $O(N \log M)$, crossfade de bypass y fader dB.
- [ ] Compilacion C11 con `gcc` y `clang` (`-std=c11 -Wall -Wextra`).
- [ ] Verificacion con `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-fatal-infos` y `flutter test test/features/dj_console/ test/features/audio_synthesizer/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Audio EQ Cookbook*, Robert Bristow-Johnson (RBJ).
2. *DAFX: Digital Audio Effects*, Udo Zölzer (Wiley, 2nd Ed.).
3. *An Overlap-Add Technique Based on Waveform Similarity (WSOLA) for High Quality Time-Scale Modification of Speech*, Verhelst & Roelands, ICASSP 1993.
4. *Freeverb3 / Jezar's Freeverb Schroeder-Moorer Topology*, CCRMA Stanford (*Physical Audio Signal Processing*, Julius O. Smith III).
5. *Non-Uniform and Uniform Partitioned Convolution*, Gardner, W. G., *Efficient Convolution without Input-Output Delay*, JAES 1995.
