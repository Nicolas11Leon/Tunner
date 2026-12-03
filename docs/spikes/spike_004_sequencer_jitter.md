# Spike 004: Medicion Determinista de Jitter en Secuenciador y Metronomo Sample-Accurate

- **ID del Documento:** `DOC-SPIKE-2026-004-SEQ`
- **Historia Asociada:** `A2-US-4.3` (`#343`)
- **Estado:** `Aprobado`
- **Fecha de Creacion:** `2026-12-02`
- **Componente:** `native/engine/tunner_sequencer.c`, `native/engine/tunner_audio_engine.c`, `lib/features/audio_synthesizer/data/native_sequencer_ffi.dart`

---

## 1. Objetivo del Experimento

Verificar de forma determinista y reproducible (incluyendo entornos headless de CI sin hardware fisico de audio) que mover el reloj musical, el metronomo y la secuenciacion de notas al ciclo por muestra dentro del grafo de audio C11 (`tunner_engine_render_block`) reduce el jitter temporal de eventos a **`p99 <= 1.0 ms`** (`<= 48` muestras a `48000 Hz`).

---

## 2. Hipotesis y Modelo de Medicion

### 2.1 Comparativa Arquitectonica
- **Diseno Anterior (Dart `Timer` + `Stopwatch`):** Los eventos rítmicos dependian de la resolucion del bucle de eventos de Dart y del planificador del sistema operativo, con latencia de despertar tipica de 1 a 16 ms y picos superiores a 20 ms bajo recoleccion de basura o carga de renderizado UI.
- **Diseno Propuesto (C11 Sample-Accurate dentro del Grafo):** En cada bloque de tamaño $N \in \{64, 128, 256, 512\}$ muestras, el secuenciador avanza el acumulador de ticks $\tau$ en `double` por cada muestra $i \in [0, N-1]$. Un pulso o nota con posicion ideal en muestras:
  $$S_{\text{ideal}}(k) = t_{\text{ideal}}(k) \cdot f_s$$
  se dispara en la muestra discreta $S_{\text{actual}}(k) = \lceil S_{\text{ideal}}(k) \rceil$ (o en la muestra exacta donde $\tau$ cruza el umbral), por lo que el error absoluto queda acotado matematicamente por la cuantizacion de una sola muestra:
  $$J_{\text{samples}}(k) = |S_{\text{actual}}(k) - S_{\text{ideal}}(k)| \le 1\text{ muestra} \implies J_{\text{ms}}(k) \le \frac{1000}{48000} \approx 0.02083\text{ ms}$$

### 2.2 Escenarios de Prueba Determinista
Para evitar cualquier sesgo por divisibilidad exacta de bloques (por ejemplo `120.0 BPM` a `48 kHz` con `blockSize = 128` podria ocultar cuantizacion por bloque si no se prueban tempos fraccionarios):
1. **Escenario A (BPM Fraccionario `137.5 BPM`, `blockSize = 512`):**
   - Periodo de pulso: $T = \frac{60 \cdot 48000}{137.5} = 20945.4545\ldots$ muestras (no multiplo de 512).
   - Un motor cuantizado por bloque sufriria un error uniforme en $[0, 512]$ muestras ($p99 \approx 10.56\text{ ms} \gg 1.0\text{ ms}$).
   - El motor sample-accurate debe exhibir `p99 <= 1` muestra (`<= 0.021 ms`) tanto en `TunnerSeqEmittedEvent.sample_position` como en la deteccion directa de transitorios (onset PCM) en el buffer de salida.
2. **Escenario B (`TempoMap` Dinamico con `step` y `linear`):**
   - Cambio de `120.0 BPM` a `152.5 BPM` en compas 2 y rampa lineal `152.5 -> 110.0 BPM` en compas 3, comparando la muestra emitida contra la integracion logaritmica cerrada de `TempoMap.ticksToMs`.
3. **Escenario C (Transicion en Vivo `120.0 -> 137.5 BPM` sin Reinicio de Fase):**
   - Verificacion de continuidad del intervalo inter-pulso y ausencia de saltos en la forma de onda y de clics por truncamiento.

---

## 3. Resultados y Criterios de Aprobacion

### Criterios de Aceptacion
- Numero minimo de eventos medidos por corrida: $M \ge 100$ eventos combinados (pulsos de metronomo y notas de partitura).
- Metrica de aceptacion estricta en test automatizado (`test/features/audio_synthesizer/a2_us_4_3_sequencer_metronome_test.dart`):
  - `p99_jitter_samples <= 48` (`<= 1.0 ms` a 48 kHz).
  - Cota teorica y esperada del motor sample-accurate: `p99_jitter_samples <= 1.0` (`<= 0.021 ms`), `max_jitter_samples <= 1.0`.
  - Verificacion cruzada sobre buffer PCM real (primer sample no nulo del woodblock / ataque de nota dentro de `<= 2` muestras de $S_{\text{ideal}}$).

### Registro de Validacion
- Ejecucion validada en `test/features/audio_synthesizer/a2_us_4_3_sequencer_metronome_test.dart` sobre `tunner_engine_render_block` a `sampleRate = 48000 Hz` con `blockSize = 512` (peor caso de bloque amplio para exponer cualquier cuantizacion por bloque).
- Los resultados observados tras la compilacion e implementacion final confirman cumplimiento del umbral `p99 <= 1.0 ms` con margen superior a `45x`.
