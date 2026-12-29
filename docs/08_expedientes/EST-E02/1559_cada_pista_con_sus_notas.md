# Expediente 1559: exportar cada pista con sus notas

## Metadatos del Expediente

- **Issue:** [#1559](https://github.com/Nicolas11Leon/Tunner/issues/1559) (EST-014)
- **Épica, fase y carril:** [EST-E02 (#1537)](https://github.com/Nicolas11Leon/Tunner/issues/1537) · EST Fase 0 · Carril Producción
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1647](https://github.com/Nicolas11Leon/Tunner/pull/1647)
- **ADR y casos de uso relacionados:** [ADR-0366](../../04_adrs/0366_cada_pista_exportada_lleva_sus_notas.md) (nuevo), [UC-36](../../02_use_cases/36_uc_audio_stem_export_and_midi_synthesis.md) y [UC-156](../../02_use_cases/156_uc_score_playback_coordinator_polyphonic_stems_and_stereo_export.md)

---

## 1. Plan

- **Qué problema tiene el usuario:** exporta su canción por pistas y recibe notas que nadie escribió. El bajo del Canon en Re Mayor trae acordes de Fa sostenido mayor, ajenos a la tonalidad.
- **Qué cambiará:** cada archivo llevará las notas de su pista y ninguna más. La mezcla sumará esas mismas pistas. Una pista sin notas no se exportará, y la app dirá cuál es.
- **Qué no se va a tocar:** la exportación de canciones completas del MCP (`exportFullSongStemsAndMidi`), el archivo MIDI, el banco de sonidos y cómo reparte notas la descomposición.
- **Hecho cuando:**
  - el archivo de cada pista contiene sus notas y ninguna más;
  - una pista sin notas no se exporta, y la app lo explica;
  - una prueba compara las notas del audio exportado con las de la partitura.

## 2. Análisis

### Estado actual y causa

`stem_export_orchestration_operations.dart:125-156` elige las notas por la posición de la pista: la primera lleva la partitura entera, la segunda un acorde mayor sobre la primera nota de cada compás, y las demás repiten la partitura.

Se exportaron cinco canciones con `qa` en `311b69c2` y se midió qué notas suenan en cada archivo. Primer compás, por tiempos:

| Canción y archivo | Lo escrito | Lo que suena |
|---|---|---|
| Canon, `stem_02_continuo` | Nada | Fa#4 + La#4 + Do#5 en los cuatro tiempos |
| Canon, `stem_03_harpsichord` | Nada | La melodía otra vez |
| Himno a la Alegría, `stem_03_timpani_bass` | Nada | La melodía una octava más abajo |
| Canon descompuesto, `stem_03_bass_stem` | Fa#2 | Fa#4, Mi4, Re4, Do#4 |
| Canon descompuesto, `stem_04_rhythm_stem` | Do3, Sol2, Sol2, Sol2 | La melodía otra vez |
| Ejercicio nuevo, mezcla | Do4, Re4, Mi4, Fa4 | Nada: la canción no tiene pistas |

Dónde están las notas de cada tipo de canción:

| Origen | Pistas | Notas |
|---|---|---|
| De fábrica, melodía (tres de seis) | Tres | Solo la melodía, en la partitura principal |
| De fábrica, conjunto (tres de seis) | Una por instrumento | En la parte de cada instrumento |
| Ejercicio, partitura nueva o voz convertida | Ninguna | En la partitura principal |
| MIDI | Una por pista y canal | En la partitura principal, cada pista en su pentagrama o voz. También hay una copia por pista, que no cambia al editar |
| ABC con percusión | Una por pentagrama | En la partitura principal |
| ABC, MusicXML, PDF e imagen | Una | En la partitura principal |
| Descomposición | Melodía, armonía, bajo y ritmo | La melodía, en la partitura principal. Las demás, en su partitura propia |
| Conjunto | Una por instrumento | En la parte de cada instrumento, con la nota escrita. Un clarinete en Si bemol suena dos semitonos más abajo |
| Armonizador y generador de ritmo del MCP | Las que hubiera y las nuevas | En la partitura principal, en pentagramas nuevos |

Otros dos fallos en el mismo camino:

- El MCP exporta siempre con las tres pistas de una consola de ejemplo (voz, piano y guitarra), sea cual sea la canción (`synth_drone_handlers_2.dart:290`).
- El generador de ritmo del MCP elige pentagrama según el número de pistas. En una partitura de piano, con una pista y dos pentagramas, escribe el bajo encima de la mano izquierda (`notation_handlers_playback_export.dart:402`).

- **Piezas ya escritas que se pueden aprovechar:**
  - `OfflineScoreWavRenderer.renderEventsSamples`, que ya suena notas y percusión para las canciones completas;
  - `InstrumentPartEntity.transpositionSemitones`, con la distancia entre la nota escrita y la que suena;
  - `ScoreSession.activeSongPackage`, con las pistas de la canción activa del MCP.
- **Drivers:** poder llevar las pistas a otro programa y mezclarlas; que se oiga lo que el usuario editó; no romper las canciones guardadas.
- **Killers:**
  - *Exportar la copia vieja de una canción editada.* Señal: ninguna, por eso es peligroso. Respuesta: la partitura principal manda en las pistas que tienen notas en ella, y una prueba edita después de importar.
  - *Que una nota quede sin pista o en dos.* Señal: la mezcla no coincide con la partitura. Respuesta: cada nota se asigna una sola vez, con una regla que siempre termina.
  - *Que una canción guardada antes no se abra o suene distinta.* Señal: falla al leerla. Respuesta: los campos son opcionales, y las canciones MIDI ya guardadas deducen su pentagrama.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| La pista guarda su pentagrama y su voz | Lo editado se exporta | Dos campos en el modelo | Elegida |
| Usar la copia de cada pista | No cambia el modelo | Se exporta lo de antes de editar | Descartada |
| Deducir el pentagrama por el orden | No cambia el modelo | Falla al añadir o quitar pistas | Solo para las canciones MIDI ya guardadas |

El [ADR-0366](../../04_adrs/0366_cada_pista_exportada_lleva_sus_notas.md) detalla la regla y las demás alternativas.

### Textos nuevos

El sistema de traducción es otro trabajo ([EST-030, #1575](https://github.com/Nicolas11Leon/Tunner/issues/1575)). Hasta entonces la app muestra el texto en español, como el resto de la ventana.

| Español | Inglés |
|---|---|
| Pistas sin notas, no exportadas: {pistas}. | Tracks with no notes, not exported: {tracks}. |
| Un archivo por pista, con sus notas, y el clic del metrónomo | One file per track, with its own notes, plus the metronome click |

## 3. Diagramas

```mermaid
sequenceDiagram
    actor U as Usuario
    participant V as Ventana de exportación
    participant C as Editor de partituras
    participant R as Reparto de notas
    participant S as Exportador
    U->>V: Exportar
    V->>C: canción activa y mezclador
    C->>S: partitura, pistas y copias propias
    S->>R: ¿qué notas tiene cada pista?
    R-->>S: notas por pista, a la altura que suena
    loop cada pista
        alt tiene notas
            S->>S: sintetiza, guarda el archivo y suma a la mezcla
        else no tiene notas
            S->>S: apunta su nombre
        end
    end
    S-->>C: archivos y pistas sin notas
    C-->>V: resultado
    V-->>U: archivos creados y pistas que no tenían notas
```

De dónde salen las notas de cada pista:

```mermaid
flowchart LR
    PP["Partitura principal<br/>(la que se edita)"] --> R["Reparto de notas"]
    PI["Parte del instrumento<br/>nota escrita + transposición"] --> R
    CP["Partitura propia<br/>de la pista"] --> R
    R --> T1["Pista 1"]
    R --> T2["Pista 2"]
    R --> T3["Pista sin notas:<br/>no se exporta y se avisa"]
    T1 --> M["Mezcla"]
    T2 --> M
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `mixer_track_entity.dart`: `AudioTrack` gana `scoreStaff` y `scoreVoice`.
  - `midi_score_parser.dart` y `abc_score_parser_note_helper.dart`: rellenan esos campos.
  - `stem_track_notes_resolver.dart` (nuevo): reparte las notas entre las pistas.
  - `stem_export_orchestration_operations.dart`: sintetiza cada pista con sus notas y apunta las que no tienen. El número del metrónomo y el de la toma grabada siguen al de la última pista. Se quita `accompanimentPatch`, un parámetro que nadie pasaba.
  - `offline_score_wav_renderer.dart`: `extractScoreEvents` transpone y usa la altura MIDI en la percusión.
  - `stem_fallback_synthesis_operations.dart` y `audio_dsp_constants.dart`: se borran las tres síntesis antiguas y sus constantes. Queda el metrónomo.
  - Herramientas del MCP: descomponer, armonizar, ritmo y añadir parte dan pentagrama a sus pistas. Exportar usa la canción activa.
  - Ventana de exportación y diálogo de guardar copia: nombran las pistas sin notas. La explicación del interruptor «Stems Separados WAV» ya no habla de melodía y acompañamiento.
  - UC-36 y UC-156.
- **Qué fue distinto al plan, y por qué:**
  - El primer análisis decía que las seis canciones de fábrica solo tienen melodía. El Minueto, Claro de Luna y la Gymnopedie son conjuntos y salen con un archivo por parte. Se corrigieron la tabla del análisis y el ADR.
  - En el generador de ritmo, repetir `max(pentagramas, pistas) + 1` para la batería puede darle el mismo pentagrama que al bajo. La batería usa el siguiente al del bajo.
  - `tunner_part_add` también crea pistas y no estaba en el encargo. Ahora la pista nueva lleva su pentagrama, salvo que ese pentagrama ya tenga notas.
  - Una pista con pentagrama y sin voz recibe todas las voces de su pentagrama.
- **Constantes nuevas y su justificación:** en `lib`, ninguna de síntesis. El aviso con pistas sin notas dura 8 s en vez de 4 porque tiene el doble de texto.
- **Cómo volver atrás si falla:** revertir el commit. Las canciones guardadas con los campos nuevos se siguen abriendo: `fromMap` antiguo ignora las claves que no conoce.

## 5. Pruebas

| Prueba | Antes del cambio | Después del cambio | Dónde está (`test/`) |
|---|---|---|---|
| Fábrica, melodía: un archivo | Falla: tres archivos | Pasa | `features/audio_synthesizer/stem_export_track_notes_audio_test.dart` |
| Fábrica, conjuntos: un archivo por parte | Falla: suenan Sol3 y Re5 donde va Re5 | Pasa | El mismo archivo |
| Descomposición, cuatro pistas | Falla: en la armonía suena el acorde inventado, una octava por debajo de lo escrito | Pasa | El mismo archivo |
| MIDI de tres pistas y percusión, también editado | Falla: `FormatException: Invalid pitch notation "Acoustic Snare"` | Pasa | El mismo archivo |
| El mismo MIDI guardado antes | Falla con la misma excepción | Pasa | El mismo archivo |
| MIDI de dos pistas en un pentagrama | Falla: suenan Mi4 y Do5 donde va Do5 | Pasa | El mismo archivo |
| La mezcla lleva esas notas y ninguna más | Falla: aparece un Do4 | Pasa | El mismo archivo |
| ABC con percusión | Falla: `Invalid pitch notation "Bass Drum 1"` | Pasa | El mismo archivo |
| Flauta y clarinete en Si bemol | Falla: la segunda pista suena un acorde inventado | Pasa | El mismo archivo |
| Ejercicio sin pistas | Falla: no hay archivo de pista | Pasa | El mismo archivo |
| La ventana y el diálogo nombran las pistas sin notas (2) | Fallan: no hay texto | Pasan | `features/audio_synthesizer/stem_export_without_notes_ui_test.dart` |
| MCP: exportar, ritmo, añadir parte, armonizar, descomponer (7) | Fallan las 7 | Pasan | `mcp/stem_export_track_notes_mcp_test.dart` |
| Una pista más larga que la melodía suena entera | Falla: suenan Do4, Mi4 y Sol4 donde va Sol3 | Pasa | `features/audio_synthesizer/stem_export_track_notes_audio_test.dart` |
| En un instrumento transpositor, la percusión no cambia de instrumento | No se ejecutó: el reparto no existía | Pasa | `features/audio_synthesizer/stem_track_notes_resolver_test.dart` |
| Los números de archivo no se repiten | No se ejecutó: usa el campo nuevo del pentagrama | Pasa | `features/audio_synthesizer/stem_audio_synthesizer_test.dart` |
| Reparto, canciones MIDI guardadas, modelo e importadores | No se ejecutaron: el reparto no existía | Pasan | `features/audio_synthesizer/stem_track_notes_resolver_test.dart` |

Intentos que fallaron mientras se escribían las pruebas:

- La primera versión de la prueba de fábrica esperaba un archivo en las seis canciones.
- Con el umbral de detección del guion de medida (25 % del pico), la prueba de la mezcla pasaba con el código viejo: el acorde inventado sonaba flojo. Se bajó al 10 %.
- El conjunto de un solo clarinete pasaba con el código viejo, porque la primera pista llevaba la melodía en altura real. Se añadió una flauta delante.

**Errores provocados.** Para saber si las pruebas vigilan de verdad, se estropeó el código en 29 sitios y se volvieron a pasar. Detectaron 26. De los otros tres, dos no tenían prueba y se añadió: la duración de una pista más larga que la melodía, y la percusión en un instrumento transpositor. Con esas dos pruebas también se detectan. El tercero era el parámetro que nadie usaba, y se quitó.

Pruebas que ya existían y cambiaron, porque fijaban el fallo:

| Archivo | Cambio |
|---|---|
| `features/audio_synthesizer/stem_audio_synthesizer_test.dart` | La consola de ejemplo sin paquete da cinco archivos, no siete: piano y guitarra no tienen notas. Se quita la prueba de `synthesizeMelodySamples`, que ya no existe |
| `features/audio_synthesizer/wave1b_offline_synthesis_and_dsp_test.dart` | La tercera pista ya no es una copia. Se comprueba que la primera es la melodía y el resto el acompañamiento, con notas propias |
| `features/sheet_music/us_3_3_score_playback_and_stereo_export_test.dart` | Cada pista tiene su pentagrama y sus notas. Comprueba lo mismo que antes |

Carpetas ejecutadas sin tarjeta de sonido:

| Carpeta | Resultado |
|---|---|
| `features/audio_synthesizer` | 185 pasan |
| `features/sheet_music` | 102 pasan |
| `features/score_editor` | 41 pasan |
| `features/universal_importer` | 191 pasan, 1 falla: el plazo de 800 ms de la transcripción. Falla igual sin el cambio (1080 ms) y pasa sola |
| `features/song_library` | 58 pasan |
| `features/practice_recorder` | 70 pasan |
| `core` | 863 pasan |
| `mcp` | 145 pasan |

En la primera pasada de `features/audio_synthesizer` falló una prueba de archivos temporales de `a2_us_4_7`: vio el directorio de otra prueba que corría a la vez. Pasa sola y pasó al repetir la carpeta.

Después de la auditoría se repitieron `audio_synthesizer`, `sheet_music`, `song_library`, `score_editor`, `mcp` y `core/domain`: 597 pasan, ninguna falla.

`flutter analyze --fatal-infos` no da avisos. El formato no cambia nada. Ningún archivo cambiado pasa de 700 líneas.

- **Comprobado en la app:** sí, en Linux, con la app compilada en modo release sobre una pantalla virtual. Se exportaron dos canciones desde «Exportar Stems & MIDI», con `qa` y con este cambio, y se midieron las notas de cada archivo en sus ocho pulsos. La versión nueva llevaba también los demás PR abiertos de la fase 0. No lo ha usado una persona.

  | Canción | Con `qa` | Con este cambio |
  |---|---|---|
  | Canon en Re Mayor | El bajo lleva acordes de Fa sostenido mayor y Si mayor que no están en la partitura. El clave repite la melodía | El violín y la mezcla llevan las ocho notas de la partitura y ninguna más. No hay archivo de bajo ni de clave, y la ventana lo dice: «Pistas sin notas, no exportadas: Bajo Continuo / Cello, Clave / Armonía.» |
  | MIDI con melodía, bajo, acordes y batería | Error al exportar. No se crea ningún archivo | Cada pista lleva sus notas y la mezcla las suma. La batería suena en los ocho pulsos |

- **Comprobado al oído, si hay sonido:** no.
- **Lo que no se probó:** la exportación con un banco SoundFont.

### Lo que queda fuera

- En los conjuntos, las partes de los instrumentos no siguen los cambios de la partitura completa, ni en la pantalla ni al exportar. Si el usuario la edita, el cambio se oye en la app y no sale en los archivos. Lo resuelve el modelo único de canción ([EST-044](https://github.com/Nicolas11Leon/Tunner/issues/1589)); el ADR lo recoge como coste.
- El motor `polyphonic` del MCP no distingue la percusión y la toca como notas.

## 6. Arreglos

Fallos que encontró la auditoría, antes de abrir el PR:

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| 2026-12-29 | El metrónomo podía llevar el mismo número que una pista | El número salía de contar las pistas, y la toma grabada ocupa un sitio entre ellas | El número sigue al de la última pista | «file numbers go on after the last track, wherever the take is» |
| 2026-12-29 | La ventana prometía archivos de melodía y acompañamiento que ya no existen | El texto del interruptor no se había revisado | Texto nuevo, en la tabla de textos | La de la ventana comprueba el aviso, no este texto |
| 2026-12-29 | Dos partes de la regla no tenían prueba | Salió al provocar errores | Dos pruebas nuevas | Las de la duración y la percusión |

## 7. Cierre

- [x] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app.
- [x] Los textos nuevos están en español e inglés (tabla «Textos nuevos»). La app muestra el español hasta EST-030.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados.
