# ADR 0236: Banco Procedural SoundFont Click-Free y Antialiasing PolyBLEP

- **Estado:** `Aprobado`
- **Fecha:** `2026-12-02`
- **Componentes Afectados:** `TunnerAcousticSoundFontBank`, `Sf2WavetableOscillator`, `SoundFontSynthesizerService`
- **Historia de Usuario:** `A2-US-4.5 (Issue #345)`

---

## Contexto y Problema
La generación wavetable procedural anterior presentaba discontinuidades en los puntos de bucle (clicks audibles $> 1000\text{ LSB}$), pérdida de energía del $-3\text{ dB}$ en crossfades lineales y aliasing por armónicos superiores a la frecuencia de Nyquist.

## Decisión Arquitectónica
1. **Bucles de N Periodos Exactos:** Forzar que la duración de las muestras y los puntos de bucle encajen exactamente en un número entero de ciclos fundamentales.
2. **Crossfade de Potencia Constante:** Utilizar transiciones trigonométricas (`sin/cos`) en los bucles para preservar la densidad energética intacta.
3. **PolyBLEP y Guarda Nyquist:** Integrar corrección polinómica por bandas limitadas y limitar estrictamente el índice armónico máximo a $0.45 \cdot f_s$.

## Consecuencias
- Cero clicks audibles en reproducción continua y sustain de SoundFonts procedurales.
- Eliminación total de artefactos de aliasing en registros agudos.
