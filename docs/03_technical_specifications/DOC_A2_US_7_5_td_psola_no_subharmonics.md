# Technical Specification: TD-PSOLA Pitch Shifter Without Subharmonics

## Metadatos del Documento
- **ID del Documento:** `DOC-DSP-2026-372`
- **Título Oficial:** Especificación Técnica: TD-PSOLA sin Subarmónicos y Marcas Fraccionales
- **Estado:** `Approved`
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 2 (Vocal AutoTune)
- **Autor / Revisor Principal:** Equipo de Ingeniería DSP Tunner

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación detalla la corrección arquitectónica e implementación algorítmica realizada en `TdPsolaPitchShifter` para eliminar la modulación subarmónica en la banda de $87\text{--}117\text{ Hz}$ al desplazar tonos en $\pm 1\text{--}3\text{ semitonos}$ a $220/440\text{ Hz}$. La solución introduce marcas de síntesis glótica fraccionales, interpolación sub-muestra en el acceso a buffers temporales y la eliminación estricta de la mezcla con señal seca (dry mix) durante cambios tonales activos.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Previamente, el redondeo de las marcas de síntesis a enteros (`synthMark = synthMarkFrac.round()`) introducía ruido de cuantización de fase de hasta $\pm 0.5\text{ muestras}$. Además, la mezcla residual con la señal seca (`dry mix`) en los bordes de ventana y factores de mezcla generaba interferencia destructiva (filtrado en peine) cuyas frecuencias de cancelación coincidían con la banda de $87\text{--}117\text{ Hz}$ para cambios de $\pm 1\text{--}3\text{ semitonos}$ a $220/440\text{ Hz}$.

### 2.2 Fundamento Teórico y Matemático
- **Desviación en Cents:**
  $$\text{cents} = 1200 \cdot \log_2\left(\frac{f_{\text{detectado}}}{f_{\text{objetivo}}}\right)$$
- **Marcas Fraccionales e Interpolación Sub-muestra:**
  $$\text{inPos} = t_a + \Delta t$$
  Interpolando linealmente entre índices adyacentes $idx_0$ e $idx_0 + 1$:
  $$x(\text{inPos}) = x[idx_0] \cdot (1 - \text{frac}) + x[idx_0 + 1] \cdot \text{frac}$$
  donde $\text{frac} = \text{inPos} - \lfloor \text{inPos} \rfloor$.

---

## 3. Especificación Funcional Detallada

- **REQ-01:** El motor `TdPsolaPitchShifter` debe eliminar el dry mix cuando el cambio tonal está activo ($|\text{ratio} - 1.0| \ge 0.005$).
- **REQ-02:** Las marcas de síntesis deben ser fraccionales (con precisión de punto flotante) para evitar saltos de fase discretos.
- **REQ-03:** El reanálisis MPM debe reportar frecuencias dentro de $\pm 10\text{ cents}$ del objetivo sin picos espurios en $87\text{--}117\text{ Hz}$.

---

## 4. Diseño Técnico y Arquitectura de la Solución

- **Capa de Dominio (`lib/features/vocal_autotune/domain/td_psola_pitch_shifter.dart`):**
  - Métodos `_synthesizeFormantPreservedGrainsFractional` y `_synthesizeResampledGrainsFractional`.
  - Anulación de mezcla seca `effectiveDry = 0.0` para cambios activos.

---

## 5. Criterios de Rendimiento y Benchmarking

- Latencia de procesamiento $\le 10\text{ ms}$ por bloque.
- Cero asignaciones de memoria innecesarias en bucles críticos de audio.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Pruebas unitarias de dominio con cobertura superior al $90\%$.
- [x] Verificación de precisión MPM ($\pm 10\text{ cents}$) a $220\text{ Hz}$ y $440\text{ Hz}$ con desplazamientos de $\pm 1\text{--}3\text{ semitonos}$.
- [x] Comprobación espectral de ausencia de picos en $87\text{--}117\text{ Hz}$.
