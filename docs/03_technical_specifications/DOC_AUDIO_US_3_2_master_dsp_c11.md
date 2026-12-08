# Technical Specification: AUDIO-US-3.2 Master DSP Chain in C11 FFI

- **ID del Documento:** `DOC-AUDIO-2026-3-2-master-dsp-c11`
- **Título Oficial:** Especificación Técnica de Cableado de Master EQ, Compresor Dinámico y Colapso Mono en el Motor C11 de Tunner Studio
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-08
- **Última Modificación:** 2026-12-08
- **Fase Asociada:** Fase 3 (Audio Engine & Native DSP Acceleration)
- **Autor / Revisor Principal:** Equipo de Ingeniería Tunner Studio

---

## 1. Resumen Ejecutivo (Executive Summary)
Esta especificación detalla la arquitectura para la integración de la cadena de masterización DSP en el motor nativo en C11 (`tunner_audio_engine.c`), permitiendo que los ajustes de ecualización de 3 bandas (`eqLowDb`, `eqMidDb`, `eqHighDb`, `isEqBypassed`), compresión dinámica (`compThresholdDb`, `compRatio`, `isCompBypassed`) y colapso monoaural (`isMono`) realizados en `StudioAudioDeviceMatrixService` se ejecuten a nivel de hardware nativo con latencia sub-milisegundo y cero asignaciones dinámicas.

---

## 2. Contexto del Problema y Fundamento Teórico

### 2.1 Planteamiento del Problema
Previamente, el motor nativo en C11 procesaba ganancia maestra y limitador de pico, pero la ecualización de masterización de 3 bandas y el compresor dinámico operaban exclusivamente en la capa Dart de `StudioAudioDeviceMatrixService`, limitando la reproducción en directo desde el motor C11 full-duplex.

### 2.2 Fundamento Teórico y Matemático
- **Filtros Biquad (Low Shelf, Peaking, High Shelf):** Fórmulas de Robert Bristow-Johnson (RBJ Audio EQ Cookbook).
- **Compresión Dinámica:** Detector de envolvente de ataque y liberación con ganancia logarítmica en dB:
$$\text{GR} = \max\left(0, \frac{\text{Env}_{\text{dB}} - T}{R} - (\text{Env}_{\text{dB}} - T)\right)$$
- **Colapso Monoaural:** 
$$\text{Mono} = 0.5 \cdot (L + R)$$

---

## 3. Especificación Funcional y Requerimientos

- **REQ-01:** Conmutación de bypass y parámetros de EQ sin artefactos audibles (clicks/pops) mediante rampas suaves de 5 ms.
- **REQ-02:** Procesamiento de audio en tiempo real estricto en C11 con consumo de CPU $\le 2\%$.

---

## 4. Diseño Técnico y Arquitectura de la Solución

- **Capa de Dominio / FFI:** `NativeAudioEngineFfi` expone comandos SPSC tipados para master EQ, compresor y mono.
- **Capa Nativa C11:** `tunner_audio_engine.c` incorpora instancias de filtros Biquad y compresor dinámico en la etapa de masterización.

---

## 5. Criterios de Rendimiento
- **Latencia:** $\le 5\text{ ms}$.
- **Asignaciones de Memoria:** Cero `malloc`/`free` en el callback de audio.

---

## 6. Plan de Pruebas
- Pruebas de integración FFI en `test/core/audio/`.
- Verificación con compilación nativa `./scripts/build_native_dsp.sh`.
