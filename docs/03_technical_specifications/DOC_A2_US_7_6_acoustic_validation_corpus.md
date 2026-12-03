# Technical Specification: DOC-A2-US-7.6 Acoustic Validation Corpus

- **ID del Documento:** `DOC-TRANS-2026-76`
- **Título Oficial:** `Corpus de Validación Acústica y CI Gate (A2-US-7.6)`
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 7

---

## 1. Resumen Ejecutivo
Esta especificación define la arquitectura del corpus de validación acústica de 30 casos (20 sintéticos + 10 tarareos reales) para `UnifiedTranscriptionPipeline`, estableciendo métricas objetivas de onsets (F1 $\ge 0.90$) y precisión de tono ($\ge 95\%$).

## 2. Especificación del Corpus Acústico

### 2.1 20 Señales Sintéticas (`instrument` mode)
Cubre:
- Tonos puros y compuestos (senoidales con armónicos armónicos).
- Notas repetidas y re-articuladas sin silencio entre ellas.
- Síncopas y tresillos rítmicos.
- Notas largas (> 16 semicorcheas).
- Cambios de octava extremos desde $A_0$ (27.5 Hz) / $E_2$ hasta $C_6$ / $C_8$ (4186 Hz).
- Múltiples tempos (60 a 140 BPM) y tonalidades (C, G, D, A, F).

### 2.2 10 Señales de Tarareo Realista (`hum` mode)
Cubre:
- Síntesis vocal con formantes y armónicos múltiples.
- Leve vibrato realista ($\pm 15\text{--}25\text{ cents}$).
- Envolvente ADSR con ataque suave y caída de energía entre sílabas repetidas.
- Ruido de fondo ligero ($\text{RMS} \le 0.004$).

## 3. Métricas y Fórmulas
$$\text{Precision} = \frac{\text{True Positives}}{\text{True Positives} + \text{False Positives}}$$
$$\text{Recall} = \frac{\text{True Positives}}{\text{True Positives} + \text{False Negatives}}$$
$$\text{F1} = \frac{2 \cdot \text{Precision} \cdot \text{Recall}}{\text{Precision} + \text{Recall}}$$
$$\text{Pitch Accuracy} = \frac{\text{Detected Pitches within } \pm 50\text{ cents}}{\text{Total Expected Pitches}} \times 100\%$$
