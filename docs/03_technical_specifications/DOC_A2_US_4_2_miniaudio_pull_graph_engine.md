# Documentacion Tecnica: Motor de Audio miniaudio con Grafo Pull, Buses y Limitador Master (A2-US-4.2)

- **ID del Documento:** `DOC-AUDIO-2026-A2-US-4-2`
- **Titulo Oficial:** `Motor de Audio Nativo Real-Time sobre miniaudio con Grafo Pull, Buses y Limitador Look-Ahead`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura DSP y Motor Nativo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define la arquitectura, el modelo matematico DSP y el contrato FFI del motor de audio nativo en tiempo real de **Tunner** (`libtunner_audio_engine`). El componente sustituye el enfoque fragmentado basado en buffers completos y streams de Dart (hallazgos `SYN-17`, `SYN-45`, `SYN-12`, `SYN-13`) por un grafo de procesamiento pull-based en C11 (`fuentes -> pistas -> buses -> master`) integrado con `miniaudio.h` en modo full-duplex.

El motor procesa toda la mezcla interna en buses IEEE-754 `float` de 32 bits sin saturacion intermedia, aplica ganancia en dB mediante rampas lineales por muestra para erradicar el *zipper noise*, implementa paneo estereo de potencia constante, soporta envios auxiliares (*sends*) y logica de *mute/solo*, y situa un limitador *look-ahead* exclusivamente en la etapa Master. La comunicacion de control desde Dart hacia el hilo de audio se realiza mediante una cola SPSC *lock-free* basada en `<stdatomic.h>`, mientras que la telemetria hacia Dart se expone mediante una estructura de medidores en memoria compartida sin asignaciones dinamicas en el callback.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
La auditoria forense v2 identifico cuatro deficiencias estructurales en la cadena de salida de audio:
1. `SYN-17`: Ausencia de motor en tiempo real; `processMasterStereoSamples` carecia de llamadores conectados a la salida audible.
2. `SYN-45`: El enrutamiento entre canales transferia listas completas mediante `Stream` y `notifyListeners`, inviable para audio de baja latencia.
3. `SYN-12`: Suma polifonica sin margen dinamico (*headroom*) en bus flotante y uso de saturacion `tanh` indiscriminada.
4. `SYN-13`: Doble saturacion no lineal (`x / (1 + |x|)` seguida de `tanh`), introduciendo distorsion armonica total (THD) incluso a niveles nominales.

### 2.2 Fundamento Teorico / Fisico / Matematico

1. **Conversion Decibelios a Ganancia Lineal:**
   $$g_{\text{lin}} = \begin{cases} 0.0, & g_{\text{dB}} \le -96.0\text{ dB} \\ 10^{g_{\text{dB}} / 20.0}, & g_{\text{dB}} > -96.0\text{ dB} \end{cases}$$
   El umbral de $-96.0\text{ dB}$ corresponde al piso de ruido de cuantizacion PCM de 16 bits ($-96.33\text{ dB}$) y garantiza silencio digital exacto en atenuacion minima.

2. **Rampa Lineal por Muestra (Eliminacion de Zipper Noise):**
   Para una transicion en $T_{\text{ramp}}$ milisegundos a frecuencia de muestreo $f_s$:
   $$N_{\text{ramp}} = \max\left(1, \operatorname{round}\left(T_{\text{ramp}} \cdot 10^{-3} \cdot f_s\right)\right), \quad \Delta = \frac{v_{\text{target}} - v_{\text{current}}}{N_{\text{ramp}}}$$
   En cada muestra $n$, $v[n] = v[n-1] + \Delta$ hasta completar $N_{\text{ramp}}$ muestras, momento en el que se fija $v = v_{\text{target}}$ exactamente.

3. **Paneo Estereo de Potencia Constante (Equal-Power Panning Law):**
   Para un parametro de paneo normalizado $p \in [-1.0, +1.0]$:
   $$\theta = \frac{p + 1.0}{2.0} \cdot \frac{\pi}{2}, \quad g_L(p) = \cos(\theta), \quad g_R(p) = \sin(\theta)$$
   Cumple la invariante energetica $g_L(p)^2 + g_R(p)^2 = 1.0$ para todo $p$, con atenuacion central exacta de $-3.01\text{ dB}$ ($1/\sqrt{2} \approx 0.70710678$) en $p = 0.0$.

4. **Limitador Look-Ahead en Master (Brickwall Sin Distorsion Nominal):**
   - Retardo de anticipacion (*look-ahead*): $L = \operatorname{clamp}(\operatorname{round}(0.005 \cdot f_s), 1, 512)$ muestras ($5\text{ ms}$ nominales).
   - Techo lineal: $C = 10^{\theta_{\text{dBFS}} / 20.0}$ (por defecto $\theta_{\text{dBFS}} = -0.3\text{ dBFS} \implies C \approx 0.96605$).
   - Detector de pico maximo en ventana deslizante de $L$ muestras futuras:
     $$p_{\text{max}}[n] = \max_{k=0}^{L-1} \max(|x_L[n-k]|, |x_R[n-k]|)$$
   - Ganancia requerida: $g_{\text{req}}[n] = \min\left(1.0, \frac{C}{\max(p_{\text{max}}[n], 10^{-12})}\right)$.
   - Envolvente de ataque rapido ($\tau_{\text{att}} \approx L / 5$) y liberacion exponencial suave ($\alpha_{\text{rel}} = 1 - e^{-1 / (\tau_{\text{rel}} \cdot f_s)}$), con garantia de techo sobre la muestra retardada $y[n] = g[n] \cdot x[n-L]$ tal que $|y[n]| \le C$ cuando el limitador esta habilitado, y transparencia absoluta ($g[n] = 1.0$) cuando la senal no excede el umbral.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Grafo Pull Determinista):** Topologia `Fuentes -> Pistas (16) -> Buses (4) -> Master` ejecutada por bloque mediante `tunner_engine_render_block`.
- **REQ-02 (Headroom en Float y Limitador Unico):** Pistas y buses operan exclusivamente en `float` de 32 bits sin saturacion ni `tanh`. Solo el Master incorpora limitador look-ahead configurable.
- **REQ-03 (Rampas y Paneo):** Ganancia en dB de pistas, sends, buses y master suavizada por muestra; paneo de potencia constante con rampa por muestra en el angulo.
- **REQ-04 (Mute, Solo y Sends):** Soporte de `mute` y `solo-in-place` tanto en pistas como en buses, junto con envios auxiliares de cada pista hacia cualquiera de los 4 buses.
- **REQ-05 (Cola SPSC y Memoria Compartida):** Cola circular lock-free de 1024 comandos (`<stdatomic.h>`) Dart-a-C y struct de medidores preasignado C-a-Dart accesible sin bloqueos ni copias dinamicas.
- **REQ-06 (Zero Allocations en Callback):** Ninguna funcion invocada por el hilo de audio (`tunner_engine_render_block` y callback `miniaudio`) puede invocar `malloc`, `calloc`, `realloc`, `free` o mutexes.
- **REQ-07 (Miniaudio Full-Duplex y Modo Headless):** Soporte de `ma_device_type_duplex` con `miniaudio.h` v0.11.21 (con `MA_NO_RUNTIME_LINKING` en Apple) y funcion pura `tunner_engine_render_block` para validacion determinista sin hardware de audio.

### 3.2 Casos de Borde y Condiciones de Error
- **Cola SPSC llena:** `tunner_engine_enqueue_command` retorna error (`-2`) e incrementa el contador atomico `command_queue_dropped` sin sobreescribir comandos pendientes ni bloquear al productor.
- **Parametros fuera de rango:** Indices de pista/bus invalidos son rechazados con codigo `-1`; valores `NaN` o infinitos en entrada/parametros se sanean a limites seguros.
- **Sin hardware de audio en CI Linux:** `tunner_engine_start_duplex` falla de forma controlada devolviendo codigo negativo de `miniaudio`, permitiendo que el motor permanezca operativo para `tunner_engine_render_block`.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa Nativa (`native/engine/`)
- `native/engine/tunner_audio_engine.h`: Declaraciones C11, constantes matematicas documentadas, enumeraciones de comandos, estructuras POD de comando y medidores compartidos.
- `native/engine/tunner_audio_engine.c`: Implementacion del grafo pull, anillo SPSC atomico, anillos PCM preasignados por pista y captura, limitador look-ahead y dispositivo `miniaudio` full-duplex.
- `native/engine/third_party/miniaudio.h`: Libreria single-header v0.11.21.
- `native/engine/CMakeLists.txt`: Configuracion CMake independiente (C11) como respaldo de compilacion manual.

### 4.2 Gancho Native Assets (`hook/build.dart`)
Compila tanto `tunner_dsp` (`native/dsp/tunner_dsp.c`) como `tunner_audio_engine` (`native/engine/tunner_audio_engine.c`) con estandar `c11` y las librerias/frameworks de cada plataforma objetivo (Linux: `m`, `pthread`, `dl`; Android: `m`, `dl`; macOS/iOS: `CoreFoundation`, `CoreAudio`, `AudioToolbox`, `m`, `pthread`; Windows: enlace estandar).

### 4.3 Capa de Infraestructura / Datos (`lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`)
Wrapper `NativeAudioEngineFfi` en `dart:ffi`:
- Carga segura mediante `@DefaultAsset` de Native Assets o `customLibraryPath` absoluto validado (cumpliendo A2-US-0.8, rechazando rutas relativas o inexistentes).
- API tipada en Dart para crear/destruir el motor, iniciar/detener `duplex`, encolar comandos en dB/pan/mute/solo/send/limiter/fuente senoidal, escribir PCM en anillos de pista, ejecutar `renderBlock` determinista y leer el struct de medidores directamente desde memoria compartida.
- Liberacion determinista mediante `dispose()` y respaldo de seguridad via `Finalizer`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** Tamano de bloque configurable (64 a 512 muestras; a 48 kHz, 128 muestras = 2.67 ms de latencia de buffer) + 5 ms de look-ahead en master.
- **Consumo de CPU:** Cero asignaciones dinamicas y cero `sleep`/bloqueos en el hilo de audio; calculo trigonometrico de paneo solo durante rampas activas.
- **Consumo de Memoria:** Asignacion unica en `tunner_engine_create`; cero crecimiento de memoria durante ejecucion continua.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] Pruebas FFI en `test/features/audio_synthesizer/a2_us_4_2_miniaudio_engine_test.dart` validando grafo pull, rampas por muestra sin zipper noise, paneo constante, buses/sends/mute/solo, limitador look-ahead exclusivo en master, cola SPSC y medidores compartidos.
- [ ] Compilacion nativa verificada mediante `hook/build.dart` y `gcc`/`clang` con `-Wall -Wextra`.
- [ ] Ejecucion limpia de `flutter analyze --no-fatal-infos` y suite de pruebas del repositorio.

---

## 7. Referencias Tecnicas y Bibliografia

1. *miniaudio - Audio playback and capture library (v0.11.21)*, David Reid, MIT-0.
2. *ISO/IEC 9899:2011 (C11) - Section 7.17 Atomics (`<stdatomic.h>`).*
3. *Audio EQ / Dynamics & Look-Ahead Limiting*, Zölzer, U., *DAFX: Digital Audio Effects*.
4. *Especificacion oficial de Dart FFI y Native Assets (`code_assets`, `native_toolchain_c`).*
