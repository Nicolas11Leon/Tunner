# Reposo del worker DSP durante silencio prolongado

## Metadatos del Documento

- **ID del Documento:** `DOC-TUNER-2026-015`
- **Título Oficial:** Reposo del worker DSP cuando el micrófono permanece en silencio
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 3
- **Autor / Revisor Principal:** Mantenedor de Tunner

## 1. Resumen Ejecutivo

El afinador procesa actualmente todos los cuadros recibidos mientras la captura está activa. MPM evita el cálculo NSDF cuando el RMS queda bajo su umbral, pero aún se decodifica, acondiciona y transfiere cada cuadro. Después de dos segundos de silencio continuo, esta especificación deja el Isolate sin nuevos mensajes hasta que se detecte señal útil.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

`AudioPcmFrame` ya calcula `rmsDb` en una pasada sobre PCM16. `PitchDetectorService` transfiere cada cuadro al Isolate, donde `PitchAnalysisPipeline` acondiciona y filtra la señal antes de que MPM aplique su compuerta RMS. En silencio sostenido ese trabajo se repite a la frecuencia de captura sin producir tono.

### 2.2 Fundamento de la Compuerta

MPM usa `silenceThreshold = 0.005` RMS normalizado. El equivalente en dBFS es:

$$20\log_{10}(0.005) = -46.0206\text{ dBFS}$$

La política usa `-46.02 dBFS` (mismo umbral redondeado a 0.01 dB) y una ventana de continuidad de 2 s solicitada por TUNER-15. El umbral bruto se ajusta con la ganancia de calibración (`20 log10(gain)`) para que concuerde con el RMS que recibe MPM. La duración se deriva de las muestras PCM y la frecuencia efectiva de cada cuadro, no del reloj de pared.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** Señal sobre el umbral reinicia el contador de silencio y se procesa sin demora.
- **REQ-02:** Señal bajo el umbral se procesa durante los primeros 2 s para conservar métricas y transición de cierre.
- **REQ-03:** Al alcanzar 2 s, emitir exactamente un comando de reposo al worker y dejar de transferir cuadros silenciosos.
- **REQ-04:** Al recibir el comando, el worker borra ventana deslizante, filtros recursivos, estabilidad tonal y acumulación de chunk, y luego queda ocioso a la espera de mensajes.
- **REQ-05:** El primer cuadro activo reanuda la captura y el análisis con estado limpio.
- **REQ-06:** RMS no finito o ganancia inválida se trata como señal activa para no suprimir audio por metadatos corruptos.
- **REQ-07:** La duración acumulada corresponde a las muestras reales de cada bloque, con ajuste por frecuencia efectiva y canales.

### 3.2 Casos de Borde y Condiciones de Error

- El flujo del micrófono continúa activo durante el reposo; solo se suspende el despacho de DSP.
- La parada o reinicio del servicio resetea el estado de la política.
- Silencio interrumpido antes de 2 s vuelve inmediatamente al modo normal.
- No se duerme mediante `sleep`, timers periódicos ni bucles; el Isolate event-driven queda sin trabajo porque el productor deja de enviar cuadros.

## 4. Diseño Técnico y Arquitectura

### 4.1 Capa de Dominio

No se modifica dominio musical ni el contrato del detector.

### 4.2 Capa de Infraestructura / Datos

Una política pequeña evalúa `(rmsDb, sampleCount, sampleRate, channels, digitalGain)` en el productor de captura. Al entrar en reposo envía un comando string único por el puerto existente. El worker ejecuta `PitchAnalysisPipeline.resetForSilence()`. El siguiente cuadro sobre el umbral vuelve a viajar como `TransferableTypedData`.

### 4.3 Capa de Presentación

Sin cambios: callbacks y view models conservan las métricas de RMS producidas antes del reposo y reciben análisis de nuevo al volver la señal.

## 5. Criterios de Rendimiento y Benchmarking

- En reposo no se crean transferencias PCM ni se ejecuta pipeline DSP por cuadro silencioso.
- Se mantiene una captura de RMS ligera en la ruta de entrada.
- No hay busy-wait ni temporizador de sondeo.
- La reanudación comienza en el primer cuadro activo, sin esperar un intervalo periódico.

## 6. Plan de Pruebas y Validación

- [ ] Transición en el límite de 2 s y comando único.
- [ ] Interrupción antes de 2 s; reanudar procesamiento normal.
- [ ] Señal vuelve después del reposo y el pipeline no reutiliza la ventana anterior.
- [ ] Timestamp regresivo o RMS no finito.
- [ ] Analyzer, pruebas acústicas/regresión, arquitectura y CI.

## 7. Referencias Técnicas

1. [Plan TUNER-15](../01_implementation_plans/plan_tuner15_silent_cpu.md)
2. [UC-811](../02_use_cases/811_uc_tuner15_silent_worker_sleep.md)
3. [ADR-0322](../04_adrs/0322_tuner15_silent_worker_sleep.md)
