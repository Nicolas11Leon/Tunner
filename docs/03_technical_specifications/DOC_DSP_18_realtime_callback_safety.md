# DOC-DSP-18-2026-001: Seguridad de tiempo real del callback de audio C11

- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner maintainers

## 1. Resumen Ejecutivo

El callback de miniaudio debe producir cada bloque de audio sin asignar/liberar memoria ni esperar un mutex. Las rutas activas incluyen captura, comandos, fuentes pull, efectos, buses, limitador y medidores. Esta especificación define una prueba reproducible que ejecuta el callback real con asignaciones instrumentadas en lugar de inferir su seguridad solo de una lectura estática.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Una asignación, liberación o lock puede bloquear el hilo de audio por tiempo no acotado y causar underrun. La prueba previa invocaba `tunner_engine_render_block` directamente y medía una pista de tono; no cubría el adaptador `_tunner_ma_duplex_callback` ni el pull del sintetizador SF2.

### 2.2 Fundamento

El período disponible para un bloque de `N` frames a frecuencia `f_s` es `T = N / f_s`. A 128 frames y 48 kHz, `T = 2.667 ms`. Asignación y sincronización bloqueante no ofrecen un límite determinista compatible con ese presupuesto.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** medir `malloc`, `calloc`, `realloc`, `free` y `pthread_mutex_lock` mientras se ejecuta el callback real.
- **REQ-02:** probar los formatos intercalado y planar, entrada de captura, callback pull, SF2 y clip PCM precargados.
- **REQ-03:** preparar instancias, voces, colas y buffers fuera de la región medida.
- **REQ-04:** exigir cero llamadas prohibidas por bloque y salida exitosa del probe.

### 3.2 Casos de Borde y Condiciones de Error

- Si no carga el SF2 de prueba, el test falla explícitamente; no omite el escenario.
- Una cola de nota inválida o un callback sin motor es un error del fixture, no un éxito de medición.
- La prueba no afirma que callbacks externos arbitrarios sean seguros; solo instrumenta código del motor y el adaptador SF2 incluido.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

No se introducen entidades de dominio: es una garantía de infraestructura nativa.

### 4.2 Infraestructura / Datos

`realtime_probe.c` enlaza las fuentes C con wrappers de asignación y mutex. Construye un `ma_device` sintético cuyo `pUserData` apunta al motor y llama `_tunner_ma_duplex_callback`; el dispositivo de hardware no se inicia. El probe procesa tono, entrada de captura, callback pull, clip PCM y SF2. Para clip y SF2, buffers, voces y eventos se preparan antes de iniciar la medición.

### 4.3 Presentación

Sin cambios de presentación.

## 5. Criterios de Rendimiento y Benchmarking

La prueba no es un benchmark de tiempo: valida llamadas prohibidas. La compilación asegura que cada ejecución sea dentro de un render de 128 frames con los buffers preasignados.

## 6. Plan de Pruebas y Validación

- `bash native/engine/tests/check_realtime.sh` ejecuta el probe, de-zippering y ABI de secuenciador.
- `flutter analyze --no-pub` y pruebas focalizadas del motor de audio verifican las integraciones Dart/FFI relacionadas.
- CI debe reportar el paso `Verify realtime render allocations, locks and ABI alignment` en verde.

## 7. Referencias Técnicas

1. `native/engine/tunner_audio_engine_mix.c`, `_tunner_ma_duplex_callback`.
2. `native/engine/tunner_audio_engine_clips.c`, render planar e intercalado.
3. `native/engine/tunner_sf2_synth.c`, callback pull del sintetizador.
4. Issue base [DSP-18 #664](https://github.com/Nicolas11Leon/Tunner/issues/664), completado por #846; el alcance ampliado está en [DSP-18-FU #911](https://github.com/Nicolas11Leon/Tunner/issues/911).
