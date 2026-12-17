# Especificacion Tecnica: Limitador Look-Ahead Multibanda Maestro C11 (DSP-08)

- **ID del Documento:** `DOC-DSP-2026-08`
- **Titulo Oficial:** Limitador Look-Ahead Multibanda Opcional en el Bus Maestro C11
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-17`
- **Ultima Modificacion:** `2026-12-17`
- **Fase Asociada:** `Fase 3`
- **Autor / Revisor Principal:** `agent:c11-dsp-engineer`

---

## 1. Resumen Ejecutivo

Esta especificacion define el diseno e implementacion del modo multibanda opcional (opt-in) de tres bandas para el limitador look-ahead del bus maestro en el motor C11 (`TunnerAudioEngine`). El objetivo es reducir la intermodulacion espectral y el bombeo ante transitorios localizados en frecuencia sin incrementar la latencia de `5.0 ms` del limitador existente ni comprometer la garantia sample-peak del techo de salida.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
En un limitador broadband unico, un pico de baja frecuencia (por ejemplo, bombo o sub-bajo) reduce la ganancia de todo el espectro, atenuando transitoriamente medios y agudos. Un limitador multibanda separa la senal en bandas independientes para contener picos por region espectral antes de recombinarlas bajo una proteccion comun de techo.

### 2.2 Fundamento Teorico / Matematico
- **Crossover LR4:** Cada etapa Butterworth de 2do orden ($Q = 1/\sqrt{2}$) se discretiza mediante transformada bilineal en precision `double`:
  $$K = \tan\left(\frac{\pi f_c}{f_s}\right), \quad d = 1 + \sqrt{2} K + K^2$$
  - Pasa-bajos: $b_0 = K^2/d$, $b_1 = 2 b_0$, $b_2 = b_0$, $a_1 = 2(K^2 - 1)/d$, $a_2 = (1 - \sqrt{2}K + K^2)/d$.
  - Pasa-altos: $b_0 = 1/d$, $b_1 = -2/d$, $b_2 = 1/d$, $a_1 = 2(K^2 - 1)/d$, $a_2 = (1 - \sqrt{2}K + K^2)/d$.
  - Pasa-todo (all-pass 2do orden en $f_2$): $b_0 = (1 - \sqrt{2}K + K^2)/d$, $b_1 = 2(K^2 - 1)/d$, $b_2 = 1$, $a_1 = b_1$, $a_2 = b_0$.
- **Frecuencias de cruce:** $f_1 = 250.0\text{ Hz}$, $f_2 = 2500.0\text{ Hz}$ (sujetas a guarda de Nyquist $f_c < 0.45 f_s$).
- **Ventana look-ahead unica:** $D = \text{clamp}(\text{round}(0.005 \cdot f_s), 1, 512)$ muestras.
- **Guardia comun sample-peak:**
  $$P_{\text{recomb}}[n] = \max\left(\left|\sum_{b=0}^2 B_{b,L}[n-D]g_b[n]\right|, \left|\sum_{b=0}^2 B_{b,R}[n-D]g_b[n]\right|\right)$$
  Si $P_{\text{recomb}}[n] \cdot g_{\text{guard}}[n] > \text{ceiling}$, se corrige $g_{\text{guard}}[n] = \text{ceiling} / P_{\text{recomb}}[n]$ y se incrementa el contador de correcciones.

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos
- **REQ-01:** Modo multibanda deshabilitado por defecto (`multiband_enabled = 0`); salida y latencia identicas al limitador broadband previo cuando esta deshabilitado.
- **REQ-02:** Crossover estereo LR4 de 3 vias (`250 Hz` / `2500 Hz`) con all-pass en rama low; suma plana en `44.1 / 48 / 96 kHz`.
- **REQ-03:** Detectores y envolventes independientes por banda, enlazados en estereo (`max(|L|, |R|)`), compartiendo la ventana de `5.0 ms`.
- **REQ-04:** Guard comun de salida garantizando techo sample-peak y contabilizando correcciones (`guard_correction_count`).
- **REQ-05:** Configuracion opt-in persistida en `AudioDeviceMatrixEntity` y `AudioProfilePresetEntity`, sincronizada via cola SPSC lock-free (`TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND`).
- **REQ-06:** Cero asignaciones, locks o I/O en el callback de tiempo real.

### 3.2 Casos de Borde
- Entradas no finitas (`NaN`/`Inf`) se sanean a `0.0f` antes del limitador.
- Al conmutar `multiband_enabled`, el estado de filtros y buffers de banda se reinicia de forma determinista para evitar transitorios residuales.
- Valores invalidos de configuracion son rechazados/acotados sin corromper el estado activo.

---

## 4. Diseno Tecnico y Arquitectura

### 4.1 Motor Nativo C11 (`native/engine/`)
- `TunnerMasterLimiter` en `tunner_audio_engine_internal.h` incorpora `TunnerLimiterCrossover` y 3 estructuras `TunnerLimiterBand` preasignadas.
- `tunner_audio_engine_dsp.c`: configuracion e inicializacion de coeficientes LR4/AP2 y estado multibanda.
- `tunner_audio_engine_mix.c`: procesamiento por muestra en `_tunner_limiter_process_multiband` (branch broadband cuando `multiband_enabled == 0`, branch multibanda + guard comun cuando `multiband_enabled == 1`).
- `tunner_audio_engine_graph.c`: despacho del comando `TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND`.

### 4.2 Capa de Dominio e Infraestructura Dart (`lib/`)
- `AudioDeviceMatrixEntity` y `AudioProfilePresetEntity`: campo `masterLimiterMultibandEnabled` (default `false`).
- `INativeAudioEnginePort`, `NativeAudioEngineControls`, `NativeAudioEngineFfi`: metodo `setMasterLimiterMultiband(bool enabled)`.
- `IStudioAudioDeviceMatrixService` y `StudioAudioDeviceMatrixService`: propagacion y persistencia.

---

## 5. Criterios de Rendimiento y Validacion

- Latencia DSP del limitador: `5.0 ms` constante en ambos modos.
- Compilacion limpia con `-Wall -Wextra -Werror`.
- Pruebas nativas con `--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock` verificando `0` violaciones RT.
- Pruebas de respuesta plana del crossover, ataques por banda, techo sample-peak, transiciones de modo y persistencia Dart.
