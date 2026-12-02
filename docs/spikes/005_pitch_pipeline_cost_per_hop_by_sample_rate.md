# Spike 005: Coste por hop de PitchAnalysisPipeline segun la frecuencia de muestreo

**Fecha:** 2026-11-30
**Autor:** Equipo Tunner
**Relacionado:** ADR 0218, DOC-AUDIO-2026-109, hallazgo I-4 de la auditoria de #408, `AGENTS.md` 4.1 y 5.2

---

## 1. Objetivo

Medir el tiempo real que consume `PitchAnalysisPipeline.processPcm16` por hop a 44100, 48000 y 96000 Hz, y comprobar si cabe en el presupuesto temporal del hop $H/f_s$. La spec 0218 hace que $N$ crezca con $f_s$ (4096 a 44100 y 48000 Hz, 8192 a 96000 Hz) y el MPM calcula la NSDF para retardos hasta $\tau_{\max} = \lceil f_s / f_{\min} \rceil$ con $f_{\min} = 27.5$ Hz, de modo que el coste por estimacion es $O(N \cdot \tau_{\max}) = O(f_s^2)$.

## 2. Metodologia

- Herramienta: `tool/bench_pitch_pipeline.dart`, compilada en AOT (`dart compile exe`), Dart 3.11.5, Linux x64, Intel Core i5-10300H (2.5 GHz), un solo hilo, sin carga concurrente.
- Para cada $f_s \in \{44100, 48000, 96000\}$ y cada $f_0 \in \{27.5, 110, 440\}$ Hz: senoide de amplitud 0.5 en PCM16, bloques de exactamente un hop ($H = N/4$), 40 hops de calentamiento y 300 medidos con `Stopwatch`.
- Presupuesto: $H/f_s$ (ms). Carga = tiempo / presupuesto. Una carga sostenida $> 100\%$ acumula retraso sin cota.

## 3. Resultados (log real)

```
fs_Hz,f0_Hz,N,hop,presupuesto_ms,mediana_ms,p95_ms,max_ms,carga_mediana_pct,carga_p95_pct
44100,27.5,4096,1024,23.22,7.124,13.148,15.268,30.7,56.6
44100,110.0,4096,1024,23.22,7.221,8.503,12.400,31.1,36.6
44100,440.0,4096,1024,23.22,7.337,12.486,13.652,31.6,53.8
48000,27.5,4096,1024,21.33,7.549,8.754,14.564,35.4,41.0
48000,110.0,4096,1024,21.33,7.611,10.275,14.134,35.7,48.2
48000,440.0,4096,1024,21.33,7.583,11.378,14.774,35.5,53.3
96000,27.5,8192,2048,21.33,29.304,31.282,38.378,137.4,146.6
96000,110.0,8192,2048,21.33,29.048,30.843,52.955,136.2,144.6
96000,440.0,8192,2048,21.33,29.173,31.361,41.014,136.7,147.0
```

## 4. Analisis

- 44100 y 48000 Hz: carga mediana 31 a 36 % y p95 inferior al 57 %. Hay holgura.
- 96000 Hz: carga mediana 136 a 137 % y p95 hasta 147 %. **Excede el presupuesto**: el worker no sostiene el tiempo real y la cola de bloques crece sin cota.
- El escalado es consistente con $O(f_s^2)$: de 48000 a 96000 Hz el cociente de costes es $29.2 / 7.6 \approx 3.8$ frente a $(96000/48000)^2 = 4$.

## 5. Propuesta (diezmado documentado)

Frecuencia de analisis de referencia $f_{ref}$ = 48000 Hz: es la mayor frecuencia estandar medida con holgura (carga mediana $\le 36\,\%$). Factor de diezmado entero

$$D = \left\lceil f_s / f_{ref} \right\rceil$$

(1 hasta 48000 Hz; 2 a 88200 y 96000 Hz). La banda util del afinador termina en $C_8 = 4186$ Hz (Nyquist minimo 8372 Hz): la frecuencia diezmada $f_s / D \ge 44100$ Hz la contiene con un margen superior a 5x. Con $f_s' = f_s/D$ el coste pasa a $O((f_s/D)^2)$, es decir, 96000 Hz se analiza con el coste de 48000 Hz (carga $\approx 36\,\%$). Requisitos: filtro antialias FIR (seno cardinal con ventana, corte $f_s'/2$) previo al submuestreo; el pipeline anuncia $f_s'$ al MPM y a la telemetria; el error de cuantizacion en cents por muestra de retardo lo compensa la interpolacion parabolica.

Alternativa descartada: contrapresion por reloj (omitir hops cuando el anterior excedio su presupuesto). Introduce un reloj en un pipeline de dominio puro y degrada la cadencia a la mitad sin reducir el coste por estimacion.

**Estado:** el diezmado queda **propuesto, no implementado** en este cambio: toca la geometria del pipeline, la telemetria y la exactitud en cents a 96000 Hz (hoy verificada en el test de $A_0$), y requiere su propio ADR y plan. Hasta entonces 96000 Hz es una configuracion no soportada en tiempo real; la plataforma solo la entrega si se solicita explicitamente.

## 6. Reproduccion

```
dart compile exe tool/bench_pitch_pipeline.dart -o bench && ./bench
```
