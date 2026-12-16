# DOC-DJ-2026-687 — Preescucha breve en salida Cue dedicada

- **Estado:** Draft
- **Creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Fase 3
- **Autor / revisor principal:** Mantenedor Tunner

## 1. Resumen ejecutivo

El navegador DJ permite escuchar una muestra de una pista antes de cargarla en un deck. La muestra sale únicamente por el dispositivo Cue físico seleccionado. Un motor nativo de reproducción aislado evita modificar el estado, el transporte y la salida master de los dos decks.

## 2. Contexto y fundamento

### 2.1 Planteamiento

El loader ofrece presets de club y obras curadas, pero no tiene una ruta de preescucha. El motor guarda una selección de salida Cue en su matriz, pero no mantiene un stream físico dedicado para esa salida. Reutilizar el motor master redirigiría audio de la mezcla o exigiría abrir otra captura de micrófono.

### 2.2 Fundamento

El preview es mono y se replica a L/R. La duración es el menor valor entre el audio disponible y 10 s. La cota limita la memoria temporal y la duración accidental; no altera pitch, tempo ni el audio almacenado.

## 3. Especificación funcional

- **REQ-01:** Hover sostenido, clic derecho o pulsación larga inicia la preescucha de la pista visible.
- **REQ-02:** El botón «Preescucha Cue» inicia la misma ruta; salir del elemento detiene el preview hover.
- **REQ-03:** Una segunda solicitud detiene y reemplaza la muestra anterior.
- **REQ-04:** El preview usa solo la salida física Cue configurada; si el ID está ausente o no corresponde a un dispositivo físico enumerado, no reproduce ni cae a la salida predeterminada.
- **REQ-05:** El motor de preview abre reproducción sin captura, se detiene al terminar la muestra o al abandonar el elemento y se libera al cerrar el loader.
- **REQ-06:** El estado de los decks, su audio y la salida master permanecen sin cambios.

### 3.1 Errores y bordes

Audio vacío, sample rate inválido, Cue sin seleccionar, dispositivo desconectado o error nativo producen una operación fallida observada por el logger; no se abre la salida master como fallback. Un nuevo hover cancela la espera del elemento previo.

## 4. Diseño técnico

### 4.1 Dominio

`IDjCuePreviewPlayer` es un puerto opcional del `IDjDeckAudioPlayer`; las rutas en memoria pueden rechazarlo sin tocar la API de carga de decks.

### 4.2 Datos e infraestructura

`DjCuePreviewPlayer` usa un `NativeAudioEngineFfi` separado, exige coincidencia exacta entre el Cue seleccionado y un dispositivo de reproducción enumerado, carga una muestra acotada en un clip PCM y abre un dispositivo playback-only en ese mismo ID. `tunner_engine_start_playback` no solicita entrada de micrófono. Un `Timer` cancela y libera el motor; no existe polling.

### 4.3 Presentación

Las filas Club y Repertorio admiten botón, clic secundario y hover con demora de 450 ms para evitar disparos al recorrer rápidamente la lista. El preview se detiene al salir del elemento y al cerrar el modal.

## 5. Rendimiento y benchmarking

No se cambia el callback master. El callback dedicado solo procesa hasta 10 s de PCM y no hace asignaciones Dart, I/O ni bloqueos. El motor se libera al terminar; la inicialización nativa ocurre al solicitar preview, fuera del callback.

## 6. Pruebas y validación

- [ ] Unidad: dispositivo Cue válido, ausente, sintético y desconectado.
- [ ] Unidad: sample vacío/ inválido, duración limitada y sustitución/detención de previews.
- [ ] Widget: botón, clic secundario, hover con demora y salida del elemento.
- [ ] Regresión: cargar una pista no cambia al usar preview; master/decks conservan su estado.
- [ ] `flutter analyze --no-pub`, pruebas DJ, suite nativa y CI completa.

## 7. Referencias

- Issue [#687](https://github.com/Nicolas11Leon/Tunner/issues/687).
- [UC-296](../02_use_cases/296_uc_dj20_cue_preview.md).
- [ADR-0327](../04_adrs/0327_dj20_isolated_cue_preview.md).
