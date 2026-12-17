# ADR-0319: Limitador Look-Ahead Multibanda Opcional en Bus Maestro C11 (DSP-08)

- **Estado:** Propuesto / Implementado
- **Fecha:** 2026-12-17
- **Issue Relacionada:** `#655` (`[DSP-08][P2]`)
- **Spike de Referencia:** [013_dsp08_multiband_crossover_research.md](../spikes/013_dsp08_multiband_crossover_research.md)

---

## Contexto

El motor de audio C11 (`TunnerAudioEngine`) cuenta con un limitador maestro broadband con look-ahead de `5.0 ms` y techo configurable (por defecto `-0.3 dBFS`). Cuando se masteriza material con energia concentrada en graves o agudos, un limitador broadband unico puede inducir bombeo (*pumping*) audible en el resto del espectro.

Encadenar un segundo limitador multibanda independiente en serie duplicaria la latencia DSP de `5.0 ms` a `10.0 ms`, reduciendo el margen de tiempo real del callback.

## Decision

1. **Integrar el modo multibanda dentro de `TunnerMasterLimiter` compartiendo la ventana look-ahead unica de `5.0 ms`:**
   - No se agrega una segunda etapa serial de retardo; la latencia permanece fija en `lookahead_samples` (`5.0 ms`).
2. **Modo opt-in deshabilitado por defecto (`multiband_enabled = 0`):**
   - Los presets y proyectos existentes conservan exactamente la salida y el comportamiento broadband previo.
3. **Crossover estereo LR4 de 3 vias (`250 Hz` / `2500 Hz`) en doble precision (`double`):**
   - Dos etapas Butterworth de 2do orden en cascada por rama (LP4/HP4) y filtro all-pass Butterworth de 2do orden (`2500 Hz`) en la rama low para garantizar suma plana dentro de tolerancia numerica ($\pm 10^{-6}\text{ dB}$).
4. **Detectores estereo enlazados por banda + guardia comun sample-peak:**
   - Cada banda mantiene su propio buffer circular look-ahead (`left_buf`, `right_buf`, `peak_buf`), `window_max` y `envelope_gain`.
   - Tras recombinar las tres bandas limitadas, un guard comun verifica el pico resultante y corrige `envelope_gain` cuando la suma supera `ceiling_linear`, incrementando `guard_correction_count`.
5. **Integracion FFI sin romper compatibilidad ABI existente:**
   - Se mantiene `TUNNER_CMD_SET_MASTER_LIMITER` (comando `14`) intacto y se agrega `TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND = 38` en la cola SPSC lock-free Dart -> C.
   - Se persiste `masterLimiterMultibandEnabled` (`bool`, default `false`) en `AudioDeviceMatrixEntity` y `AudioProfilePresetEntity`.

## Consecuencias

### Positivas
- Latencia DSP constante (`5.0 ms`) tanto en modo broadband como multibanda.
- Cero asignaciones dinamicas, cero locks y cero I/O en el callback de tiempo real (`TunnerMasterLimiter` usa arreglos estaticos preasignados dentro de `TunnerAudioEngine`).
- Retrocompatibilidad total con presets, tests y clientes FFI existentes.

### Negativas / Trade-offs
- Mayor huella de memoria fija en `TunnerMasterLimiter` (~18 KB adicionales para 3 buffers circulares de 512 muestras estereo + picos).
- Mayor coste de CPU por muestra cuando `multiband_enabled == 1` (10 biquads `double` por muestra estereo + 3 ventanas look-ahead), despreciable frente al presupuesto del bloque y nulo cuando `multiband_enabled == 0`.
