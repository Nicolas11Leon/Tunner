# DOC-AUD-03-CI · Verificación de expiración de backlog en CI

Global · Review · 2026-12-11 · Codex

## 1. Resumen ejecutivo

La prueba de la política de backlog fallaba de forma intermitente porque esperaba que una ráfaga envejeciera más de cinco milisegundos. Esa duración depende de la velocidad del runner y no forma parte del contrato que se pretende probar. El test configura ahora un presupuesto mínimo de un microsegundo para comprobar de forma directa que el productor descarta frames vencidos mientras hay trabajo en vuelo.

## 2. Contexto y fundamento

### 2.1 Problema

El productor registra el instante de inicio del frame en vuelo. Al recibir otro frame, descarta el nuevo si el frame en vuelo supera `maxBacklogFrameAge` y se alcanzó `maxInFlightBacklogFrames`. El test anterior emitía 24 bloques sin pausas, pero imponía un umbral de 5 ms; un CI rápido podía terminar la emisión antes de alcanzar ese umbral.

### 2.2 Fundamento temporal

La edad se obtiene del cronómetro monotónico (`Stopwatch.elapsedMicroseconds`). La prueba usa `Duration(microseconds: 1)` para aislar la condición de antigüedad y eliminar la espera arbitraria de 5 ms. No se introduce ningún valor DSP ni cambia la latencia configurada por la aplicación.

## 3. Especificación verificable

- **REQ-01:** Con un frame en vuelo y frames posteriores que superen el presupuesto, `droppedBacklogFrames` debe ser mayor que cero.
- **REQ-02:** Tras la ráfaga, una fuente nueva a cadencia normal debe detectar tono sin descartar frames.
- **REQ-03:** El comportamiento de producción, la interfaz del servicio y sus parámetros predeterminados permanecen iguales.

## 4. Diseño técnico

El cambio se limita a la configuración del test de `A2-US-1.12`. Se conserva el envío de la ráfaga y la verificación posterior con una fuente fresca. No se modifican dominio, infraestructura productiva, UI, isolates ni FFI; por tanto, no se requiere ADR.

## 5. Rendimiento

No hay impacto de rendimiento en la aplicación: el umbral reducido solo existe en la instancia de servicio construida por el test.

## 6. Validación

- Test dirigido `a2_us_1_12_fft_nsdf_adaptive_window_test.dart`.
- Reintento del job `Test Shard (3/4)` en el workflow de #841.
- `git diff --check`.

## 7. Referencias

- `lib/features/tuner/data/pitch_detector_service.dart`: política de descarte del productor.
- `test/features/tuner/a2_us_1_12_fft_nsdf_adaptive_window_test.dart`: cobertura de la política.
