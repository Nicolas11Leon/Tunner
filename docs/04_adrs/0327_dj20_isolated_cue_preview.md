# ADR-0327: Aislar la preescucha DJ en un motor playback-only dirigido a Cue

- **Estado:** Aceptado
- **Fecha:** 2026-12-15
- **Fase:** Fase 3
- **Contexto:** Issue [#687](https://github.com/Nicolas11Leon/Tunner/issues/687); preferencia del mantenedor: salida Cue dedicada.

## Contexto

El selector de salida Cue solo persiste un ID; el motor principal no mantiene un stream físico Cue independiente. Reutilizar el motor master podría cambiar la escucha de los decks o enviar la preescucha al master. `start_duplex` intenta abrir captura además de playback, que no es necesaria para un preview.

## Decisión

Crear `DjCuePreviewPlayer` con un motor C11 separado y de vida acotada. Debe validar el ID seleccionado contra los dispositivos físicos enumerados, configurar ese ID como playback y usar un nuevo entrypoint `tunner_engine_start_playback` que no solicita captura. Un ID ausente o no coincidente rechaza el preview; nunca se usa la salida predeterminada como fallback. Una muestra mono de hasta 10 s se reproduce como L/R, y un timer por duración detiene y destruye la instancia.

## Consecuencias

- El Cue físico puede monitorizarse sin redirigir master ni tocar los decks.
- El motor de preescucha no solicita la entrada de micrófono y se elimina al terminar.
- Se añade un entrypoint nativo público y su binding FFI; el callback de master no cambia.
- Crear/detener un dispositivo añade coste fuera del callback, al iniciar y cerrar cada preview.
- Sin salida Cue física válida la función permanece silenciosa.

## Alternativas consideradas

1. Reutilizar y redirigir el motor master: altera la mezcla de los decks y no aísla la salida.
2. Reproducir mediante `audioplayers`: no permite dirigir la reproducción al dispositivo Cue seleccionado.
3. Abrir playback con `start_duplex`: solicita captura de micrófono no usada por la preescucha.
4. Emitir por split-cue estéreo: comparte la salida master y no satisface la salida Cue dedicada solicitada.

## Referencias

- [Especificación DJ-20](../03_technical_specifications/dj20_cue_preview_player.md).
- [UC-296](../02_use_cases/296_uc_dj20_cue_preview.md).
