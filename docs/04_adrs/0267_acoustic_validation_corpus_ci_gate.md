# Architecture Decision Record (ADR) 0267: Acoustic Validation Corpus & CI Gate

- **Estado:** Aprobado
- **Fecha:** 2026-12-03
- **Fase:** Fase 7 (A2-US-7.6)
- **Relacionado:** `DOC-TRANS-2026-76`, `PLAN-F7-TRANSCRIPTION-2026-076`, `Spike 005`

---

## 1. Contexto y Problema
Para garantizar la robustez acústica del pipeline de transcripción unificado (`UnifiedTranscriptionPipeline`), se requiere evaluar objetivamente su desempeño frente a un corpus amplio y representativo de señales musicales (tonos puros, arpegios, síncopas, tresillos, notas largas y tarareos vocales con formantes, vibrato y ruido de fondo). Las pruebas anteriores dependían de casos unitarios aislados, sin un umbral global cuantificable de F1 en onsets ni precisión de afinación.

## 2. Decisión Arquitectónica
Implementar un **Corpus Determinista de Validación Acústica** de 30 casos de prueba (20 sintéticos y 10 tarareos reales simulados con armónicos y vibrato) dentro de la suite de pruebas unitarias/integración de Flutter. El pipeline evalúa cada señal y calcula automáticamente:
1. **Onset F1-Score** (tolerancia $\pm 50\text{--}65\text{ ms}$).
2. **Pitch Accuracy (%)** (tolerancia $\pm 50\text{ cents}$).
3. **Rhythmic Accuracy (%)**.

Se establece un **CI Gate inquebrantable**:
- `onsetF1 >= 0.90`
- `pitchAccuracy >= 0.95`

## 3. Consecuencias
- **Positivas:** Cero dependencia de archivos binarios externos o red; reproducibilidad 100% determinista en CI; detección temprana de regresiones acústicas.
- **Negativas:** Ninguna relevante; la síntesis matemática local se ejecuta en menos de 3 segundos para los 30 casos.
