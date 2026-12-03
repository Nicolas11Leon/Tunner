# Technical Specification: DOC-TUNER-2026-A2-US-7-3

- **ID del Documento:** `DOC-TUNER-2026-A2-US-7-3`
- **Título Oficial:** `Especificación Técnica: Transcripción de Archivos Largos, Filtrado FIR y Propagación de a4Ref`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Fase Asociada:** `Fase 2`
- **Autor:** `Equipo de Ingeniería de Audio Tunner`

---

## 1. Resumen Ejecutivo

Esta especificación detalla la solución arquitectónica y algorítmica para la historia **A2-US-7.3**, garantizando la transcripción completa de archivos de audio largos (hasta 10+ minutos) sin truncamientos prematuros, la aplicación rigurosa de un filtro FIR anti-aliasing previo al diezmado, la propagación consistente de la calibración de afinación `a4Ref`, y la robustez en la decodificación WAV ante padding RIFF y ausencia de chunks `data`.

---

## 2. Contexto del Problema y Fundamento Teórico

### 2.1 Planteamiento del Problema
Previamente, el acotamiento de frames máximos (`maxAnalysisFrames = 480` o `960`) incrementaba artificialmente el tamaño del salto (`effectiveHop`) en archivos largos, descartando hasta el 75% del contenido de archivos de 3 minutos. Asimismo, el diezmado por promediado simple (boxcar) introducía aliasing espectral, y el parámetro `a4Ref` no se propagaba uniformemente en todas las capas de transcripción y MCP.

### 2.2 Fundamento Teórico
- **Filtro FIR Simétrico:** Se implementa un filtro de respuesta impulsiva finita (FIR) de 5 taps con coeficientes simétricos `[0.05, 0.25, 0.4, 0.25, 0.05]` para atenuar frecuencias por encima de la frecuencia de Nyquist diezmada antes de la estimación MPM.
- **Salto Fijo (Fixed Hop):** Se mantiene `hopSize` constante a lo largo de toda la duración temporal del audio.
- **Padding RIFF:** Los chunks con tamaño de byte impar reciben un byte de relleno (padding) de alineación obligatoria según la especificación RIFF/WAVE.

---

## 3. Especificación Funcional

- **REQ-01:** Procesamiento completo de archivos largos sin truncar por contadores arbitrarios de frames máximos.
- **REQ-02:** Filtrado FIR anti-bajos/altos previo al diezmado de ventanas.
- **REQ-03:** Propagación transparente de `a4Ref` en `AudioToScoreTranscriptionEngine`, `UnifiedTranscriptionPipeline` y herramientas MCP.
- **REQ-04:** Detección estricta de ausencia del chunk `data` o padding impar.

---

## 4. Diseño Técnico y Arquitectura

- **Capa de Dominio:** Modelado puro en Dart sin dependencias UI.
- **Capa de Infraestructura:** `CanonicalWavCodec` y `OfflineWavDecoder`.

---

## 5. Plan de Pruebas (QA)

- Pruebas unitarias automatizadas en `test/features/transcription/a2_us_7_3_long_file_isolate_fir_test.dart`.
