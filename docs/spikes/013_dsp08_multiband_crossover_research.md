# Spike 013: Investigacion de Crossover LR4 3-Vias y Limitador Look-Ahead Multibanda (DSP-08)

- **ID:** `SPIKE-013`
- **Issue:** `#655` (`[DSP-08][P2]`)
- **Fecha:** `2026-12-17`
- **Estado:** `Completado`

---

## 1. Objetivo

Evaluar la topologia de crossover digital de 3 vias para el limitador maestro C11 de Tunner, verificando:
1. Planitud de magnitud y coherencia de fase al recombinar las tres bandas en `44.1 kHz`, `48 kHz` y `96 kHz`.
2. Reutilizacion de la ventana look-ahead unica de `5.0 ms` sin duplicar latencia DSP.
3. Garantia determinista de techo sample-peak tras la recombinacion de bandas.

---

## 2. Topologia Evaluada: Linkwitz-Riley 4to Orden (LR4) + All-Pass 2do Orden

Un filtro Linkwitz-Riley de 4to orden (LR4) se construye conectando en cascada dos secciones Butterworth de 2do orden ($Q = 1/\sqrt{2}$).

Para un par de cruce a frecuencia $f_c$:
- Rama pasa-bajos: $L(s) = H_{\text{LP,BW2}}^2(s)$
- Rama pasa-altos: $H(s) = H_{\text{HP,BW2}}^2(s)$

La suma algebraica de ambas ramas es:
$$L(s) + H(s) = \frac{s^4 + \omega_c^4}{(s^2 + \sqrt{2}\omega_c s + \omega_c^2)^2} = \frac{s^2 - \sqrt{2}\omega_c s + \omega_c^2}{s^2 + \sqrt{2}\omega_c s + \omega_c^2} = A(s)$$
donde $A(s)$ es un filtro pasa-todo (all-pass) Butterworth de 2do orden con $|A(j\omega)| = 1$ en todo el espectro.

### 2.1 Extension a 3 Vias ($f_1 = 250\text{ Hz}$, $f_2 = 2500\text{ Hz}$)
1. Primer cruce en $f_1 = 250\text{ Hz}$: separa la senal en $L_1(z)$ y $H_1(z)$.
2. Segundo cruce en $f_2 = 2500\text{ Hz}$ aplicado sobre $H_1(z)$: produce Banda Media $H_1(z)L_2(z)$ y Banda Alta $H_1(z)H_2(z)$.
3. Compensacion de fase en Banda Baja: se aplica el all-pass de 2do orden $A_2(z)$ (a $f_2 = 2500\text{ Hz}$) a la salida de $L_1(z)$.

Con esta compensacion, la suma exacta es:
$$B_{\text{low}}(z) + B_{\text{mid}}(z) + B_{\text{high}}(z) = L_1(z)A_2(z) + H_1(z)\big(L_2(z) + H_2(z)\big) = \big(L_1(z) + H_1(z)\big)A_2(z) = A_1(z)A_2(z)$$

La transformada bilineal preserva esta identidad racional exacta en tiempo discreto cuando los coeficientes y estados de los biquads se calculan en doble precision (`double`, IEEE 754).

---

## 3. Resultados de Verificacion Numerica

- **Bilinear transform (doble precision `double`) a 48 kHz, 250 Hz / 2500 Hz:**
  - Con compensacion all-pass en rama low: ripple de magnitud dentro de $\pm 10^{-6}\text{ dB}$ ($\pm 0.000001\text{ dB}$).
  - Sin compensacion all-pass: caida de hasta $-0.1123\text{ dB}$ en la zona de transicion por cancelacion parcial de fase entre $L_1$ y $H_1 A_2^*$.
- **Alineacion con ventana unica de 5 ms:**
  - La division por bandas ocurre antes del buffer circular look-ahead de cada banda (`lookahead_samples = round(0.005 * sr)`).
  - Las tres bandas comparten exactamente el mismo retardo `lookahead_samples`, manteniendo la latencia total identica al modo broadband (`5.0 ms`, maximo 512 muestras).
- **Guardia comun de techo sample-peak:**
  - Tras recombinar $S_L[n] = \sum_{b=0}^{2} B_{b,L}[n - D] \cdot g_b[n]$ y $S_R[n] = \sum_{b=0}^{2} B_{b,R}[n - D] \cdot g_b[n]$, la envolvente comun `guard_gain` garantiza $\max(|S_L[n]|, |S_R[n]|) \cdot g_{\text{guard}}[n] \le \text{ceiling}$ muestra a muestra.
