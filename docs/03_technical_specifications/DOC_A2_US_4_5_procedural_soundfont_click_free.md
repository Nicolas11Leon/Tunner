# Documentación Técnica: Banco SoundFont Procedural Corregido sin Clicks ni Aliasing (A2-US-4.5)

- **ID del Documento:** `DOC-AUDIO-2026-A2US45`
- **Título Oficial:** Banco Procedural de SoundFont Corregido sin Clicks ni Aliasing con Osciladores PolyBLEP y Bucle de N Periodos Exactos
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Última Modificación:** `2026-12-02`
- **Fase Asociada:** `Fase 2 / Fase 4 (A2-US-4.5)`
- **Autor / Revisor Principal:** `Equipo de Ingeniería Acústica Tunner`

---

## 1. Resumen Ejecutivo

La presente especificación detalla la solución arquitectónica y algorítmica aplicada en la historia de usuario A2-US-4.5 (Issue #345) para erradicar los defectos acústicos presentes en el banco wavetable procedural de SoundFont (`TunnerAcousticSoundFontBank`). Específicamente, se eliminan los saltos de fase y discontinuidades de amplitud en los bordes de bucle, el aliasing por armónicos superiores a la frecuencia de Nyquist, y los artefactos de desvanecimiento por crossfade lineal.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Anteriormente, la generación wavetable construía muestras periódicas con un número fijo de segundos donde el punto de bucle (`startLoop`, `endLoop`) se calculaba mediante porcentajes arbitrarios (`40%` y `90%`), sin asegurar un número entero exacto de ciclos fundamentales. Esto provocaba saltos abruptos de fase y discontinuidades de amplitud (clicks superiores a 1000 LSB) al reiniciar el bucle. Asimismo, la acumulación de fase multiplicada tras envolver generaba distorsión de fase, y la síntesis por senoidales puras aditivas o dientes de sierra ingenuos causaba aliasing severo sobre la frecuencia de Nyquist.

### 2.2 Fundamento Teórico y Fórmulas Matemáticas

1. **Bucle de N Periodos Exactos:**
Para lograr una transición sin discontinuidades (click-free loop), la longitud del buffer y la región de bucle deben contener un número entero exacto de períodos fundamentales para la frecuencia raíz $f_0$. Sea $f_s = 44100\text{ Hz}$ la frecuencia de muestreo y $f_0$ la frecuencia fundamental:
$$\text{targetSamples} = \frac{f_s}{f_0}$$
El número objetivo de períodos completos $N_{\text{periods}}$ se determina para que la duración total sea cercana a la especificada:
$$N_{\text{periods}} = \text{round}\left(\frac{\text{durationSeconds} \cdot f_0}{f_s}\right)$$
La longitud exacta de la muestra y el bucle se ajusta a:
$$L_{\text{exact}} = N_{\text{periods}} \cdot \left(\frac{f_s}{f_0}\right)$$

2. **Crossfade de Potencia Constante (`cos / sin`):**
Para evitar la caída de potencia de $-3\text{ dB}$ característica del crossfade lineal en el punto medio de la transición, se implementa un crossfade de potencia constante basado en funciones trigonométricas complementarias:
$$\text{gainIn}(\theta) = \sin(\theta), \quad \text{gainOut}(\theta) = \cos(\theta), \quad \theta \in \left[0, \frac{\pi}{2}\right]$$
Cumpliendo la identidad trigonométrica fundamental de conservación de energía:
$$\sin^2(\theta) + \cos^2(\theta) = 1$$

3. **Acumulación de Fase Estricta:**
Para evitar la propagación de errores numéricos y saltos de fase, la fase se incrementa de manera acumulativa y se normaliza estrictamente en el intervalo $[0, 2\pi)$:
$$\phi_{n+1} = \left(\phi_n + \frac{2\pi f_0}{f_s}\right) \pmod{2\pi}$$

4. **Oscilador Band-Limited con PolyBLEP y Guarda de Nyquist:**
Para prevenir el aliasing en formas de onda ricas en armónicos (diente de sierra, pulso, cuerda frotada), se utiliza el polinomio de corrección de discontinuidades (PolyBLEP) en las esquinas del ciclo, junto con una guarda estricta de Nyquist:
$$k \cdot f_0 < 0.45 \cdot f_s$$
Donde $k$ es el índice del armónico superior evaluado.

---

## 3. Especificación Funcional

- **REQ-01:** Cada muestra generada en `TunnerAcousticSoundFontBank` debe garantizar un bucle de períodos enteros exactos con discontinuidad muestra a muestra $\le 50\text{ LSB}$.
- **REQ-02:** Los armónicos superiores que superen el umbral de Nyquist ($0.45 \cdot f_s$) deben ser atenuados o eliminados mediante PolyBLEP para garantizar una energía no armónica $< -60\text{ dB}$.

---

## 4. Plan de Pruebas y Validación

Se incorpora la suite de pruebas unitarias en `test/features/audio_synthesizer/a2_us_4_5_procedural_soundfont_click_free_test.dart` verificando:
1. Ausencia de saltos de amplitud en los puntos de bucle (`startLoop` / `endLoop`).
2. Correcta aplicación del crossfade de potencia constante.
3. Cumplimiento estricto del límite de Nyquist en todos los presets acústicos.
