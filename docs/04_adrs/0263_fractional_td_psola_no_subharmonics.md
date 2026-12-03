# ADR 0263: Fractional TD-PSOLA Pitch Shifting & Dry Mix Elimination for Subharmonic Suppression

- **Estado:** `Approved`
- **Fecha:** 2026-12-03
- **Fase Asociada:** Fase 2 (Vocal AutoTune)
- **Componente Afectado:** `lib/features/vocal_autotune/domain/td_psola_pitch_shifter.dart`

---

## Contexto (Context)
Al desplazar la afinación en $\pm 1\text{--}3\text{ semitonos}$ a frecuencias fundamentales de $220\text{ Hz}$ y $440\text{ Hz}$, el motor TD-PSOLA exhibía periodicidad subarmónica espuria en la banda de $87\text{--}117\text{ Hz}$. El análisis acústico determinó dos causas raíz:
1. La cuantización entera de las marcas de síntesis (`synthMark = synthMarkFrac.round()`) introducía ruido de fase.
2. La mezcla residual de señal seca (`dry mix`) en los bordes y ponderaciones de solapamiento generaba interferencia destructiva y filtrado en peine (comb filtering) a frecuencias de diferencia (subarmónicos).

---

## Decisión (Decision)
1. **Marcas Fraccionales e Interpolación Sub-muestra:** Mantener las marcas de síntesis como valores de punto flotante (`synthMarkFrac`) y realizar interpolación lineal sub-muestra en la lectura de los granos de entrada.
2. **Eliminación de Dry Mix:** Anular completamente la mezcla de señal seca (`effectiveDry = 0.0`) cuando el cambio tonal está activo ($|\text{ratio} - 1.0| \ge 0.005$).

---

## Consecuencias (Consequences)
- **Positivas:**
  - Supresión total de picos subarmónicos espurios en $87\text{--}117\text{ Hz}$.
  - Precisión de reanálisis MPM dentro de $\pm 10\text{ cents}$ respecto al objetivo.
  - Mayor fluidez y fidelidad tímbrica en la voz procesada.
- **Negativas / Compensaciones:**
  - Liguero incremento en operaciones aritméticas de punto flotante por grano, mitigado eficientemente en Pure Dart sin asignaciones dinámicas en bucles críticos.
