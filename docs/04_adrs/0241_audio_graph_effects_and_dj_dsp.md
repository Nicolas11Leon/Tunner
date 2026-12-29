# ADR 0241: Procesamiento de Efectos DSP y Consola DJ sobre el Grafo de Audio Nativo

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `A2-US-4.8`, Issue `#348`, `A2-US-4.2` (`ADR 0237`)
- **Completado por el ADR 0365:** [tempo, tono y efectos en los platos DJ](0365_tempo_tono_y_efectos_en_los_platos_dj.md)

## Contexto

Con la introduccion del motor de audio nativo en tiempo real basado en `miniaudio` y grafo pull (`libtunner_audio_engine`, `ADR 0237`), la infraestructura de mezcla y limitacion master en C11 quedo operativa. Sin embargo, los subsistemas de efectos y la Consola DJ mantenian limitaciones estructurales identificadas en la auditoria forense:

1. **EQ y Filtro de canal no audibles en tiempo real (`SYN-20`):** `DjAudioProcessor` ejecutaba `apply3BandEq` y `applyBipolarFilter` mediante filtros de un solo polo sin estado persistente (`lpLow = 0.0`, `prev = 0.0` en cada llamada), provocando reinicios de fase y clics entre bloques consecutivos, y solo se invocaban al grabar en `DjConsoleViewModel` en lugar de procesarse en vivo sobre el grafo de audio.
2. **Reproduccion en bucle forzado:** `DjDeckAudioService.loadDeckTrack` cargaba todas las fuentes con `loop: true` por defecto, impidiendo que una pista terminara de forma natural.
3. **Fader lineal en porcentaje:** El control de volumen de canal aplicaba escala lineal `[0.0, 1.0]` sin ley logaritmica en decibelios ni piso de silencio a `-96.0 dB`.
4. **Resampling e independencia tempo/tono ausentes:** El cambio de tempo en `setDeckPlaybackRate` carecia de time-stretch WSOLA con preservacion de tono (Key-Lock) y de interpolacion sinc con limite de banda (*bandlimited windowed-sinc*) libre de aliasing.
5. **Reverberacion y convolucion suboptimas:** `SchroederReverbEngine` usaba 4 filtros peine y 2 paso-todo, y `IrConvolutionProcessor.convolve` ejecutaba convolucion directa en dominio temporal con complejidad $O(N \cdot M)$, inviable para respuestas al impulso largas.
6. **Conmutacion abrupta de bypass:** Activar o desactivar efectos producia discontinuidades instantaneas entre senal seca y procesada.

## Decision

Se decide implementar la suite completa de DSP de efectos y procesamiento DJ en el modulo nativo C11 (`native/engine/tunner_dj_fx.h` y `native/engine/tunner_dj_fx.c`) integrado en el grafo pull `tunner_audio_engine`, junto con su contraparte de dominio y puente FFI en Dart:

1. **Filtros Biquad y EQ Isolator LR4 con Estado Persistente por Deck:**
   - Filtros digitales de segundo orden (Direct Form II Transposed, coeficientes Robert Bristow-Johnson) y red Linkwitz-Riley de 4to orden (24 dB/oct) a $250\text{ Hz}$ y $2500\text{ Hz}$ con filtro paso-todo de compensacion de fase en banda grave.
   - El estado interno (`z1`, `z2` por canal L/R) persiste indefinidamente entre bloques consecutivos y actualizaciones en caliente, eliminando saltos de fase y clics.
2. **Remuestreo Windowed-Sinc Bandlimited y Time-Stretch WSOLA:**
   - Remuestreador *windowed-sinc* polifasico de 32 taps con ventana Blackman-Harris y frecuencia de corte adaptativa $f_c = \min(1.0, 0.90 / r)$ para suprimir aliasing al acelerar la lectura.
   - Estirador temporal WSOLA (*Waveform Similarity Overlap-Add*) con ventana Hann de 1024 muestras ($50\%$ overlap COLA) y busqueda por correlacion cruzada normalizada en ventana de tolerancia $\pm 256$ muestras, preservando el tono fundamental $f_0$ ante variaciones de tempo y manteniendo continuidad de fase entre tramas.
3. **Reverb Freeverb/Schroeder (8 Combs + 4 All-Pass) y Convolucion Particionada por FFT ($O(N \log M)$):**
   - Reverberador estereo con 8 filtros peine en paralelo con amortiguación paso-bajo y 4 filtros paso-todo de Schroeder en serie por canal, implementado tanto en C11 (sobre buses del grafo) como en `SchroederReverbEngine` en Dart.
   - Convolucionador particionado uniforme en dominio frecuencial (*Overlap-Add / Frequency-Domain Delay Line*) mediante FFT radix-2 (`O(N log B + N * ceil(M/B))` y `O(N log M)` para particion unica), implementado en C11 (`TunnerFftConvolver`) y en Dart (`IrConvolutionProcessor`).
4. **Bypass con Crossfade Suave y Fader en dB:**
   - Toda etapa de efectos incorpora rampa de mezcla seca/humeda (*crossfade* lineal por muestra) al conmutar el estado de bypass.
   - Los faders de deck utilizan ley logaritmica calibrada en dB con piso de silencio digital en $-96.0\text{ dB}$ enrutado a las rampas en dB del motor nativo.
5. **Politica `loop: false` por Defecto:**
   - Tanto los canales de `DjDeckAudioService` como las pistas del grafo nativo `TunnerAudioEngine` inician con `loop: false` por defecto.

## Consecuencias

- **Positivas:**
  - Los controles de EQ de 3 bandas, kill, filtro bipolar, delay sincronizado al beat, reverb, key-lock WSOLA y faders en dB actuan directamente sobre el audio audible del grafo en tiempo real y sobre la grabacion/automix sin disparidad ni etiquetas de "Solo grabacion".
  - Complejidad de convolucion reducida de $O(N \cdot M)$ a $O(N \log M)$, habilitando respuestas al impulso largas sin bloqueo de CPU.
  - Cero asignaciones dinamicas (`malloc`/`free`) y cero bloqueos en `tunner_engine_render_block`.
- **Negativas / Riesgos:**
  - Mayor tamano preasignado por instancia de `TunnerAudioEngine` (~6 MB para buffers de retardo, WSOLA, sinc y reverb) al crearse en `tunner_engine_create`.
  - Requiere mantener paridad exacta de constantes y comandos SPSC entre `tunner_audio_engine.h` / `tunner_dj_fx.h` y `NativeAudioEngineFfi`.
