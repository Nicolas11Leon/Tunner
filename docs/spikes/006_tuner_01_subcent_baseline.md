# Spike 006: precisión y jitter MPM (TUNER-01)

Fecha: 2026-12-11. Base: `bc05b08561523ed87d32289b8a340230e8eec96f`.

## Método

`test/features/tuner/tuner_01_subcent_baseline_test.dart` usa MPM Dart, ventanas rectangulares de 4096 muestras y tasas de 44100 y 48000 Hz. El barrido limpio usa 12 fases y frecuencias 27,5; 82,4069; 220,3; 440,3; 880,3; 1500,3; 1999,3; 2500,3 y 4186 Hz. El error es 1200 log₂(f estimada/f real). Son muestras aisladas de fase, no una prueba exhaustiva del intervalo.

Para ruido se generan 24 ventanas con seno de fase equivalente a un salto de 1024 muestras, ruido uniforme independiente por ventana y semilla 42. La amplitud del ruido es 0,0316228 × √1,5 relativa a la amplitud del seno; por las varianzas teóricas uniforme 1/3 y seno 1/2 resulta SNR nominal 30 dB. No simula una captura continua de ruido ni micrófonos reales.

## Resultados

En el barrido limpio el mayor error absoluto fue 0,0385 cents (1500,3 Hz, 44100 Hz); la mayor dispersión entre fases fue 0,0260 cents (1500,3 Hz, 48000 Hz). En 27,5 Hz con ruido nominal de 30 dB, los errores mínimo y máximo fueron −1,4162 y +1,1501 cents a 44100 Hz, y −1,3238 y +1,5132 cents a 48000 Hz. El límite de regresión de 2 cents en la prueba ruidosa documenta únicamente este corpus y no satisface la meta de ±0,2 cents.

## Conclusión y límites

La interpolación parabólica ya existe y la precisión observada en seno limpio no demuestra la meta para audio ruidoso. La reducción de jitter en graves requiere evaluar una estrategia con sus compromisos de latencia y seguimiento de cambios reales de tono; este spike no introduce ni valida esa estrategia. YIN no está disponible. No se ha medido latencia de extremo a extremo, CPU, memoria, transitorios ni dispositivos reales. No cerrar #693 como completado basándose en estos resultados.

## Estabilidad y respuesta con ventanas solapadas

Ejecutar `dart tool/bench_tuner_01_smoothing.dart`. El generador crea 5 s continuos, seno 27,5 Hz con ruido uniforme independiente por muestra de SNR nominal 30 dB, semilla 42, 48 kHz, ventana rectangular 4096 y salto 512. A los 3 s introduce un escalón de +20 cents de frecuencia con fase continua. En 1–3 s se mide máximo error absoluto y rango máximo−mínimo en cents; la respuesta se mide desde el instante físico del escalón hasta alcanzar +18 cents. Los filtros son EMA en cents con distintas α, inicializados con la primera lectura. La variante adaptativa usa α=0,025 y conmuta a α=1 cuando el residuo absoluto supera 3 cents. El cronómetro mide el bucle completo de 461 análisis (incluye construcción de vistas, filtros y mediciones), no la captura ni renderización; es un único ensayo sin calentamiento controlado, no un benchmark de dispositivo.

| Variante | Máximo error absoluto (cents) | Rango (cents) | Respuesta 90 % (ms) |
|---|---:|---:|---:|
| Sin filtro | 2,375 | 4,635 | 72,0 |
| EMA α=0,2 | 1,096 | 2,061 | 168,0 |
| EMA α=0,1 | 0,725 | 1,383 | 274,7 |
| EMA α=0,05 | 0,434 | 0,806 | 509,3 |
| EMA α=0,025 | 0,324 | 0,588 | 1021,3 |
| Adaptativa, umbral 3 cents | 1,930 | 3,289 | 136,0 |

Un ensayo del bucle sin variante adaptativa tardó 184143 µs (399 µs por frame) y otro con ella 209689 µs (455 µs por frame); la diferencia no aísla su coste y no es una comparación estadística. Ninguna variante alcanza ±0,2 cents en este caso, y el filtro adaptativo confunde ruido con cambios de tono. No se propone incorporarlo a producción.

A 48 kHz, 4096 muestras abarcan 85,33 ms y el salto de 512 muestras representa 10,67 ms; a 44,1 kHz corresponden a 92,88 y 11,61 ms. Un período de 27,5 Hz dura 36,36 ms. Estas magnitudes describen el horizonte y la cadencia actuales, no prueban que cualquier algoritmo deba esperar un período ni son una medición de latencia extremo a extremo en régimen continuo. Sí muestran que la ventana completa tarda más de 10 ms en acumularse y que el salto actual por sí solo supera 10 ms. Conciliar captura/actualización sub-10 ms, sensibilidad a cambios y ±0,2 cents con ruido grave exige una estrategia y especificaciones de señal verificadas; no se ha demostrado aquí una solución que cumpla simultáneamente las tres.

## Exploración de seguimiento incremental por fase

`dart tool/bench_tuner_01_phase_tracking.dart` genera una senoidal de 27,5 Hz a 48 kHz con fase continua y salto de +20 cents a los 3 s. En cada bloque independiente de 240 muestras (5 ms), ajusta por mínimos cuadrados `x[n] = a sin(ωn) + b cos(ωn)` con referencia ω conocida de antemano; deriva frecuencia de la diferencia de fase `atan2(b,a)` de bloques consecutivos. Es un prototipo idealizado que presupone la frecuencia inicial exacta, no realiza adquisición ni es el pipeline de producción. Se midió 1–3 s y el instante de salida que alcanza el 90 % del escalón.

En señal limpia el máximo error sostenido fue inferior a 0,000001 cents y la respuesta al 90 % fue 10 ms. Con ruido uniforme continuo, semilla 42, SNR nominal 30 dB, el máximo error fue 41,29 cents y el rango 78,23 cents; el primer cruce del 90 % fue 10 ms, sin demostrar seguimiento fiable. Con bloques de 480 muestras (10 ms), el máximo error con ruido fue 6,50 cents y el primer cruce 20 ms. El coste del ensayo de 5 ms fue aproximadamente 59–60 µs por bloque en una sola ejecución; no mide captura ni UI. Este prototipo no alcanza una respuesta estrictamente inferior a 10 ms, ni evalúa adquisición, armónicos, desafinación de la referencia, variaciones graduales u otras tasas. No prueba imposibilidad general; indica que se necesita una arquitectura de seguimiento validada y una definición explícita de adquisición inicial y condiciones acústicas antes de garantizar simultáneamente precisión y respuesta.

Un ensayo adicional de MPM con el mismo escalón pero sin ruido produjo error sostenido máximo 0,000109 cents y respuesta al 90 % de 72 ms. Por tanto, restringir la tolerancia de precisión a señales limpias no resuelve la respuesta del pipeline actual.

### Bloques de 2,5 ms y puerta exploratoria

`dart tool/bench_tuner_01_phase_tracking.dart 120 1` usa bloques de 120 muestras y referencia de seguimiento inicial desplazada +1 cent. En limpio alcanza el 90 % del escalón en 7,5 ms, pero presenta error máximo sostenido de 0,975 cents. Con ruido de 30 dB el error máximo es 248,02 cents. La puerta exploratoria acepta el bloque si el RMS residual del ajuste de seno/coseno es menor que 0,001 en amplitud normalizada: en el intervalo de 1–3 s admite 800/800 bloques limpios con referencia incorrecta y 0/800 ruidosos. El umbral es experimental, no una recomendación ni una política de fallback; rechazar ruido aquí no detecta el error de referencia. Con referencia exacta (`dart tool/bench_tuner_01_phase_tracking.dart 120 0`), el cruce limpio es también 7,5 ms, pero se presupone adquisición perfecta. La puerta no se ha integrado con MPM, ni se ha demostrado una transición sin saltos al perder lock. Tampoco se ha medido la detección inicial en un dispositivo; a partir de reposo el pipeline habilita la primera estimación tras media ventana (2048 muestras, 42,67 ms a 48 kHz), antes de la confirmación Tone Lock. No procede incorporar esta variante ni cerrar el issue con estos datos.

## Perfiles implementados: pipeline PCM

`dart tool/bench_tuner_01_profiles.dart` alimenta `PitchAnalysisPipeline` con PCM16, DC blocker por defecto, aislamiento desactivado, 48 kHz, bloques de 512 muestras, seno de 27,5 Hz y escalón de +5 cents a 3 s. Ruido uniforme continuo nominal SNR 30 dB, semilla 42; 0 ms es respuesta directa, 50 y 150 ms son presets, 500 ms es extremo del ajuste personalizado. La primera salida se cuenta desde la primera muestra; error máximo y rango se miden en 1–3 s y respuesta desde el escalón hasta +4,5 cents. No incluye captura, colas, UI ni dispositivo físico. Una única ejecución no caracteriza el consumo ni las distribuciones de ruido.

| Tiempo (ms) | Primera salida (ms) | Máximo error limpio (cents) | Máximo error con ruido (cents) | Respuesta limpia 90 % (ms) |
|---:|---:|---:|---:|---:|
| 0 | 42,67 | 0,00019 | 2,484 | 72 |
| 50 | 42,67 | 0,000053 | 1,383 | 168 |
| 150 | 42,67 | 0,0049 | 0,734 | 392 |
| 500 | 42,67 | 0,316 | 1,309 | 1192 |

El modo 500 ms conserva una desviación transitoria de adquisición en la ventana de medición 1–3 s; no satisface ±0,2 cents en esa ventana ni se promete tal margen durante asentamiento. Ningún perfil lo cumple en el ensayo con ruido. La primera salida no es sub-10 ms; cambiar el suavizado no altera la cadencia ni reduce la latencia de adquisición. Salidas sub-10 ms, precisión con ruido, dispositivos reales y otros registros no quedan establecidos. La puerta de salto de 10 cents es una heurística: transiciones pequeñas se retrasan y el filtro no garantiza rechazo de todos los errores de octava o señales polifónicas.
